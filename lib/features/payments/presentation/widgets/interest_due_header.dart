import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../contracts/application/interest_labels.dart';

/// Record Payment (interest loan, Stitch 11b): "Interest due now ₹392"
/// and "Principal ₹9,800" pills, with "₹196 overdue + ₹196 current" when
/// part of it is overdue.
class InterestDueHeader extends StatelessWidget {
  const InterestDueHeader({required this.figures, super.key});

  final InterestPaymentFigures figures;

  @override
  Widget build(BuildContext context) {
    final f = figures;
    final overdue = f.overdueInterest.isPositive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            StatusPill(
              key: const ValueKey<String>('interest_due_now'),
              label: 'Interest due now ${formatInr(f.interestDueNow)}',
              kind: overdue ? StatusKind.overdue : StatusKind.upcoming,
              icon: Icons.schedule,
            ),
            StatusPill(
              key: const ValueKey<String>('principal_outstanding_pill'),
              label: 'Principal ${formatInr(f.principalOutstanding)}',
              kind: StatusKind.info,
              icon: Icons.account_balance_outlined,
            ),
          ],
        ),
        if (overdue) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${formatInr(f.overdueInterest)} overdue + '
            '${formatInr(f.currentInterest)} current',
            key: const ValueKey<String>('interest_due_breakdown'),
            style: AppTextStyles.bodySmTabular,
          ),
        ],
      ],
    );
  }
}
