import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../money/inr_format.dart';
import '../../money/money.dart';
import '../../theme/app_theme.dart';
import '../../time/civil_date.dart';
import 'chart_scale.dart';

/// One point of a [BalanceLineChart] line. Several points may share a
/// date (they are spread across that day, in order).
final class LinePoint {
  const LinePoint(this.date, this.value, [this.id]);

  final CivilDate date;
  final Money value;

  /// The event that produced it (markers with the same id sit on it).
  final String? id;
}

/// A labelled marker on a [BalanceLineChart]. Identity is the [glyph] and
/// the [label] (legend and tooltip), never the [color] alone.
final class LineMarker {
  const LineMarker({
    required this.id,
    required this.date,
    required this.value,
    required this.glyph,
    required this.color,
    required this.label,
    required this.tooltip,
  });

  final String id;
  final CivilDate date;
  final Money value;
  final IconData glyph;

  /// An [AppColors] token.
  final Color color;

  /// Legend name of this marker's kind ("Payment").
  final String label;

  /// Tooltip text shown when the marker is tapped.
  final String tooltip;
}

/// A money line over time (fl_chart): one y-axis from ₹0 with short ₹
/// labels, 1px `track` gridlines, a 2dp navy step line, and glyph marker
/// dots. Tapping a marker shows its tooltip and calls [onMarkerTap];
/// [selectedId] (driven by the parent) keeps that marker's tooltip shown.
/// The plot is one [Semantics] node labelled [semanticsLabel]. With no
/// [points] it shows [emptyMessage] instead of a plot.
class BalanceLineChart extends StatelessWidget {
  const BalanceLineChart({
    required this.points,
    required this.markers,
    required this.semanticsLabel,
    required this.emptyMessage,
    this.selectedId,
    this.onMarkerTap,
    super.key,
  });

  /// Chronological.
  final List<LinePoint> points;
  final List<LineMarker> markers;
  final String semanticsLabel;
  final String emptyMessage;
  final String? selectedId;
  final ValueChanged<String>? onMarkerTap;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return Semantics(
        container: true,
        label: emptyMessage,
        child: ExcludeSemantics(
          child: SizedBox(
            key: const ValueKey<String>('balance_chart_empty'),
            height: AppSizes.chartHeight,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(
                    Icons.show_chart,
                    size: AppSizes.iconLg,
                    color: AppColors.textTertiary,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    emptyMessage,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodyMd.copyWith(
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
    final legend = <String, LineMarker>{};
    for (final m in markers) {
      legend.putIfAbsent(m.label, () => m);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          key: const ValueKey<String>('balance_chart_semantics'),
          container: true,
          label: semanticsLabel,
          child: ExcludeSemantics(
            child: SizedBox(height: AppSizes.chartHeight, child: _plot()),
          ),
        ),
        if (legend.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          ExcludeSemantics(
            child: Wrap(
              key: const ValueKey<String>('balance_chart_legend'),
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                for (final m in legend.values)
                  _LegendGlyph(glyph: m.glyph, color: m.color, label: m.label),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _plot() {
    final start = points.first.date;
    // Spread same-day points across their day so each event (and its
    // marker) has its own x.
    final pointX = <double>[];
    final xById = <String, double>{};
    var i = 0;
    while (i < points.length) {
      var j = i;
      while (j < points.length && points[j].date == points[i].date) {
        j++;
      }
      final n = j - i;
      final base = start.daysBetween(points[i].date).toDouble();
      for (var k = 0; k < n; k++) {
        final x = base + k / n;
        pointX.add(x);
        final id = points[i + k].id;
        if (id != null) xById[id] = x;
      }
      i = j;
    }
    const minX = 0.0;
    final maxX = pointX.last > minX ? pointX.last : minX + 1;
    var peak = 0;
    for (final p in points) {
      if (p.value.paise > peak) peak = p.value.paise;
    }
    for (final m in markers) {
      if (m.value.paise > peak) peak = m.value.paise;
    }
    final step = niceAxisStep(peak / 100);
    final maxY = step * 4;
    final span = maxX - minX;
    final xInterval = (span / 3).ceilToDouble().clamp(1.0, double.infinity);

    final line = LineChartBarData(
      spots: <FlSpot>[
        for (var p = 0; p < points.length; p++)
          FlSpot(pointX[p], points[p].value.paise / 100),
      ],
      isStepLineChart: true,
      // Hold each balance until the next event, then drop on that day (the
      // default "middle" step drew drops days before the payment).
      lineChartStepData: const LineChartStepData(
        stepDirection: LineChartStepData.stepDirectionForward,
      ),
      color: AppColors.primary,
      barWidth: AppSizes.chartLineWidth,
      dotData: const FlDotData(show: false),
    );
    final markerSpots = <FlSpot>[
      for (final m in markers)
        FlSpot(
          xById[m.id] ?? start.daysBetween(m.date).toDouble(),
          m.value.paise / 100,
        ),
    ];
    final selectedIndex = markers.indexWhere(
      (LineMarker m) => m.id == selectedId,
    );
    final markerBar = LineChartBarData(
      spots: markerSpots,
      color: AppColors.transparent,
      barWidth: 0,
      dotData: FlDotData(
        getDotPainter: (FlSpot s, double _, LineChartBarData _, int index) =>
            _MarkerPainter(
              glyph: markers[index].glyph,
              color: markers[index].color,
              selected: index == selectedIndex,
            ),
      ),
    );

    return LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: 0,
        maxY: maxY,
        clipData: const FlClipData.none(),
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: step,
          getDrawingHorizontalLine: (double _) => const FlLine(
            color: AppColors.track,
            strokeWidth: AppSizes.chartGridLine,
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: AppSizes.chartAxisReserved,
              interval: step,
              getTitlesWidget: (double v, TitleMeta meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  formatInrShort(Money((v * 100).round())),
                  style: AppTextStyles.bodySmTabular,
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: AppSizes.chartBottomReserved,
              interval: xInterval,
              getTitlesWidget: (double v, TitleMeta meta) {
                final isEnd = v == meta.max;
                final show =
                    isEnd ||
                    (v == v.roundToDouble() && meta.max - v >= xInterval * 0.5);
                return SideTitleWidget(
                  meta: meta,
                  fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                  child: Text(
                    show
                        ? formatCivilDateDayMonth(start.addDays(v.floor()))
                        : '',
                    style: AppTextStyles.bodySmTabular,
                    maxLines: 1,
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: <LineChartBarData>[line, markerBar],
        showingTooltipIndicators: selectedIndex < 0
            ? const <ShowingTooltipIndicators>[]
            : <ShowingTooltipIndicators>[
                ShowingTooltipIndicators(<LineBarSpot>[
                  LineBarSpot(markerBar, 1, markerSpots[selectedIndex]),
                ]),
              ],
        lineTouchData: LineTouchData(
          handleBuiltInTouches: false,
          touchSpotThreshold: AppSizes.chartMarkerHitRadius,
          getTouchedSpotIndicator: (LineChartBarData _, List<int> indexes) =>
              <TouchedSpotIndicatorData?>[for (final _ in indexes) null],
          touchCallback: (FlTouchEvent event, LineTouchResponse? response) {
            if (event is! FlTapUpEvent || onMarkerTap == null) return;
            final spots = response?.lineBarSpots;
            if (spots == null) return;
            for (final s in spots) {
              if (s.barIndex == 1 && s.spotIndex < markers.length) {
                onMarkerTap!(markers[s.spotIndex].id);
                return;
              }
            }
          },
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (LineBarSpot _) => AppColors.tooltip,
            tooltipBorderRadius: AppRadii.baseAll,
            tooltipPadding: AppInsets.tooltip,
            maxContentWidth: AppSizes.chartTooltipMaxWidth,
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItems: (List<LineBarSpot> spots) => <LineTooltipItem?>[
              for (final s in spots)
                s.barIndex == 1 && s.spotIndex < markers.length
                    ? LineTooltipItem(
                        markers[s.spotIndex].tooltip,
                        AppTextStyles.bodySmTabular.copyWith(
                          color: AppColors.onPrimary,
                        ),
                        textAlign: TextAlign.start,
                      )
                    : null,
            ],
          ),
        ),
      ),
    );
  }
}

/// A marker dot: [color] fill, a surface ring and a white [glyph], larger
/// with a navy outer ring when [selected].
final class _MarkerPainter extends FlDotPainter {
  const _MarkerPainter({
    required this.glyph,
    required this.color,
    required this.selected,
  });

  final IconData glyph;
  final Color color;
  final bool selected;

  double get _radius => selected
      ? AppSizes.chartMarkerRadiusSelected
      : AppSizes.chartMarkerRadius;

  @override
  void draw(Canvas canvas, FlSpot spot, Offset offsetInCanvas) {
    final r = _radius;
    if (selected) {
      canvas.drawCircle(
        offsetInCanvas,
        r + AppSizes.chartMarkerRing,
        Paint()..color = AppColors.primary,
      );
    }
    canvas
      ..drawCircle(offsetInCanvas, r, Paint()..color = AppColors.surface)
      ..drawCircle(
        offsetInCanvas,
        r - AppSizes.chartMarkerRing,
        Paint()..color = color,
      );
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(glyph.codePoint),
        // labelMd is 12dp: the glyph size.
        style: AppTextStyles.labelMd.copyWith(
          fontFamily: glyph.fontFamily,
          package: glyph.fontPackage,
          fontVariations: const <FontVariation>[],
          letterSpacing: 0,
          height: 1,
          color: AppColors.onPrimary,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offsetInCanvas - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  @override
  Size getSize(FlSpot spot) {
    final d = (_radius + AppSizes.chartMarkerRing) * 2;
    return Size(d, d);
  }

  @override
  Color get mainColor => color;

  @override
  FlDotPainter lerp(FlDotPainter a, FlDotPainter b, double t) => b;

  @override
  List<Object?> get props => <Object?>[glyph, color, selected];
}

class _LegendGlyph extends StatelessWidget {
  const _LegendGlyph({
    required this.glyph,
    required this.color,
    required this.label,
  });

  final IconData glyph;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Container(
        width: AppSizes.iconSm,
        height: AppSizes.iconSm,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(
          glyph,
          size: AppSizes.legendSwatch,
          color: AppColors.onPrimary,
        ),
      ),
      const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
      Flexible(
        child: Text(
          label,
          style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
        ),
      ),
    ],
  );
}
