import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/activity/activity_builder.dart';
import '../../../../domain/activity/activity_feed.dart';
import '../../../../domain/models/models.dart';
import '../../../company/presentation/widgets/member_avatar.dart';
import '../activity_visuals.dart';
import 'activity_changes_table.dart';

/// One entry in full: who, when, the type pill, the summary, the amount,
/// the before → after table for edits, the reason (cancel, reversal,
/// waiver) and "Open loan" / "Open borrower" links.
class ActivityDetailPane extends StatelessWidget {
  const ActivityDetailPane({
    required this.event,
    required this.today,
    super.key,
  });

  final ActivityEvent event;
  final CivilDate today;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final when =
        '${activityDayLabel(istDayOf(e.occurredAt), today)} '
        '${activityTimeLabel(e.occurredAt)}';
    final offline = activityOfflineLabel(e);
    final secondary = AppTextStyles.bodyMdTabular.copyWith(
      color: AppColors.textSecondary,
    );
    final changes = e.changes ?? const <ActivityChange>[];
    final interest = activityInterestDetails(e);
    // A reschedule's due-date change is already in its summary; a rate
    // change's before → after is in its interest lines.
    final showTable =
        changes.isNotEmpty &&
        e.type != ActivityType.installmentRescheduled &&
        !(e.type == ActivityType.interestRateChanged && interest.isNotEmpty);

    return ListView(
      key: ValueKey<String>('activity_detail_${e.id}'),
      padding: AppInsets.pageBody,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            MemberAvatar(name: e.actorName, size: AppSizes.avatarLg),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(e.actorName, style: AppTextStyles.titleMd),
                  Text(
                    '${activityRoleLabel(e.actorRole)} · $when',
                    style: secondary,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: <Widget>[
            activityEventPill(e),
            if (offline != null)
              StatusPill(
                label: offline,
                kind: StatusKind.neutral,
                icon: Icons.cloud_sync_outlined,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Text(activitySummary(e), style: AppTextStyles.bodyLgTabular),
        if (e.amount != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(child: Text('Amount', style: secondary)),
              MoneyText(
                e.amount!,
                key: const ValueKey<String>('activity_detail_amount'),
              ),
              if (e.mode != null) ...<Widget>[
                const SizedBox(width: AppSpacing.sm),
                Text(activityModeLabel(e.mode!), style: secondary),
              ],
            ],
          ),
        ],
        if (interest.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          for (final line in interest)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                key: ValueKey<String>('activity_detail_line_${line.label}'),
                children: <Widget>[
                  Expanded(child: Text(line.label, style: secondary)),
                  if (line.money != null)
                    MoneyText(line.money!)
                  else
                    Text(line.text!, style: AppTextStyles.bodyMdTabular),
                ],
              ),
            ),
        ],
        if (showTable) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          ActivityChangesTable(changes: changes),
        ],
        if (e.reason != null) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          Container(
            key: const ValueKey<String>('activity_detail_reason'),
            padding: AppInsets.cardCompact,
            decoration: const BoxDecoration(
              color: AppColors.primarySubtle,
              borderRadius: AppRadii.mdAll,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Reason',
                  style: AppTextStyles.labelMdStrong.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(e.reason!, style: AppTextStyles.bodyMd),
              ],
            ),
          ),
        ],
        if (e.recordedAt != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            'Synced ${activityDayLabel(istDayOf(e.recordedAt!), today)} '
            '${activityTimeLabel(e.recordedAt!)}',
            style: AppTextStyles.labelMdTabular.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            if (e.contractId != null)
              OutlinedButton.icon(
                key: const ValueKey<String>('activity_open_loan'),
                onPressed: () => unawaited(
                  context.push<void>(AppRoutes.contract(e.contractId!)),
                ),
                icon: const Icon(Icons.receipt_long_outlined),
                label: Text(
                  e.loanNo == null
                      ? 'Open loan'
                      : 'Open ${activityLoanNumber(e.loanNo!)}',
                ),
              ),
            if (e.borrowerId != null)
              OutlinedButton.icon(
                key: const ValueKey<String>('activity_open_borrower'),
                onPressed: () => unawaited(
                  context.push<void>(AppRoutes.borrower(e.borrowerId!)),
                ),
                icon: const Icon(Icons.person_outline),
                label: const Text('Open borrower'),
              ),
          ],
        ),
      ],
    );
  }
}
