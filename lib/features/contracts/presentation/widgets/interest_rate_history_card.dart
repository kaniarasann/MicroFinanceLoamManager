import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../domain/activity/activity_builder.dart'
    show activityRatePercent;
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/reports/report_range.dart' show istCivilDateOf;
import '../../application/interest_labels.dart';

/// "Rate history" (Stitch 11c): the starting rate, then each rate change
/// (from date, old → new, who and when, note). Owners get "Change rate".
class InterestRateHistoryCard extends StatelessWidget {
  const InterestRateHistoryCard({
    required this.interest,
    this.onChangeRate,
    super.key,
  });

  final InterestProjection interest;

  /// Owner only, active loans.
  final VoidCallback? onChangeRate;

  @override
  Widget build(BuildContext context) {
    final ip = interest;
    final c = ip.contract;
    final per = ratePeriodNoun(c);
    final secondary = AppTextStyles.bodySmTabular.copyWith(
      color: AppColors.textSecondary,
    );
    return AppCard(
      key: const ValueKey<String>('rate_history_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(
                child: Text('Rate history', style: AppTextStyles.headlineSm),
              ),
              if (onChangeRate != null)
                TextButton(
                  key: const ValueKey<String>('change_rate'),
                  onPressed: onChangeRate,
                  child: const Text('Change rate'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '${ratePercentFixed(c.interestRateBps ?? 0)} per $per · from '
            '${formatCivilDate(c.disbursedOn)}',
            key: const ValueKey<String>('rate_history_start'),
            style: AppTextStyles.bodyMdTabular,
          ),
          for (final r in ip.rateHistory) ...<Widget>[
            const Divider(height: AppSpacing.md),
            Text(
              '${ratePercentFixed(r.rateBpsAfter)} per $per · from '
              '${formatCivilDate(r.effectiveFrom)}',
              key: ValueKey<String>('rate_history_${r.eventId}'),
              style: AppTextStyles.bodyMdTabular,
            ),
            Text(
              '${r.rateBpsBefore == null ? '' : '${activityRatePercent(r.rateBpsBefore!)} → '}'
              '${activityRatePercent(r.rateBpsAfter)} · ${r.recordedByName} · '
              '${formatCivilDate(istCivilDateOf(r.recordedAt))}',
              style: secondary,
            ),
            if (r.note != null && r.note!.trim().isNotEmpty)
              Text(r.note!, style: secondary),
          ],
        ],
      ),
    );
  }
}
