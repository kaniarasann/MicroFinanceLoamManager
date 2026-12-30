import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../application/contract_draft.dart';

/// Every row of a planned schedule, as a list. A fixed tenure's larger last
/// row is called out on top ("7 instalments: 6 × ₹20,000 + last ₹30,000").
/// The maturity date is shown by the fields above, so it is not repeated.
class SchedulePreview extends StatelessWidget {
  const SchedulePreview({required this.schedule, super.key});

  final List<PlannedInstallment> schedule;

  @override
  Widget build(BuildContext context) {
    final breakdown = scheduleBreakdown(schedule);
    return DecoratedBox(
      key: const ValueKey<String>('schedule_preview'),
      decoration: const BoxDecoration(
        color: AppColors.pressed,
        borderRadius: AppRadii.mdAll,
        border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: AppInsets.cardCompact,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Schedule preview',
              style: AppTextStyles.labelMd.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (breakdown != null)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  breakdown,
                  key: const ValueKey<String>('preview_breakdown'),
                  style: AppTextStyles.bodyMdTabular.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            // A table, so the number column is as wide as its widest
            // number and every date starts at the same x (rows 9 → 10 → 100).
            Table(
              columnWidths: const <int, TableColumnWidth>{
                0: IntrinsicColumnWidth(),
                1: FlexColumnWidth(),
                2: IntrinsicColumnWidth(),
              },
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: <TableRow>[
                for (final row in schedule)
                  TableRow(
                    children: <Widget>[
                      Padding(
                        key: ValueKey<String>('preview_row_${row.seq}'),
                        padding: AppInsets.listRow.copyWith(
                          right: AppSpacing.md,
                        ),
                        child: Text(
                          '${row.seq}',
                          style: AppTextStyles.labelLgTabular,
                        ),
                      ),
                      Padding(
                        padding: AppInsets.listRow,
                        child: Text(
                          '${formatCivilDateWithWeekday(row.dueDate)} '
                          '${row.dueDate.year}',
                          style: AppTextStyles.bodyMdTabular,
                        ),
                      ),
                      Padding(
                        padding: AppInsets.listRow,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: MoneyText(row.amount),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
