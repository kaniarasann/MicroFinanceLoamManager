import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/phone/indian_phone.dart';
import '../../../../core/platform/contact_picker.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/validation/borrower_validators.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/phone_field.dart';
import '../../../../domain/models/models.dart';
import '../../application/borrower_providers.dart';
import '../../data/borrower_repository.dart';
import 'location_capture_field.dart';

/// User-facing copy for borrower writes.
abstract final class BorrowerCopy {
  static const String added = 'Borrower added';
  static const String updated = 'Borrower updated';
  static const String archived = 'Borrower archived';
  static const String queued = 'Saved · will sync';
  static const String contactUnreadable = contactUnreadableMessage;

  static String saved(WriteOutcome outcome, String syncedText) =>
      outcome == WriteOutcome.queued ? queued : syncedText;
}

/// Opens the add / edit borrower form (bottom sheet on phones, dialog on
/// wider windows). Owner only: callers hide the entry point from
/// collectors, and the rules reject their writes anyway.
///
/// Resolves to the borrower id when saved, null when dismissed.
Future<String?> showBorrowerForm(BuildContext context, {Borrower? existing}) =>
    showAdaptiveSheet<String>(
      context,
      (BuildContext _) => BorrowerForm(existing: existing),
    );

/// Name (2–80, required), +91 mobile (required, unique within the
/// company), locality and notes.
class BorrowerForm extends ConsumerStatefulWidget {
  const BorrowerForm({this.existing, super.key});

  final Borrower? existing;

  /// The phone field text for a picked [raw] number: the national display
  /// (`98450 12890`) when it is a valid Indian mobile, else the raw number
  /// as stored in the contact, so the validation error shows and the user
  /// can correct it. Never a different number that merely looks valid
  /// (the input formatter is bypassed).
  static String pickedPhoneText(String raw) => IndianPhone.pickedFieldText(raw);

  @override
  ConsumerState<BorrowerForm> createState() => _BorrowerFormState();
}

/// FormGate field id of the mobile number.
const String _phoneField = 'phone';

class _BorrowerFormState extends ConsumerState<BorrowerForm> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _locality;
  late final TextEditingController _notes;
  String? _error;

  /// Name / phone validators, the duplicate-number check and Save share
  /// this gate. While saving it freezes the borrower list the duplicate
  /// check reads (the new borrower lands in the local cache before the
  /// server ack).
  final FormGate _gate = FormGate();

  /// This borrower's id: the stored one, or (adding) the id the new
  /// borrower will be created with, so its own number is never flagged as
  /// a duplicate of itself.
  late final String _selfId;

  /// The location to save (null = none); starts as the stored one.
  BorrowerLocation? _location;

  /// Set after a contact pick so a picked number's error shows at once.
  AutovalidateMode? _phoneAutovalidate;

  @override
  void initState() {
    super.initState();
    final b = widget.existing;
    _selfId = b?.id ?? ref.read(borrowerActionsProvider).newBorrowerId();
    // The duplicate-number warning shows as soon as it applies (it also
    // disables Save, so it must never be hidden).
    _gate.touch(_phoneField);
    _location = b?.location;
    _name = TextEditingController(text: b?.name ?? '');
    _phone = TextEditingController(
      text: IndianPhone.nationalDisplay(b?.phoneE164),
    );
    _locality = TextEditingController(text: b?.locality ?? '');
    _notes = TextEditingController(text: b?.notes ?? '');
    _phone.addListener(_onPhoneChanged);
  }

  @override
  void dispose() {
    _phone.removeListener(_onPhoneChanged);
    _name.dispose();
    _phone.dispose();
    _locality.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _onPhoneChanged() => setState(() {});

  /// Fills the phone (and the name, only when empty) from the system
  /// contact picker. Cancel changes nothing; a failure shows a snackbar.
  Future<void> _pickContact() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final PickedContact? picked;
    try {
      picked = await ref.read(contactPickerProvider).pickPhone();
    } on Object {
      // ContactPickerException (no_activity, query_failed, invalidReply)
      // or anything unexpected: never crash, let the user type it.
      messenger?.showSnackBar(
        const SnackBar(content: Text(BorrowerCopy.contactUnreadable)),
      );
      return;
    }
    if (picked == null || !mounted) return;
    final text = BorrowerForm.pickedPhoneText(picked.rawNumber);
    // Set the value directly: the input formatter would mangle a raw
    // contact number (`098450 12890` → `09845 01289`).
    _phone.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    final name = picked.name?.trim() ?? '';
    if (_name.text.trim().isEmpty && name.isNotEmpty) {
      _name.text = name.characters.take(BorrowerValidators.nameMax).toString();
    }
    setState(() => _phoneAutovalidate = AutovalidateMode.always);
  }

  /// The other borrower already using the typed number, if any.
  Borrower? _duplicate(List<Borrower> all) {
    final phones = <String, String>{for (final b in all) b.id: b.phoneE164};
    final id = BorrowerValidators.duplicateOf(
      _phone.text,
      phones,
      selfId: _selfId,
    );
    if (id == null) return null;
    return all.firstWhere((Borrower b) => b.id == id);
  }

  /// The duplicate-number error. The name / phone format errors are the
  /// fields' own validators, checked by the same gate through the [Form].
  List<FieldError> _errors(Borrower? duplicate) => <FieldError>[
    if (duplicate != null)
      FieldError(
        _phoneField,
        BorrowerValidators.duplicatePhone(duplicate.name),
      ),
  ];

  /// The write failed: unfreeze and keep the form, showing [message].
  void _failed(String message) {
    if (!mounted) return;
    setState(() {
      _gate.failed();
      _error = message;
    });
  }

  Future<void> _save(List<Borrower> all, List<FieldError> errors) async {
    final ok = _gate.trySubmit(
      errors,
      form: _form.currentState,
      freeze: all,
      revealIn: context,
    );
    setState(() => _error = null);
    if (!ok) return;
    final actions = ref.read(borrowerActionsProvider);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final existing = widget.existing;
      final String id;
      final String text;
      if (existing == null) {
        final created = await actions.create(
          id: _selfId,
          name: _name.text,
          phone: _phone.text,
          locality: _locality.text,
          notes: _notes.text,
          location: _location,
        );
        id = created.id;
        text = BorrowerCopy.saved(created.outcome, BorrowerCopy.added);
      } else {
        final outcome = await actions.update(
          before: existing,
          name: _name.text,
          phone: _phone.text,
          locality: _locality.text,
          notes: _notes.text,
          location: _location,
          clearLocation: _location == null,
        );
        id = existing.id;
        text = BorrowerCopy.saved(outcome, BorrowerCopy.updated);
      }
      messenger?.showSnackBar(SnackBar(content: Text(text)));
      if (mounted) {
        setState(_gate.succeeded);
        navigator.pop(id);
      }
    } on AppFailure catch (f) {
      _failed(f.userMessage);
    } on Object {
      _failed(const UnknownFailure(null).userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Frozen while saving: never re-check against our own pending write.
    final all = _gate.frozenOr(
      ref.watch(borrowersProvider).value ?? const <Borrower>[],
    );
    final errors = _errors(_duplicate(all));
    final duplicateError = _gate.errorFor(errors, _phoneField);
    final busy = _gate.saving;
    final editing = widget.existing != null;
    return Form(
      key: _form,
      child: Column(
        key: const ValueKey<String>('borrower_form'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            editing ? 'Edit borrower' : 'Add borrower',
            style: AppTextStyles.headlineSm,
          ),
          const SizedBox(height: AppSpacing.lg),
          TextFormField(
            key: const ValueKey<String>('borrower_name'),
            controller: _name,
            autofocus: !editing,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            maxLength: BorrowerValidators.nameMax,
            decoration: const InputDecoration(
              labelText: 'Full name',
              hintText: 'e.g. Suresh Verma',
              counterText: '',
            ),
            validator: BorrowerValidators.name,
          ),
          const SizedBox(height: AppSpacing.md),
          PhoneField(
            fieldKey: const ValueKey<String>('borrower_phone'),
            controller: _phone,
            label: 'Mobile number',
            required: true,
            autovalidateMode: _phoneAutovalidate,
            onPickContact: busy ? null : () => unawaited(_pickContact()),
          ),
          if (duplicateError != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Row(
              key: const ValueKey<String>('borrower_phone_duplicate'),
              children: <Widget>[
                const Icon(
                  Icons.warning_amber_rounded,
                  size: AppSizes.iconSm,
                  color: AppColors.overdue,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    duplicateError,
                    style: AppTextStyles.bodySm.copyWith(
                      color: AppColors.overdue,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            key: const ValueKey<String>('borrower_locality'),
            controller: _locality,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            maxLength: BorrowerValidators.localityMax,
            decoration: const InputDecoration(
              labelText: 'Locality (optional)',
              hintText: 'e.g. Anna Nagar',
              counterText: '',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextFormField(
            key: const ValueKey<String>('borrower_notes'),
            controller: _notes,
            textCapitalization: TextCapitalization.sentences,
            minLines: 2,
            maxLines: 4,
            maxLength: BorrowerValidators.notesMax,
            decoration: const InputDecoration(
              labelText: 'Notes (optional)',
              counterText: '',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          LocationCaptureField(
            initial: widget.existing?.location,
            enabled: !busy,
            onChanged: (BorrowerLocation? l) => _location = l,
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Text(
              _error!,
              key: const ValueKey<String>('borrower_form_error'),
              style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton(
            key: const ValueKey<String>('borrower_save'),
            onPressed: !_gate.canSave(errors)
                ? null
                : () => unawaited(_save(all, errors)),
            child: busy
                ? const SizedBox.square(
                    dimension: AppSizes.iconSm,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.onPrimary,
                    ),
                  )
                : Text(editing ? 'Save changes' : 'Save borrower'),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}
