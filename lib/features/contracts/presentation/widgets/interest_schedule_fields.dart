import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../domain/ledger/ledger.dart' show LedgerFields;
import '../../application/interest_loan_draft.dart';
import 'collection_day_picker.dart';
import 'date_field.dart';
import 'frequency_picker.dart';
import 'interest_preview_card.dart';
import 'loan_terms_controller.dart';

/// The interest loan's periods: frequency (all five), the collection day(s),
/// the first due date and the 3-period preview (Stitch 11a).
class InterestScheduleFields extends StatelessWidget {
  const InterestScheduleFields({
    required this.terms,
    required this.draft,
    required this.today,
    this.firstDueMin,
    this.firstDueMax,
    super.key,
  });

  final LoanTermsController terms;
  final InterestLoanDraft draft;
  final CivilDate today;

  /// Limits of the "First due date" picker; default today … today + 366
  /// (a backdated loan passes its start date … start + 366).
  final CivilDate? firstDueMin;
  final CivilDate? firstDueMax;

  String? _dayError() {
    for (final field in collectionDayErrorFields(draft.frequency)) {
      final e = draft.errorFor(field);
      if (e != null) return e;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      FrequencyPicker(
        selected: terms.frequency,
        onChanged: terms.frequencyChanged,
      ),
      const SizedBox(height: AppSpacing.md),
      CollectionDayPicker(
        frequency: draft.frequency,
        weekday: draft.weekday,
        monthDay: draft.monthDay,
        monthDays: terms.monthDays,
        everyNWeeks: terms.everyNWeeks,
        errorText: _dayError(),
        onWeekday: terms.weekdayChanged,
        onMonthDay: terms.monthDayChanged,
        onMonthDayPair: terms.monthDayPairChanged,
        onEveryNWeeks: terms.everyNWeeksChanged,
      ),
      const SizedBox(height: AppSpacing.md),
      DateField(
        fieldKey: const ValueKey<String>('first_due_field'),
        label: 'First due date',
        value: draft.firstDue,
        first: firstDueMin ?? today,
        last: firstDueMax ?? today.addDays(366),
        errorText: draft.errorFor(LedgerFields.firstDueDate),
        onChanged: terms.firstDuePicked,
      ),
      if (draft.isValid) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        InterestPreviewCard(draft: draft),
      ] else ...<Widget>[
        const SizedBox(height: AppSpacing.sm),
        Text(
          'The preview appears once the principal and rate are valid.',
          key: const ValueKey<String>('interest_preview_pending'),
          style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
        ),
      ],
    ],
  );
}
