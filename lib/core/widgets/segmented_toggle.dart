import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One option of a [SegmentedToggle].
class ToggleSegment<T> {
  const ToggleSegment({required this.value, required this.label});

  final T value;
  final String label;
}

/// Pill segmented control: `primarySubtle` track, selected segment white
/// with navy text. Track + segment = 48dp touch height.
class SegmentedToggle<T> extends StatelessWidget {
  const SegmentedToggle({
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.expand = false,
    this.scrollable = false,
    this.wrapLabels = false,
    super.key,
  });

  final List<ToggleSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Stretch segments to fill the available width.
  final bool expand;

  /// With [expand]: segments fill the width in proportion to their labels
  /// when every label fits; otherwise they keep their natural width and the
  /// track scrolls sideways (narrow phones, large text scales), so no label
  /// is cut.
  final bool scrollable;

  /// Long labels wrap onto a second line (centred) instead of being cut,
  /// so two long options stay side by side on narrow phones and at large
  /// text scales.
  final bool wrapLabels;

  @override
  Widget build(BuildContext context) {
    if (expand && scrollable) return _scrollable(context);
    return _track(<Widget>[
      for (final segment in segments) _wrap(_segment(segment)),
    ], fill: expand);
  }

  Widget _segment(
    ToggleSegment<T> segment, {
    EdgeInsets padding = AppInsets.segment,
  }) => _Segment(
    label: segment.label,
    padding: padding,
    wrap: wrapLabels,
    selected: segment.value == selected,
    onTap: () => onChanged(segment.value),
  );

  Widget _track(List<Widget> children, {required bool fill}) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.primarySubtle,
      borderRadius: AppRadii.fullAll,
    ),
    child: Padding(
      padding: AppInsets.segmentTrackH,
      child: Row(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        children: children,
      ),
    ),
  );

  Widget _scrollable(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final widths = <double>[
      for (final s in segments) _labelWidth(s.label, scaler, direction),
      // Dense padding: four labels still fit a 400dp phone.
    ];
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final need =
            AppInsets.segmentTrack.horizontal +
            widths.fold<double>(0, (double a, double b) => a + b);
        if (need <= constraints.maxWidth) {
          return _track(<Widget>[
            for (var i = 0; i < segments.length; i++)
              Expanded(
                flex: widths[i].ceil(),
                child: _segment(segments[i], padding: AppInsets.segmentDense),
              ),
          ], fill: true);
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: _track(<Widget>[
            for (final s in segments)
              _segment(s, padding: AppInsets.segmentDense),
          ], fill: false),
        );
      },
    );
  }

  /// A segment's natural width: its label plus [AppInsets.segmentDense].
  static double _labelWidth(
    String label,
    TextScaler scaler,
    TextDirection direction,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: AppTextStyles.labelLgTabular),
      textDirection: direction,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    final width = painter.width + AppInsets.segmentDense.horizontal;
    painter.dispose();
    return width;
  }

  Widget _wrap(Widget child) => expand ? Expanded(child: child) : child;
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.padding,
    this.wrap = false,
  });

  final String label;
  final EdgeInsets padding;
  final bool wrap;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The visible pill is 40dp; the track's 4dp above and below is part of
    // the tap area, so the segment meets the 48dp touch-target rule.
    final pill = Material(
      color: selected ? AppColors.surface : AppColors.transparent,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.segmentHeight),
          child: Padding(
            padding: padding,
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                maxLines: wrap ? 2 : 1,
                textAlign: wrap ? TextAlign.center : null,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.labelLgTabular.copyWith(
                  color: selected ? AppColors.primary : AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      selected: selected,
      button: true,
      inMutuallyExclusiveGroup: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        excludeFromSemantics: true,
        child: Padding(padding: AppInsets.segmentHit, child: pill),
      ),
    );
  }
}
