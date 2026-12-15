import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../status_pill.dart';

/// One labelled row of [MonthlyOutcomeRows]: a count per month.
final class OutcomeSeries {
  const OutcomeSeries({
    required this.label,
    required this.values,
    required this.kind,
  });

  /// Row label ("On time"); identity never rests on the colour alone.
  final String label;

  /// One count per month, oldest first (same length as the month labels).
  final List<int> values;

  /// Status colour of the bars / markers.
  final StatusKind kind;

  int get total => values.fold<int>(0, (int a, int b) => a + b);
}

/// Month-by-month outcomes as small multiples (Section 2, Architecture
/// Decision 6): a [markers] row (one diamond per month with any) and one
/// separately labelled row of small bars per [series], all on one shared
/// y-scale, with the row total on the right and month initials underneath.
/// Rows are never stacked, so amber and terracotta are never adjacent
/// unlabelled segments.
///
/// Tapping a month (any row) shows [detailFor] that month in a tooltip line
/// under the chart. The whole chart is one [Semantics] node labelled
/// [semanticsLabel]. When every count is 0 it shows [emptyMessage].
class MonthlyOutcomeRows extends StatefulWidget {
  const MonthlyOutcomeRows({
    required this.monthInitials,
    required this.series,
    required this.detailFor,
    required this.semanticsLabel,
    required this.emptyMessage,
    this.markers,
    this.hint = 'Tap a month for details',
    super.key,
  });

  /// One initial per month ("J"), oldest first.
  final List<String> monthInitials;
  final List<OutcomeSeries> series;
  final OutcomeSeries? markers;

  /// Tooltip text of month `i`.
  final String Function(int month) detailFor;
  final String semanticsLabel;
  final String emptyMessage;
  final String hint;

  @override
  State<MonthlyOutcomeRows> createState() => _MonthlyOutcomeRowsState();
}

class _MonthlyOutcomeRowsState extends State<MonthlyOutcomeRows> {
  int? _selected;

  void _select(int month) =>
      setState(() => _selected = _selected == month ? null : month);

  @override
  Widget build(BuildContext context) {
    final markers = widget.markers;
    final empty =
        widget.series.every((OutcomeSeries s) => s.total == 0) &&
        (markers == null || markers.total == 0);
    if (empty) {
      return Semantics(
        container: true,
        label: widget.emptyMessage,
        child: ExcludeSemantics(
          child: Padding(
            key: const ValueKey<String>('outcome_rows_empty'),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Text(
              widget.emptyMessage,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMd.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }
    var peak = 1;
    for (final s in widget.series) {
      for (final v in s.values) {
        peak = math.max(peak, v);
      }
    }
    final selected = _selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          key: const ValueKey<String>('outcome_rows_semantics'),
          container: true,
          label: widget.semanticsLabel,
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (markers != null) ...<Widget>[
                  _Row(
                    key: const ValueKey<String>('outcome_row_markers'),
                    series: markers,
                    plot: _MarkerPlot(
                      series: markers,
                      selected: selected,
                      onTap: _select,
                    ),
                  ),
                  const Divider(height: 1),
                ],
                for (var i = 0; i < widget.series.length; i++) ...<Widget>[
                  _Row(
                    key: ValueKey<String>('outcome_row_$i'),
                    series: widget.series[i],
                    plot: _BarPlot(
                      series: widget.series[i],
                      peak: peak,
                      selected: selected,
                      onTap: _select,
                    ),
                  ),
                  const Divider(height: 1),
                ],
                const SizedBox(height: AppSpacing.xs),
                _Row(
                  plot: Row(
                    children: <Widget>[
                      for (final m in widget.monthInitials)
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              m,
                              style: AppTextStyles.labelMd.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (selected == null)
          Text(
            widget.hint,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySm,
          )
        else
          Semantics(
            liveRegion: true,
            child: DecoratedBox(
              key: const ValueKey<String>('outcome_rows_tooltip'),
              decoration: const BoxDecoration(
                color: AppColors.tooltip,
                borderRadius: AppRadii.baseAll,
              ),
              child: Padding(
                padding: AppInsets.tooltip,
                child: Text(
                  widget.detailFor(selected),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodySmTabular.copyWith(
                    color: AppColors.onPrimary,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Label column · plot · total column.
class _Row extends StatelessWidget {
  const _Row({required this.plot, this.series, super.key});

  final Widget plot;
  final OutcomeSeries? series;

  @override
  Widget build(BuildContext context) {
    final s = series;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: s == null ? 0 : AppSpacing.sm),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: AppSizes.outcomeLabelWidth,
            child: s == null
                ? null
                : Text(s.label, style: AppTextStyles.bodyMd, maxLines: 2),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(child: plot),
          const SizedBox(width: AppSpacing.sm),
          SizedBox(
            width: AppSizes.outcomeTotalWidth,
            child: s == null
                ? null
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${s.total}',
                      key: const ValueKey<String>('outcome_row_total'),
                      textAlign: TextAlign.end,
                      style: AppTextStyles.labelLgTabular,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Twelve equal tap cells over a plot (a month per cell).
class _TapCells extends StatelessWidget {
  const _TapCells({required this.count, required this.onTap});

  final int count;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      for (var i = 0; i < count; i++)
        Expanded(
          child: GestureDetector(
            key: ValueKey<String>('outcome_month_$i'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onTap(i),
          ),
        ),
    ],
  );
}

class _BarPlot extends StatelessWidget {
  const _BarPlot({
    required this.series,
    required this.peak,
    required this.selected,
    required this.onTap,
  });

  final OutcomeSeries series;
  final int peak;
  final int? selected;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final color = series.kind.foreground;
    return SizedBox(
      height: AppSizes.outcomeRowHeight,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: peak.toDouble(),
                alignment: BarChartAlignment.spaceAround,
                barTouchData: const BarTouchData(enabled: false),
                titlesData: const FlTitlesData(show: false),
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(
                  show: true,
                  border: const Border(
                    bottom: BorderSide(
                      color: AppColors.track,
                      width: AppSizes.chartGridLine,
                    ),
                  ),
                ),
                barGroups: <BarChartGroupData>[
                  for (var i = 0; i < series.values.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: <BarChartRodData>[
                        BarChartRodData(
                          toY: series.values[i].toDouble(),
                          width: AppSizes.outcomeBarWidth,
                          color: color,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(AppRadii.sm),
                          ),
                          backDrawRodData: BackgroundBarChartRodData(
                            show: selected == i,
                            toY: peak.toDouble(),
                            color: AppColors.track,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              duration: Duration.zero,
            ),
          ),
          Positioned.fill(
            child: _TapCells(count: series.values.length, onTap: onTap),
          ),
        ],
      ),
    );
  }
}

class _MarkerPlot extends StatelessWidget {
  const _MarkerPlot({
    required this.series,
    required this.selected,
    required this.onTap,
  });

  final OutcomeSeries series;
  final int? selected;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: AppSizes.outcomeRowHeight,
    child: Stack(
      children: <Widget>[
        Positioned.fill(
          child: Row(
            children: <Widget>[
              for (var i = 0; i < series.values.length; i++)
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: selected == i
                          ? AppColors.track
                          : AppColors.transparent,
                      borderRadius: AppRadii.smAll,
                    ),
                    child: series.values[i] == 0
                        ? const SizedBox.expand()
                        : Center(
                            child: Transform.rotate(
                              angle: math.pi / 4,
                              child: Container(
                                key: ValueKey<String>('outcome_marker_$i'),
                                width: AppSizes.outcomeMarker,
                                height: AppSizes.outcomeMarker,
                                color: series.kind.foreground,
                              ),
                            ),
                          ),
                  ),
                ),
            ],
          ),
        ),
        Positioned.fill(
          child: _TapCells(count: series.values.length, onTap: onTap),
        ),
      ],
    ),
  );
}
