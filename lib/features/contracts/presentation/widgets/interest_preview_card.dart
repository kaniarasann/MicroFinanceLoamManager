import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/activity/activity_builder.dart'
    show activityRatePercent;
import '../../application/interest_loan_draft.dart';

/// The interest-loan form's preview (Stitch 11a): the rate per period, the
/// first 3 periods (date, interest, principal part, total due), the
/// processing fee and the projected end. Shown once the terms are valid.
class InterestPreviewCard extends StatelessWidget {
  const InterestPreviewCard({required this.draft, super.key});

  final InterestLoanDraft draft;

  @override
  Widget build(BuildContext context) {
    final rows = draft.preview();
    final secondary = AppTextStyles.bodySmTabular.copyWith(
      color: AppColors.textSecondary,
    );
    final count = draft.periodCount;
    final last = draft.lastDue;
    final rate = draft.interestRateBps;
    final summary = <String>[
      if (rate != null) '${activityRatePercent(rate)} per period',
      'Processing fee ${formatInr(draft.fee)}',
    ].join(' · ');
    return Semantics(
      container: true,
      label: 'Preview of the first ${rows.length} periods',
      child: DecoratedBox(
        key: const ValueKey<String>('interest_preview'),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadii.lgAll,
          border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
        ),
        child: Padding(
          padding: AppInsets.cardCompact,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text('Preview', style: AppTextStyles.titleMd),
              Text(
                summary,
                key: const ValueKey<String>('interest_preview_summary'),
                style: secondary,
              ),
              for (final row in rows) ...<Widget>[
                if (row.seq > 1)
                  const Divider(height: 1, color: AppColors.border),
                Padding(
                  key: ValueKey<String>('interest_preview_row_${row.seq}'),
                  padding: AppInsets.listRow,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              formatCivilDateWithWeekday(row.dueDate),
                              style: AppTextStyles.bodyMdTabular,
                            ),
                            Text(
                              '${formatInr(row.interest)} interest · '
                              '${formatInr(row.principal)} principal',
                              key: ValueKey<String>(
                                'interest_preview_split_${row.seq}',
                              ),
                              style: secondary,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      MoneyText(
                        row.total,
                        key: ValueKey<String>(
                          'interest_preview_total_${row.seq}',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xs),
              Text(
                count != null && last != null
                    ? '$count periods · last due ${formatCivilDate(last)}'
                    : 'Principal repaid any time',
                key: const ValueKey<String>('interest_preview_end'),
                style: secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
