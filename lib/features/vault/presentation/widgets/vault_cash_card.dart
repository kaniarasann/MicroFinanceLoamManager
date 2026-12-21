import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import 'vault_amount_text.dart';

/// The Vault headline: total cash in hand today (current FY) or the year's
/// closing total (a past FY), with "Across N accounts · as of …". A total
/// below ₹0 is terracotta and says so.
class VaultCashCard extends StatelessWidget {
  const VaultCashCard({
    required this.title,
    required this.total,
    required this.caption,
    super.key,
  });

  /// "Cash in hand" or "Closing balance".
  final String title;
  final Money total;

  /// "Across 3 accounts · as of 17 Dec 2026".
  final String caption;

  @override
  Widget build(BuildContext context) {
    final below = total.isNegative;
    return Semantics(
      container: true,
      label: '$title ${formatInr(total)}${below ? ', below ₹0' : ''}. $caption',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadii.lgAll,
          border: Border.all(color: AppColors.border),
        ),
        child: Padding(
          padding: AppInsets.cardSpacious,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: AppTextStyles.bodyLg.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: VaultAmountText(
                  key: const ValueKey<String>('vault_cash_total'),
                  amount: total,
                  signed: total,
                  showPlus: false,
                  negativeIsWarning: true,
                  style: AppTextStyles.currencyDisplay,
                ),
              ),
              if (below)
                Text(
                  'Below ₹0',
                  style: AppTextStyles.bodyMd.copyWith(
                    color: AppColors.overdue,
                  ),
                ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                caption,
                key: const ValueKey<String>('vault_cash_caption'),
                style: AppTextStyles.bodyMdTabular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
