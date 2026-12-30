import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// One answer of a step-flow question ("New loan" / "Existing loan"): an
/// icon, a title and a line of body copy. Selected = `primarySubtle` fill,
/// a 2px `borderFocus` border and a check icon (never a navy fill: the
/// footer primary is the screen's one navy fill).
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    required this.title,
    required this.body,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String title;
  final String body;
  final IconData icon;
  final bool selected;

  /// Null disables the card (e.g. while a save is in flight).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      side: selected
          ? const BorderSide(
              color: AppColors.borderFocus,
              width: AppSizes.choiceCardSelectedBorder,
            )
          : const BorderSide(color: AppColors.border),
      borderRadius: AppRadii.lgAll,
    );
    return Semantics(
      selected: selected,
      button: true,
      label: '$title\n$body',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? AppColors.primarySubtle : AppColors.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          highlightColor: AppColors.pressed,
          splashColor: AppColors.track,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.choiceCardMinHeight,
            ),
            child: Padding(
              padding: AppInsets.cardCompact,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(icon, size: AppSizes.iconMd, color: AppColors.primary),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(title, style: AppTextStyles.titleMd),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          body,
                          style: AppTextStyles.bodyMd.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Icon(
                    selected ? Icons.check_circle : Icons.circle_outlined,
                    size: AppSizes.iconMd,
                    color: selected ? AppColors.primary : AppColors.border,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
