import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Record payment's one-line split summary (IA §7.3 item 5), e.g.
/// "₹392 interest · ₹108 principal". With a [detail], tapping the line
/// opens and closes it (the full split card) under the line; the line is
/// at least 48dp tall and announced as a button with its state.
class SplitSummaryLine extends StatelessWidget {
  const SplitSummaryLine({
    required this.text,
    this.detail,
    this.expanded = false,
    this.onExpandedChanged,
    this.color = AppColors.textPrimary,
    super.key,
  });

  final String text;

  /// The full split, shown under the line while [expanded].
  final Widget? detail;
  final bool expanded;
  final ValueChanged<bool>? onExpandedChanged;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      style: AppTextStyles.labelLgTabular.copyWith(color: color),
    );
    final detail = this.detail;
    if (detail == null) return label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(
          button: true,
          expanded: expanded,
          child: InkWell(
            onTap: () => onExpandedChanged?.call(!expanded),
            borderRadius: AppRadii.baseAll,
            highlightColor: AppColors.pressed,
            splashColor: AppColors.track,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.minTouchTarget,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(child: label),
                  const SizedBox(width: AppSpacing.xs),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: AppMotion.expand,
                    child: const ExcludeSemantics(
                      child: Icon(
                        Icons.expand_more,
                        size: AppSizes.iconMd,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (expanded) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          detail,
        ],
      ],
    );
  }
}
