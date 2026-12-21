import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/money.dart';
import '../../../../core/phone/indian_phone.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/currency_field.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/lender_validation.dart';
import '../../../../domain/models/models.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/lender_view.dart';
import '../../application/vault_actions.dart';
import '../../application/vault_providers.dart';
import '../vault_form_support.dart';

/// Opens Add lender ([lender] null) or Edit lender: a bottom sheet on
/// phones, a dialog (max 560) on wider windows. Resolves to true when
/// something was saved.
Future<bool?> showLenderFormSheet(
  BuildContext context, {
  VaultLender? lender,
}) => showAdaptiveSheet<bool>(
  context,
  (BuildContext _) => LenderFormSheet(lender: lender),
);

/// Add / Edit lender (D-1).
///
/// - Add: name (required), optional +91 phone, interest type (monthly on
///   outstanding or flat on original), rate (% a month, > 0 and ≤ 10, two
///   decimals), due day (1–31, clamped to short months), and the optional
///   opening outstanding principal as at the Vault start (no cash effect),
///   plus the original amount for a flat lender.
/// - Edit: name, phone and rate only. The interest type, due day and
///   opening amounts are fixed at creation (shown read-only). A new rate
///   applies from the next period start, which the form names.
///
/// `validateNewLender` / `validateLenderEdit` (the repository's own
/// validators) are the single error list behind both the errors shown and
/// the Save gate.
class LenderFormSheet extends ConsumerStatefulWidget {
  const LenderFormSheet({this.lender, super.key});

  final VaultLender? lender;

  @override
  ConsumerState<LenderFormSheet> createState() => _LenderFormSheetState();
}

typedef _LenderFormView = ({VaultFormView v, VaultLender? lender});

class _LenderFormSheetState extends ConsumerState<LenderFormSheet>
    with VaultFormSave<LenderFormSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.lender?.name ?? '',
  );
  late final TextEditingController _phone = TextEditingController(
    text: IndianPhone.nationalDisplay(widget.lender?.phoneE164),
  );
  late final TextEditingController _rate = TextEditingController(
    text: widget.lender == null || widget.lender!.rates.isEmpty
        ? ''
        : _rateText(widget.lender!.rates.last.rateBps),
  );
  final TextEditingController _openingText = TextEditingController();
  final TextEditingController _originalText = TextEditingController();
  LenderInterestType _type = LenderInterestType.monthlyOnOutstanding;
  int? _dueDay;
  Money? _opening;
  Money? _original;

  bool get _isEdit => widget.lender != null;

  static String _rateText(int bps) {
    final frac = bps % 100;
    if (frac == 0) return '${bps ~/ 100}';
    final d = frac.toString().padLeft(2, '0');
    return '${bps ~/ 100}.${d.endsWith('0') ? d[0] : d}';
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _rate.dispose();
    _openingText.dispose();
    _originalText.dispose();
    super.dispose();
  }

  /// The stored phone: null when empty, E.164 when valid, else the typed
  /// text (so the validator reports it).
  String? get _phoneValue {
    final t = _phone.text.trim();
    if (t.isEmpty) return null;
    return IndianPhone.toE164(t) ?? t;
  }

  List<FieldError> _errors(_LenderFormView f) {
    final before = f.lender;
    final rateBps = parseLenderRateBps(_rate.text);
    if (before != null) {
      return validateLenderEdit(
        before: before,
        name: _name.text,
        phoneE164: _phoneValue,
        rateBps: rateBps,
        today: f.v.today,
      );
    }
    return validateNewLender(
      name: _name.text,
      phoneE164: _phoneValue,
      rateBps: rateBps,
      interestType: _type,
      dueDay: _dueDay,
      openingPrincipal: _opening ?? Money.zero,
      openingOriginal: _original ?? Money.zero,
    );
  }

  @override
  Widget build(BuildContext context) {
    final live = watchVaultFormView(ref);
    final lenders = ref.watch(vaultLendersProvider);
    if (live == null || !lenders.hasValue) return const VaultSheetLoading();
    // Edit validates against the latest saved lender (its rate schedule).
    final current = _isEdit
        ? lenders.requireValue
                  .where((VaultLender l) => l.id == widget.lender!.id)
                  .firstOrNull ??
              widget.lender
        : null;
    final f = gate.frozenOr<_LenderFormView>((v: live, lender: current));
    final errors = _errors(f);
    final busy = gate.saving;
    final rateBps = parseLenderRateBps(_rate.text);
    final flat =
        (f.lender?.interestType ?? _type) == LenderInterestType.flatOnOriginal;

    return Column(
      key: const ValueKey<String>('lender_form_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(
          title: _isEdit ? 'Edit lender' : 'Add lender',
          busy: busy,
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('lender_form_name'),
          controller: _name,
          enabled: !busy,
          maxLength: maxLenderName,
          textCapitalization: TextCapitalization.words,
          onChanged: (String _) =>
              setState(() => gate.touch(LenderFields.name)),
          decoration: InputDecoration(
            labelText: 'Lender name',
            errorText: gate.errorFor(errors, LenderFields.name),
            counterText: '',
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('lender_form_phone'),
          controller: _phone,
          enabled: !busy,
          keyboardType: TextInputType.phone,
          style: AppTextStyles.bodyLgTabular,
          inputFormatters: const <TextInputFormatter>[
            IndianMobileInputFormatter(),
          ],
          onChanged: (String _) =>
              setState(() => gate.touch(LenderFields.phone)),
          decoration: InputDecoration(
            labelText: 'Phone (optional)',
            hintText: '98450 12890',
            prefixText: '${IndianPhone.countryCode} ',
            prefixStyle: AppTextStyles.bodyLgTabular.copyWith(
              color: AppColors.textSecondary,
            ),
            errorText: gate.errorFor(errors, LenderFields.phone),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (f.lender == null) ...<Widget>[
          _typePicker(busy),
          const SizedBox(height: AppSpacing.md),
        ],
        TextField(
          key: const ValueKey<String>('lender_form_rate'),
          controller: _rate,
          enabled: !busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: AppTextStyles.bodyLgTabular,
          onChanged: (String _) =>
              setState(() => gate.touch(LenderFields.rate)),
          decoration: InputDecoration(
            labelText: 'Interest rate',
            suffixText: '% a month',
            helperText: _rateHelper(f, rateBps),
            helperMaxLines: 3,
            errorText: gate.errorFor(errors, LenderFields.rate),
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (f.lender == null)
          ..._newOnlyFields(errors, busy, flat)
        else
          _fixedTerms(f.lender!, f.v.today),
        ...failureBanner('lender_form_failure'),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          key: const ValueKey<String>('lender_form_save'),
          onPressed: busy ? null : () => _save(f, errors),
          child: busy
              ? VaultFormSave.savingIndicator
              : Text(_isEdit ? 'Save changes' : 'Add lender'),
        ),
      ],
    );
  }

  String? _rateHelper(_LenderFormView f, int? rateBps) {
    final l = f.lender;
    if (l == null) return 'More than 0% and up to 10%, two decimals at most';
    final scheduled = lenderScheduledRateLine(l, f.v.today);
    if (rateBps != null &&
        l.rates.isNotEmpty &&
        rateBps != l.rates.last.rateBps) {
      return 'The new rate applies from the next period, '
          '${formatCivilDate(lenderNextPeriodStart(l.dueDay, f.v.today))}.';
    }
    return scheduled == null ? null : 'Saved: $scheduled';
  }

  Widget _typePicker(bool busy) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(
        'Interest type',
        style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          for (final t in LenderInterestType.values)
            ChoiceChip(
              key: ValueKey<String>('lender_form_type_${t.name}'),
              label: Text(lenderInterestTypeLabel(t)),
              selected: t == _type,
              onSelected: busy ? null : (bool _) => setState(() => _type = t),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(
        _type == LenderInterestType.monthlyOnOutstanding
            ? 'Interest on what is still owed, by the day.'
            : 'Interest on the full amount received, while any is still owed.',
        style: AppTextStyles.bodySm.copyWith(color: AppColors.textSecondary),
      ),
    ],
  );

  List<Widget> _newOnlyFields(
    List<FieldError> errors,
    bool busy,
    bool flat,
  ) => <Widget>[
    KeyedSubtree(
      key: gate.anchor(LenderFields.dueDay),
      child: KeyedSubtree(
        key: const ValueKey<String>('lender_form_due_day'),
        child: DropdownButtonFormField<int>(
          initialValue: _dueDay,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Interest due day',
            helperText: 'Day of the month. Short months use their last day.',
            helperMaxLines: 2,
            errorText: gate.errorFor(errors, LenderFields.dueDay),
            constraints: const BoxConstraints(minHeight: AppSizes.inputHeight),
          ),
          items: <DropdownMenuItem<int>>[
            for (var d = 1; d <= 31; d++)
              DropdownMenuItem<int>(
                value: d,
                child: Text(ordinalDay(d), style: AppTextStyles.bodyLgTabular),
              ),
          ],
          onChanged: busy
              ? null
              : (int? d) => setState(() {
                  _dueDay = d;
                  gate.touch(LenderFields.dueDay);
                }),
        ),
      ),
    ),
    const SizedBox(height: AppSpacing.md),
    CurrencyField(
      key: const ValueKey<String>('lender_form_opening'),
      controller: _openingText,
      label: 'Outstanding at the Vault start (optional)',
      enabled: !busy,
      errorText: gate.errorFor(errors, LenderFields.openingPrincipal),
      onChanged: (Money? m) => setState(() {
        _opening = m;
        gate.touch(LenderFields.openingPrincipal);
      }),
    ),
    if (flat) ...<Widget>[
      const SizedBox(height: AppSpacing.md),
      CurrencyField(
        key: const ValueKey<String>('lender_form_original'),
        controller: _originalText,
        label: 'Original amount borrowed',
        helperText: 'Flat interest is charged on this amount.',
        enabled: !busy,
        errorText: gate.errorFor(errors, LenderFields.openingOriginal),
        onChanged: (Money? m) => setState(() {
          _original = m;
          gate.touch(LenderFields.openingOriginal);
        }),
      ),
    ],
    const SizedBox(height: AppSpacing.md),
    const LedgerBanner(
      key: ValueKey<String>('lender_form_opening_note'),
      text:
          'An amount owed at the Vault start does not change cash in '
          'hand: that money is already in the opening capital. Record '
          'new money from this lender with "Money received".',
      kind: StatusKind.info,
      icon: Icons.info_outline,
    ),
  ];

  Widget _fixedTerms(VaultLender l, CivilDate today) => Column(
    key: const ValueKey<String>('lender_form_fixed'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Text(
        '${lenderInterestTypeLabel(l.interestType)} · due on the '
        '${ordinalDay(l.dueDay)}',
        style: AppTextStyles.bodyMdTabular,
      ),
      if (l.openingPrincipal.isPositive)
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'Outstanding at the Vault start',
                style: AppTextStyles.bodyMd.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            MoneyText(l.openingPrincipal, style: AppTextStyles.bodyMd),
          ],
        ),
      const SizedBox(height: AppSpacing.xs),
      Text(
        'The interest type, due day and opening amounts cannot be changed.',
        style: AppTextStyles.bodySm.copyWith(color: AppColors.textSecondary),
      ),
    ],
  );

  void _save(_LenderFormView f, List<FieldError> errors) {
    final rateBps = parseLenderRateBps(_rate.text) ?? 0;
    final actions = ref.read(vaultActionsProvider);
    final lender = f.lender;
    unawaited(
      runVaultSave(
        errors: errors,
        freeze: f,
        done: lender == null ? 'Lender added' : 'Lender saved',
        write: () => lender == null
            ? actions.addLender(
                name: _name.text,
                phoneE164: _phoneValue,
                interestType: _type,
                dueDay: _dueDay ?? 0,
                rateBps: rateBps,
                openingPrincipal: _opening ?? Money.zero,
                openingOriginal: _type == LenderInterestType.flatOnOriginal
                    ? _original ?? Money.zero
                    : Money.zero,
              )
            : actions.editLender(
                lenderId: lender.id,
                name: _name.text,
                phoneE164: _phoneValue,
                rateBps: rateBps,
              ),
      ),
    );
  }
}
