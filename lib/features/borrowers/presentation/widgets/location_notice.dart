import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// One status line of the location UI: an icon plus text in a status
/// colour (never colour alone).
class LocationNotice extends StatelessWidget {
  const LocationNotice({
    required this.icon,
    required this.color,
    required this.text,
    this.textColor,
    super.key,
  });

  final IconData icon;
  final Color color;
  final String text;

  /// Defaults to [color]. Amber text is too faint on white, so warnings
  /// pass [AppColors.textPrimary].
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(icon, size: AppSizes.iconSm, color: color),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            text,
            style: AppTextStyles.bodySmTabular.copyWith(
              color: textColor ?? color,
            ),
          ),
        ),
      ],
    );
  }
}
