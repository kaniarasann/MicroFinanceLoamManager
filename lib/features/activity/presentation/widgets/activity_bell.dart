import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/activity/activity_feed.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../application/activity_providers.dart';

/// Owner-only bell that opens `/activity`, with a navy unread pill
/// ("99+" above 99). Renders nothing for collectors (and while the role is
/// unknown). The count updates when other members' entries sync; there is
/// no push.
class ActivityBell extends ConsumerWidget {
  const ActivityBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(currentRoleProvider) != Role.owner) {
      return const SizedBox.shrink();
    }
    final count = ref.watch(unreadActivityCountProvider);
    final label = activityBadgeLabel(count);
    final semantics = count == 0
        ? 'Activity, no new entries'
        : 'Activity, $label unread';
    final tooltip = count == 0
        ? 'Recent activity'
        : '$label new since you last looked · updates when the app syncs';
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: IconButton(
        key: const ValueKey<String>('activity_bell'),
        tooltip: tooltip,
        constraints: const BoxConstraints(
          minWidth: AppSizes.minTouchTarget,
          minHeight: AppSizes.minTouchTarget,
        ),
        onPressed: () => unawaited(context.push<void>(AppRoutes.activity)),
        icon: Badge(
          key: const ValueKey<String>('activity_badge'),
          isLabelVisible: count > 0,
          backgroundColor: AppColors.primary,
          textColor: AppColors.onPrimary,
          textStyle: AppTextStyles.labelMdStrongTabular,
          label: Text(
            label,
            key: const ValueKey<String>('activity_badge_label'),
          ),
          child: Icon(
            count > 0
                ? Icons.notifications_active_outlined
                : Icons.notifications_none_outlined,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}
