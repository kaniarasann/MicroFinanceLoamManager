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
import '../../../../domain/ledger/validators.dart'
    show LedgerFields, maxOtherPhoneLabel, maxOtherPhones, validateOtherPhones;
import '../../../../domain/models/models.dart';
import '../../application/borrower_providers.dart';
import '../../data/borrower_repository.dart';
import 'places_form_section.dart';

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

/// Error of a row that has a label but no number.
const String _otherPhoneMissing = 'Enter the number, or remove this row.';

/// One "Other numbers" row: its number and label inputs.
final class _OtherPhoneRow {
  _OtherPhoneRow({String phone = '', String label = ''})
    : phone = TextEditingController(text: phone),
      label = TextEditingController(text: label);

  final TextEditingController phone;
  final TextEditingController label;

  bool get isBlank => phone.text.trim().isEmpty;

  void dispose() {
    phone.dispose();
    label.dispose();
  }
}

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

  /// Home's GPS point to save (null = none); starts as the stored one.
  BorrowerLocation? _location;

  /// Office's GPS point to save (null = none).
  BorrowerLocation? _officeLocation;
  late final TextEditingController _officeAddress;
  late final TextEditingController _otherAddress;

  /// The primary place on screen: the stored one (computed), then kept in
  /// step as places are filled in or emptied ([_reconcilePrimary]).
  PlaceKind? _primary;

  /// The place the user chose (the stored primary, "Make primary", or the
  /// first place filled in). It wins again whenever it exists, so emptying
  /// its field for a moment and retyping keeps the choice.
  PlaceKind? _preferred;

  /// Whether the user tapped "Make primary".
  bool _primaryTouched = false;

  static const String _officeAddressField = 'officeAddress';
  static const String _otherAddressField = 'otherAddress';

  /// Set after a contact pick so a picked number's error shows at once.
  AutovalidateMode? _phoneAutovalidate;

  /// The "Other numbers" rows (at most [maxOtherPhones]); pre-filled with
  /// the stored ones when editing.
  final List<_OtherPhoneRow> _others = <_OtherPhoneRow>[];

  @override
  void initState() {
    super.initState();
    final b = widget.existing;
    _selfId = b?.id ?? ref.read(borrowerActionsProvider).newBorrowerId();
    // The duplicate-number warning shows as soon as it applies (it also
    // disables Save, so it must never be hidden).
    _gate.touch(_phoneField);
    // Same for the other numbers: a blank row has no error, so every error
    // there comes from something typed and shows at once.
    _gate.touch(LedgerFields.otherPhones);
    for (var i = 0; i < maxOtherPhones; i++) {
      _gate.touch(LedgerFields.otherPhone(i));
    }
    for (final p in b?.otherPhones ?? const <BorrowerPhone>[]) {
      final display = IndianPhone.nationalDisplay(p.e164);
      _addRow(
        _OtherPhoneRow(
          phone: display.isEmpty ? p.e164 : display,
          label: p.label ?? '',
        ),
      );
    }
    _location = b?.location;
    _officeLocation = b?.officeLocation;
    _officeAddress = TextEditingController(text: b?.officeAddress ?? '')
      ..addListener(_onPlacesChanged);
    _otherAddress = TextEditingController(text: b?.otherAddress ?? '')
      ..addListener(_onPlacesChanged);
    _primary = b == null ? null : primaryPlaceOf(b);
    _preferred = b?.primaryPlace;
    _gate
      ..touch(_officeAddressField)
      ..touch(_otherAddressField);
    _name = TextEditingController(text: b?.name ?? '')
      ..addListener(_onPhoneChanged);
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
    _officeAddress.dispose();
    _otherAddress.dispose();
    _phone.dispose();
    _locality.dispose();
    _notes.dispose();
    for (final r in _others) {
      r.dispose();
    }
    super.dispose();
  }

  void _onPhoneChanged() => setState(() {});

  /// The places that hold something right now.
  Set<PlaceKind> _existingPlaces() => <PlaceKind>{
    if (_officeAddress.text.trim().isNotEmpty || _officeLocation != null)
      PlaceKind.office,
    if (_location != null) PlaceKind.home,
    if (_otherAddress.text.trim().isNotEmpty) PlaceKind.other,
  };

  /// Keeps [_primary] on an existing place: the chosen place ([_preferred])
  /// whenever it exists; else the first place filled in becomes primary
  /// (and the choice); an emptied primary moves home, office, other.
  void _reconcilePrimary() {
    final existing = _existingPlaces();
    final preferred = _preferred;
    if (preferred != null && existing.contains(preferred)) {
      _primary = preferred;
      return;
    }
    if (_primary != null && existing.contains(_primary)) return;
    if (existing.length == 1) {
      _primary = existing.single;
      _preferred ??= _primary;
      return;
    }
    _primary = fallbackPrimary(existing);
  }

  void _onPlacesChanged() => setState(_reconcilePrimary);

  /// The places to save: null (keep the stored ones) when editing and no
  /// place or the primary changed, so a name edit never writes places.
  PlacesEdit? _placesEdit() {
    final b = widget.existing;
    final office = _officeAddress.text.trim();
    final other = _otherAddress.text.trim();
    final changed =
        b == null ||
        _primaryTouched ||
        office != (b.officeAddress?.trim() ?? '') ||
        other != (b.otherAddress?.trim() ?? '') ||
        _officeLocation != b.officeLocation ||
        _location != b.location;
    if (!changed) return null;
    final existing = _existingPlaces();
    return PlacesEdit(
      officeAddress: office,
      officeLocation: _officeLocation,
      otherAddress: other,
      primaryPlace: existing.isEmpty ? null : _primary,
    );
  }

  /// The first word of the name field.
  String get _firstName {
    final t = _name.text.trim();
    return t.isEmpty ? '' : t.split(RegExp(r'\s+')).first;
  }

  void _addRow(_OtherPhoneRow row) {
    row.phone.addListener(_onPhoneChanged);
    row.label.addListener(_onPhoneChanged);
    _others.add(row);
  }

  void _removeRow(int index) {
    final row = _others[index];
    setState(() => _others.removeAt(index));
    row.phone.removeListener(_onPhoneChanged);
    row.label.removeListener(_onPhoneChanged);
    // Its fields leave the tree in the next frame: dispose after it.
    WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
  }

  /// One number from the system contact picker; null when cancelled or
  /// unreadable (a snackbar explains a failure).
  Future<PickedContact?> _readContact() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      return await ref.read(contactPickerProvider).pickPhone();
    } on Object {
      // ContactPickerException (no_activity, query_failed, invalidReply)
      // or anything unexpected: never crash, let the user type it.
      messenger?.showSnackBar(
        const SnackBar(content: Text(BorrowerCopy.contactUnreadable)),
      );
      return null;
    }
  }

  /// Puts a picked [raw] number into [target]. Sets the value directly:
  /// the input formatter would mangle a raw contact number
  /// (`098450 12890` → `09845 01289`).
  static void _fillPicked(TextEditingController target, String raw) {
    final text = BorrowerForm.pickedPhoneText(raw);
    target.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Fills the number of other-number [row] from the contact picker (the
  /// name is never touched).
  Future<void> _pickOther(_OtherPhoneRow row) async {
    final picked = await _readContact();
    if (picked == null || !mounted || !_others.contains(row)) return;
    _fillPicked(row.phone, picked.rawNumber);
  }

  /// Fills the phone (and the name, only when empty) from the system
  /// contact picker. Cancel changes nothing; a failure shows a snackbar.
  Future<void> _pickContact() async {
    final picked = await _readContact();
    if (picked == null || !mounted) return;
    _fillPicked(_phone, picked.rawNumber);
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
    ..._otherErrors(),
    for (final (field, value) in <(String, String)>[
      (_officeAddressField, _officeAddress.text),
      (_otherAddressField, _otherAddress.text),
    ])
      if (BorrowerValidators.address(value) case final String message)
        FieldError(field, message),
  ];

  /// The other numbers to save: every row with a number, as E.164 (as
  /// typed when it is not a valid mobile, so it fails validation) with a
  /// trimmed label. Blank rows are left out.
  List<BorrowerPhone> _otherPhones() => <BorrowerPhone>[
    for (final r in _others)
      if (!r.isBlank)
        BorrowerPhone(
          e164: IndianPhone.toE164(r.phone.text) ?? r.phone.text.trim(),
          label: r.label.text.trim().isEmpty ? null : r.label.text.trim(),
        ),
  ];

  /// [validateOtherPhones] on the rows that have a number, its row errors
  /// re-indexed to the rows on screen, plus a blank number with a label.
  List<FieldError> _otherErrors() {
    final primary = IndianPhone.toE164(_phone.text) ?? '';
    final filled = <int>[
      for (var i = 0; i < _others.length; i++)
        if (!_others[i].isBlank) i,
    ];
    // Validator field of the j-th filled row → field of its row on screen.
    final rowField = <String, String>{
      for (var j = 0; j < filled.length; j++)
        LedgerFields.otherPhone(j): LedgerFields.otherPhone(filled[j]),
    };
    return <FieldError>[
      for (var i = 0; i < _others.length; i++)
        if (_others[i].isBlank && _others[i].label.text.trim().isNotEmpty)
          FieldError(LedgerFields.otherPhone(i), _otherPhoneMissing),
      for (final e in validateOtherPhones(primary, _otherPhones()))
        FieldError(rowField[e.field] ?? e.field, e.message),
    ];
  }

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
    final otherPhones = _otherPhones();
    final places = _placesEdit();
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
          otherPhones: otherPhones,
          places: places,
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
          // The full list: [] removes every stored extra number.
          otherPhones: otherPhones,
          places: places,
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

  /// Other-number row [i]: number (with the contacts button) and a remove
  /// button, its error, then the optional label.
  Widget _otherRow(int i, List<FieldError> errors, {required bool busy}) {
    final row = _others[i];
    final field = LedgerFields.otherPhone(i);
    final error = _gate.errorFor(errors, field);
    return KeyedSubtree(
      key: _gate.anchor(field),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: PhoneField(
                  fieldKey: ValueKey<String>('other_phone_field_$i'),
                  pickKey: ValueKey<String>('other_phone_pick_$i'),
                  controller: row.phone,
                  label: 'Other number ${i + 1}',
                  onPickContact: busy ? null : () => unawaited(_pickOther(row)),
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              IconButton(
                key: ValueKey<String>('other_phone_remove_$i'),
                tooltip: 'Remove number',
                onPressed: busy ? null : () => _removeRow(i),
                constraints: const BoxConstraints(
                  minWidth: AppSizes.minTouchTarget,
                  minHeight: AppSizes.minTouchTarget,
                ),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          if (error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            _InlineWarning(
              key: ValueKey<String>('other_phone_error_$i'),
              text: error,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          TextFormField(
            key: ValueKey<String>('other_phone_label_$i'),
            controller: row.label,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            maxLength: maxOtherPhoneLabel,
            decoration: const InputDecoration(
              labelText: 'Label (optional)',
              hintText: 'e.g. Home, Shop, Spouse',
              counterText: '',
            ),
          ),
        ],
      ),
    );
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
          const SizedBox(height: AppSpacing.lg),
          const Text('Other numbers (optional)', style: AppTextStyles.titleMd),
          for (var i = 0; i < _others.length; i++) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _otherRow(i, errors, busy: busy),
          ],
          if (_others.length < maxOtherPhones) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey<String>('other_phone_add'),
                onPressed: busy
                    ? null
                    : () => setState(() => _addRow(_OtherPhoneRow())),
                icon: const Icon(Icons.add),
                label: const Text('Add number'),
              ),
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
          const SizedBox(height: AppSpacing.sm),
          PlacesFormSection(
            firstName: _firstName,
            officeAddress: _officeAddress,
            otherAddress: _otherAddress,
            initialOfficeLocation: widget.existing?.officeLocation,
            initialHomeLocation: widget.existing?.location,
            onOfficeLocation: (BorrowerLocation? l) {
              _officeLocation = l;
              _onPlacesChanged();
            },
            onHomeLocation: (BorrowerLocation? l) {
              _location = l;
              _onPlacesChanged();
            },
            existing: _existingPlaces(),
            primary: _primary,
            onMakePrimary: (PlaceKind kind) => setState(() {
              _primary = _preferred = kind;
              _primaryTouched = true;
            }),
            officeError: _gate.errorFor(errors, _officeAddressField),
            otherError: _gate.errorFor(errors, _otherAddressField),
            officeAnchor: _gate.anchor(_officeAddressField),
            otherAnchor: _gate.anchor(_otherAddressField),
            enabled: !busy,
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

/// An inline field warning: icon plus text in the overdue colour (the
/// colour is never the only signal).
class _InlineWarning extends StatelessWidget {
  const _InlineWarning({required this.text, super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      const Icon(
        Icons.warning_amber_rounded,
        size: AppSizes.iconSm,
        color: AppColors.overdue,
      ),
      const SizedBox(width: AppSpacing.xs),
      Expanded(
        child: Text(
          text,
          style: AppTextStyles.bodySm.copyWith(color: AppColors.overdue),
        ),
      ),
    ],
  );
}
