import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/status_pill.dart';

/// A tinted full-width banner with an icon and text: overdue (terracotta
/// tint), excess (amber tint) or an info note (primarySubtle).
///
/// Optional: [onTap] makes the whole banner a link (with a chevron, e.g.
/// the rollover links), and [actionLabel] + [onAction] add one button
/// under the text (a null [onAction] shows it disabled).
class LedgerBanner extends StatelessWidget {
  const LedgerBanner({
    required this.text,
    required this.kind,
    required this.icon,
    this.onTap,
    this.tapLabel,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.actionKey,
    super.key,
  });

  final String text;
  final StatusKind kind;
  final IconData icon;

  /// Makes the banner a link.
  final VoidCallback? onTap;

  /// Screen-reader hint of [onTap] (e.g. "View previous loan").
  final String? tapLabel;

  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final fg = kind == StatusKind.info
        ? AppColors.textPrimary
        : kind.foreground;
    final link = onTap != null;
    final label = actionLabel;
    final content = Padding(
      padding: AppInsets.cardCompact,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            crossAxisAlignment: link
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, size: AppSizes.iconMd, color: kind.foreground),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  text,
                  style: link
                      ? AppTextStyles.labelLgTabular.copyWith(
                          color: AppColors.primary,
                        )
                      : AppTextStyles.bodyMdTabular.copyWith(color: fg),
                ),
              ),
              if (link)
                const Icon(Icons.chevron_right, color: AppColors.primary),
            ],
          ),
          if (label != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              key: actionKey,
              onPressed: onAction,
              icon: Icon(actionIcon ?? Icons.arrow_forward),
              label: Text(label),
            ),
          ],
        ],
      ),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: AppRadii.mdAll,
      side: kind == StatusKind.overdue
          ? const BorderSide(color: AppColors.overdueBorder)
          : BorderSide.none,
    );
    return Material(
      color: kind.tint,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: link
          ? Semantics(
              link: true,
              hint: tapLabel,
              child: InkWell(
                onTap: onTap,
                highlightColor: AppColors.pressed,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSizes.minTouchTarget,
                  ),
                  child: content,
                ),
              ),
            )
          : content,
    );
  }
}
