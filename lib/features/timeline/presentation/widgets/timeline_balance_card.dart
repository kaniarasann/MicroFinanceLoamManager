import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/charts/balance_line_chart.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../application/timeline_copy.dart';
import '../timeline_visuals.dart';

/// The loan's balance chart (G-1) above the timeline list. Every value
/// is the timeline's [LoanTimeline.balanceSeries], the same walk that gives
/// each list entry its `balanceAfter` (G-5). With no balance event yet
/// (only "Loan created") it shows the empty state.
class TimelineBalanceCard extends StatelessWidget {
  const TimelineBalanceCard({
    required this.timeline,
    required this.today,
    this.selectedId,
    this.onMarkerTap,
    super.key,
  });

  final LoanTimeline timeline;
  final CivilDate today;
  final String? selectedId;
  final ValueChanged<String>? onMarkerTap;

  @override
  Widget build(BuildContext context) {
    final s = timeline.balanceSeries;
    final empty = s.markers.isEmpty;
    return AppCard(
      key: const ValueKey<String>('timeline_balance_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  chartTitle(s.measure),
                  style: AppTextStyles.headlineSm,
                ),
              ),
              MoneyText(s.end, key: const ValueKey<String>('balance_end')),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          BalanceLineChart(
            points: empty
                ? const <LinePoint>[]
                : <LinePoint>[
                    for (final p in s.points)
                      LinePoint(p.date, p.balance, p.entryId),
                  ],
            markers: <LineMarker>[
              for (final m in s.markers)
                LineMarker(
                  id: m.entryId,
                  date: m.date,
                  value: m.balance,
                  glyph: markerGlyph(m.kind),
                  color: markerColor(m.kind),
                  label: markerLabel(m.kind),
                  tooltip: markerTooltip(
                    m,
                    timeline.entryById(m.entryId),
                    s.measure,
                    today,
                  ),
                ),
            ],
            semanticsLabel: empty ? '' : balanceSummary(s, today),
            emptyMessage:
                'No payments or changes yet. The line starts with the '
                'first one.',
            selectedId: selectedId,
            onMarkerTap: onMarkerTap,
          ),
          if (!empty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            ExcludeSemantics(
              child: Text(
                balanceSummary(s, today),
                key: const ValueKey<String>('balance_summary'),
                style: AppTextStyles.bodySmTabular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            if (s.downSampled) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Busy days are thinned out on the line; every event keeps '
                'its marker.',
                style: AppTextStyles.bodySm.copyWith(
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
