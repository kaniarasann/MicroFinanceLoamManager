import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/activity/activity_feed.dart';

/// "Today · 3 events": a day group's header in the feed.
class ActivityDayHeader extends StatelessWidget {
  const ActivityDayHeader({
    required this.label,
    required this.count,
    super.key,
  });

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(
          top: AppSpacing.md,
          bottom: AppSpacing.sm,
        ),
        child: Row(
          children: <Widget>[
            Expanded(child: Text(label, style: AppTextStyles.titleMdTabular)),
            Text(
              activityEventCount(count),
              style: AppTextStyles.labelMdTabular.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
