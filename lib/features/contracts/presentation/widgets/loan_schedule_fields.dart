import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/currency_field.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/enums.dart';
import '../../application/contract_draft.dart';
import 'collection_day_picker.dart';
import 'date_field.dart';
import 'frequency_picker.dart';
import 'loan_terms_controller.dart';
import 'schedule_preview.dart';

/// Frequency, installment (→ cycles), collection weekday / month day,
/// first collection date, the maturity line and the schedule preview.
/// Shared by create contract and rollover.
class LoanScheduleFields extends StatelessWidget {
  const LoanScheduleFields({
    required this.terms,
    required this.draft,
    required this.today,
    required this.showAllErrors,
    this.firstDueMin,
    this.firstDueMax,
    this.showSchedulePreview = true,
    this.firstDueErrorText,
    this.showTenureField = false,
    super.key,
  });

  final LoanTermsController terms;
  final ContractDraft draft;
  final CivilDate today;
  final bool showAllErrors;

  /// Limits of the "First collection date" picker; default today …
  /// today + 366 (new loan, rollover). Onboarding passes disbursedOn …
  /// disbursedOn + 366.
  final CivilDate? firstDueMin;
  final CivilDate? firstDueMax;

  /// The planned-schedule preview card (onboarding shows its own "As of
  /// today" preview instead).
  final bool showSchedulePreview;

  /// Overrides the first-date error (onboarding validates more windows).
  final String? firstDueErrorText;

  /// The optional "Number of instalments" field (the New loan form's
  /// upfront kind turns it on; onboarding and rollover keep it hidden).
  final bool showTenureField;

  String? _show(String field, {required bool touched}) =>
      showAllErrors || touched ? draft.errorFor(field) : null;

  String? _dayError(Frequency frequency) {
    for (final field in collectionDayErrorFields(frequency)) {
      final e = _show(field, touched: true);
      if (e != null) return e;
    }
    return null;
  }

  /// "Blank: 8 instalments, last ₹10,000. …" once the amounts are valid.
  String get _tenureHelper {
    final n = draft.blankCycles;
    final last = draft.blankLastInstallment;
    // An instalment above the sanctioned amount already has its own error;
    // "1 instalment" figures beside it would read as a valid plan.
    final s = draft.sanctioned;
    final i = draft.installmentAmount;
    if (n == null || last == null || (s != null && i != null && i > s)) {
      return 'Blank: sanctioned ÷ instalment. Fewer: the leftover is added '
          'to the last instalment.';
    }
    if (n == 1) {
      return 'Blank: 1 instalment of ${formatInr(last)}.';
    }
    return 'Blank: $n instalments, last ${formatInr(last)}. Fewer: the '
        'leftover is added to the last instalment.';
  }

  @override
  Widget build(BuildContext context) {
    final schedule = draft.schedule;
    final frequency = terms.frequency;
    // A typed tenure owns the installment-count error (an out-of-range
    // tenure is the only count error then); otherwise it stays on the
    // installment field (the > 366 rows case).
    final tenureTyped = showTenureField && terms.tenure.text.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        FrequencyPicker(selected: frequency, onChanged: terms.frequencyChanged),
        const SizedBox(height: AppSpacing.md),
        CurrencyField(
          key: const ValueKey<String>('installment_field'),
          controller: terms.installment,
          label: 'Installment amount',
          helperText: draft.cycles == null ? null : '${draft.cycles} cycles',
          errorText:
              _show(
                LedgerFields.installmentAmount,
                touched: terms.installmentValue != null,
              ) ??
              (tenureTyped
                  ? null
                  : _show(
                      LedgerFields.installmentCount,
                      touched: terms.installmentValue != null,
                    )),
          onChanged: terms.installmentChanged,
        ),
        if (showTenureField) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const ValueKey<String>('tenure_field'),
            controller: terms.tenure,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            style: AppTextStyles.titleMdTabular,
            onChanged: terms.tenureChanged,
            decoration: InputDecoration(
              labelText: 'Number of instalments (optional)',
              helperText: _tenureHelper,
              helperStyle: AppTextStyles.bodySmTabular,
              helperMaxLines: 3,
              errorMaxLines: 3,
              errorText: tenureTyped
                  ? _show(LedgerFields.installmentCount, touched: true)
                  : null,
              constraints: const BoxConstraints(
                minHeight: AppSizes.inputHeight,
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        CollectionDayPicker(
          frequency: frequency,
          weekday: draft.weekday,
          monthDay: draft.monthDay,
          monthDays: terms.monthDays,
          everyNWeeks: terms.everyNWeeks,
          errorText: _dayError(frequency),
          onWeekday: terms.weekdayChanged,
          onMonthDay: terms.monthDayChanged,
          onMonthDayPair: terms.monthDayPairChanged,
          onEveryNWeeks: terms.everyNWeeksChanged,
        ),
        const SizedBox(height: AppSpacing.md),
        DateField(
          fieldKey: const ValueKey<String>('first_due_field'),
          label: 'First collection date',
          value: schedule?.first.dueDate ?? draft.firstDueDate,
          first: firstDueMin ?? today,
          last: firstDueMax ?? today.addDays(366),
          errorText:
              firstDueErrorText ??
              _show(LedgerFields.firstDueDate, touched: true),
          onChanged: terms.firstDuePicked,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          schedule == null
              ? 'Maturity date appears once the amounts are valid.'
              : 'Maturity ${formatCivilDate(schedule.last.dueDate)}',
          key: const ValueKey<String>('maturity_line'),
          style: AppTextStyles.bodyMdTabular.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        if (schedule != null && showSchedulePreview) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          SchedulePreview(schedule: schedule),
        ],
      ],
    );
  }
}
