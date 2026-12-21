import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';
import '../../application/lender_view.dart';

/// "Owed to lenders": the principal outstanding to every lender, the
/// interest due today and the interest paid in the year ([paidLabel]:
/// "this year" or "in FY 2025-26"). Shown on the Lenders list and, with
/// [onView], as the lender summary on the Vault home.
class LenderSummaryCard extends StatelessWidget {
  const LenderSummaryCard({
    required this.totals,
    required this.paidLabel,
    this.onView,
    super.key,
  });

  final LenderTotals totals;

  /// "Interest paid this year" / "Interest paid in FY 2025-26".
  final String paidLabel;

  /// Shows a "View lenders" button (Vault home).
  final VoidCallback? onView;

  @override
  Widget build(BuildContext context) {
    final t = totals;
    final due = t.interestDue.isPositive;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.lgAll,
        border: Border.all(color: AppColors.border),
      ),
      child: Padding(
        padding: AppInsets.cardSpacious,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              container: true,
              label: 'Owed to lenders ${formatInr(t.outstanding)}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Owed to lenders',
                    style: AppTextStyles.bodyLg.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: MoneyText(
                      t.outstanding,
                      key: const ValueKey<String>('lender_total_outstanding'),
                      style: AppTextStyles.currencyDisplay,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: AppSpacing.lg),
            _row(
              'Interest due',
              MoneyText(
                t.interestDue,
                key: const ValueKey<String>('lender_total_due'),
                style: AppTextStyles.bodyLg,
                color: due ? AppColors.overdue : null,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _row(
              paidLabel,
              MoneyText(
                t.interestPaidInFy,
                key: const ValueKey<String>('lender_total_paid'),
                style: AppTextStyles.bodyLg,
              ),
            ),
            if (onView != null) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              OutlinedButton(
                key: const ValueKey<String>('vault_lenders'),
                onPressed: onView,
                child: Text(
                  t.count == 0
                      ? 'Add a lender'
                      : 'View ${t.count} ${t.count == 1 ? 'lender' : 'lenders'}',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(String label, Widget value) => Row(
    children: <Widget>[
      Expanded(
        child: Text(
          label,
          style: AppTextStyles.bodyLg.copyWith(color: AppColors.textSecondary),
        ),
      ),
      const SizedBox(width: AppSpacing.sm),
      value,
    ],
  );
}
