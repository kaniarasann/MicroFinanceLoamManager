import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/activity/activity_builder.dart';
import '../../../../domain/activity/activity_feed.dart';
import '../../../../domain/models/models.dart';
import '../../../company/presentation/widgets/member_avatar.dart';
import '../activity_visuals.dart';

/// One feed row: the actor's initials avatar, who and what (summary with
/// tabular amounts), the type pill (icon + label), the reason or the first
/// before → after, the IST time, an unread dot and the "Recorded offline"
/// pill.
class ActivityTile extends StatelessWidget {
  const ActivityTile({
    required this.event,
    required this.onTap,
    this.unread = false,
    this.selected = false,
    super.key,
  });

  final ActivityEvent event;
  final VoidCallback onTap;
  final bool unread;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final offline = activityOfflineLabel(e);
    final change = e.changes?.length == 1 ? e.changes!.first : null;
    // Interest-loan entries lead with their rate / period / split brief.
    final brief = activityInterestBrief(e);
    final reason = e.reason == null ? null : 'Reason: ${e.reason}';
    final detail = brief != null
        ? (reason == null ? brief : '$brief · $reason')
        : reason ??
              (change != null
                  ? '${change.field}: ${change.before ?? '—'} → ${change.after ?? '—'}'
                  : activityChangesLabel(e));
    final time = activityTimeLabel(e.occurredAt);
    return Semantics(
      button: true,
      selected: selected,
      label: unread ? 'Unread' : null,
      child: InkWell(
        key: ValueKey<String>('activity_tile_${e.id}'),
        onTap: onTap,
        highlightColor: AppColors.pressed,
        splashColor: AppColors.track,
        child: Container(
          color: selected ? AppColors.primarySubtle : null,
          constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
          padding: AppInsets.settingsRow,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              MemberAvatar(name: e.actorName),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${e.actorName} · ${activityRoleLabel(e.actorRole)}',
                      style: AppTextStyles.labelMd.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      activitySummary(e),
                      style: AppTextStyles.bodyMdTabular.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (detail != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        detail,
                        key: ValueKey<String>('activity_tile_detail_${e.id}'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodySmTabular.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: <Widget>[
                        activityEventPill(e),
                        if (offline != null)
                          StatusPill(
                            key: ValueKey<String>('activity_offline_${e.id}'),
                            label: offline,
                            kind: StatusKind.neutral,
                            icon: Icons.cloud_sync_outlined,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(
                    time,
                    style: AppTextStyles.labelMdTabular.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (unread) ...<Widget>[
                    const SizedBox(height: AppSpacing.sm),
                    Container(
                      key: ValueKey<String>('activity_unread_${e.id}'),
                      width: AppSizes.unreadDot,
                      height: AppSizes.unreadDot,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
