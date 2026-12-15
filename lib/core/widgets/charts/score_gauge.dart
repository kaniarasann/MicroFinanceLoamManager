import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../status_pill.dart';

/// A 0–100% score as a half ring (fl_chart [PieChart]): the value arc in
/// the [kind] colour on a `track` arc, the percent in the centre (Plus
/// Jakarta Sans, tabular) and, unless [compact], a band pill (label + icon,
/// so colour is never the only signal).
///
/// With [percent] null (not enough history) the ring is all track and no
/// percentage is shown. The whole gauge is one [Semantics] node labelled
/// [semanticsLabel].
class ScoreGauge extends StatelessWidget {
  const ScoreGauge({
    required this.percent,
    required this.label,
    required this.icon,
    required this.kind,
    required this.semanticsLabel,
    this.compact = false,
    super.key,
  });

  /// 0–100, or null for "no score".
  final int? percent;

  /// Band label ("Fair") shown in the pill.
  final String label;
  final IconData icon;

  /// Status colour of the arc and pill.
  final StatusKind kind;
  final String semanticsLabel;

  /// Smaller ring, no pill (the caller lays the band out beside it).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final diameter = compact
        ? AppSizes.gaugeDiameterCompact
        : AppSizes.gaugeDiameter;
    final thickness = compact
        ? AppSizes.gaugeThicknessCompact
        : AppSizes.gaugeThickness;
    final value = percent?.clamp(0, 100);
    final sections = <PieChartSectionData>[
      if (value != null && value > 0)
        PieChartSectionData(
          value: value.toDouble(),
          color: kind.foreground,
          radius: thickness,
          showTitle: false,
        ),
      if (value == null || value < 100)
        PieChartSectionData(
          value: (100 - (value ?? 0)).toDouble(),
          color: AppColors.track,
          radius: thickness,
          showTitle: false,
        ),
      // The lower half, never drawn.
      PieChartSectionData(
        value: 100,
        color: AppColors.transparent,
        radius: thickness,
        showTitle: false,
      ),
    ];
    final ring = SizedBox(
      width: diameter,
      height: diameter / 2,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: diameter,
          maxHeight: diameter,
          child: SizedBox(
            width: diameter,
            height: diameter,
            child: PieChart(
              PieChartData(
                sections: sections,
                startDegreeOffset: 180,
                centerSpaceRadius: diameter / 2 - thickness,
                sectionsSpace: 0,
                pieTouchData: PieTouchData(enabled: false),
                borderData: FlBorderData(show: false),
              ),
              duration: Duration.zero,
            ),
          ),
        ),
      ),
    );
    final number = value == null
        ? const SizedBox.shrink()
        : SizedBox(
            width: diameter - 2 * thickness - AppSpacing.sm,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$value%',
                key: const ValueKey<String>('score_gauge_percent'),
                style:
                    (compact
                            ? AppTextStyles.headlineSmTabular
                            : AppTextStyles.currencyDisplayTabular)
                        .copyWith(color: AppColors.primary),
              ),
            ),
          );
    return Semantics(
      key: const ValueKey<String>('score_gauge'),
      container: true,
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Stack(
              alignment: Alignment.bottomCenter,
              children: <Widget>[ring, number],
            ),
            if (!compact) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              StatusPill(label: label, kind: kind, icon: icon, maxLines: 2),
            ],
          ],
        ),
      ),
    );
  }
}
