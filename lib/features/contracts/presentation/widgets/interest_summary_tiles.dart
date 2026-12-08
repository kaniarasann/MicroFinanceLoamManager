import 'package:flutter/material.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/activity/activity_builder.dart'
    show activityRatePercent;
import '../../../../domain/ledger/ledger.dart';
import '../../application/interest_labels.dart';

/// The four tiles of an interest loan (Stitch 11c): principal
/// outstanding, rate per period, interest collected, principal repaid.
class InterestSummaryTiles extends StatelessWidget {
  const InterestSummaryTiles({required this.interest, super.key});

  final InterestProjection interest;

  @override
  Widget build(BuildContext context) {
    final ip = interest;
    // The rate of the period running today; a recorded change that starts
    // later shows as a secondary "1.5% from 22 Dec" line.
    final rate = ip.rateBpsFor(ip.currentPeriodDue);
    final upcoming = ip.upcomingRateChange;
    Widget pair(Widget a, Widget b) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(child: a),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: b),
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        pair(
          _MoneyTile(
            key: const ValueKey<String>('tile_principal_outstanding'),
            label: 'Principal outstanding',
            value: ip.principalOutstanding,
          ),
          _Tile(
            key: const ValueKey<String>('tile_rate'),
            label: 'Rate',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  rateShortLabel(rate, ip.contract),
                  key: const ValueKey<String>('tile_rate_current'),
                  style: AppTextStyles.headlineLgTabular,
                ),
                if (upcoming != null)
                  Text(
                    '${activityRatePercent(upcoming.$2)} from '
                    '${formatCivilDateDayMonth(upcoming.$1)}',
                    key: const ValueKey<String>('tile_rate_upcoming'),
                    style: AppTextStyles.bodySmTabular.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        pair(
          _MoneyTile(
            key: const ValueKey<String>('tile_interest_collected'),
            label: 'Interest collected',
            value: ip.interestCollected,
            color: AppColors.collected,
          ),
          _MoneyTile(
            key: const ValueKey<String>('tile_principal_repaid'),
            label: 'Principal repaid',
            value: ip.principalCollected,
          ),
        ),
      ],
    );
  }
}

class _MoneyTile extends StatelessWidget {
  const _MoneyTile({
    required this.label,
    required this.value,
    this.color,
    super.key,
  });

  final String label;
  final Money value;
  final Color? color;

  @override
  Widget build(BuildContext context) => _Tile(
    label: label,
    child: MoneyText(
      value,
      style: AppTextStyles.headlineLg,
      color: color,
      maxLines: 2,
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        child,
      ],
    ),
  );
}
