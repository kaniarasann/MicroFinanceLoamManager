import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';

/// "Interest earned this month" (Stitch 11f): a sage-tinted card with the
/// interest the interest-per-period loans earned this month and the
/// principal they recovered. The dashboard shows it only when
/// `PortfolioMetrics.showsInterestEarned` (upfront-only companies never
/// see it).
class InterestEarnedCard extends StatelessWidget {
  const InterestEarnedCard({
    required this.interestThisMonth,
    required this.principalThisMonth,
    super.key,
  });

  final Money interestThisMonth;
  final Money principalThisMonth;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label:
          'Interest earned this month ${formatInr(interestThisMonth)}. '
          'Principal recovered ${formatInr(principalThisMonth)}. '
          'From interest-per-period loans.',
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.collectedTint,
            border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
            borderRadius: AppRadii.lgAll,
          ),
          child: Padding(
            padding: AppInsets.cardCompact,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Row(
                  children: <Widget>[
                    Icon(
                      Icons.trending_up,
                      size: AppSizes.iconMd,
                      color: AppColors.collected,
                    ),
                    SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Interest earned this month',
                        style: AppTextStyles.titleMd,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: MoneyText(
                    interestThisMonth,
                    key: const ValueKey<String>('interest_earned_value'),
                    style: AppTextStyles.currencyDisplayTabular,
                    color: AppColors.collected,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Principal recovered ${formatInr(principalThisMonth)}',
                  key: const ValueKey<String>('interest_principal_recovered'),
                  style: AppTextStyles.bodyMdTabular,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  'From interest-per-period loans',
                  style: AppTextStyles.labelMd.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
