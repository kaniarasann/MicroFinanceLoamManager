import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/clock_provider.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/list_detail_layout.dart';
import '../../../../domain/activity/activity_feed.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../../company/application/members_providers.dart';
import '../../application/activity_providers.dart';
import '../widgets/activity_day_header.dart';
import '../widgets/activity_detail_pane.dart';
import '../widgets/activity_filter_bar.dart';
import '../widgets/activity_tile.dart';

/// `/activity` (owners only): what everyone in the company did, newest
/// first, grouped by IST day, with category / date / person filters and
/// "Load older activity" (30 per page). Opening it marks the feed seen.
///
/// Phones: a list; a tap opens the entry's detail page. Expanded windows:
/// a 40/60 list-detail split (Stitch `1e7b948e73c748919dd1e7c751c8eb00`).
class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  String? _selectedId;

  /// The badge's "since" when the screen opened: entries after it show the
  /// unread dot for this visit, although opening already marked them seen.
  DateTime? _unreadSince;

  @override
  void initState() {
    super.initState();
    _unreadSince = ref.read(activityBadgeSinceProvider);
    // After the first frame: marking seen changes providers.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ref.read(currentRoleProvider) == Role.owner) {
        unawaited(ref.read(activityActionsProvider).markSeen());
      }
    });
  }

  void _markAllRead() {
    setState(
      () => _unreadSince = istInstantFromWall(ref.read(clockProvider).nowIst()),
    );
    unawaited(ref.read(activityActionsProvider).markSeen());
  }

  bool _isUnread(ActivityEvent e, String? uid) {
    final since = _unreadSince;
    if (since == null || uid == null) return false;
    return isActivityUnread(e, uid: uid, since: since);
  }

  void _open(ActivityEvent e, {required bool split}) {
    if (split) {
      setState(() => _selectedId = e.id);
      return;
    }
    final today = ref.read(todayProvider);
    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          // A pushed page sits outside AdaptiveScaffold, so it applies the
          // breakpoint margin (and the side cutout insets) itself; the pane
          // carries no horizontal padding of its own (the split pane's
          // margin comes from this screen's body).
          builder: (BuildContext context) => Scaffold(
            appBar: AppBar(title: const Text('Activity')),
            body: SafeArea(
              top: false,
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: WindowSize.maxContentWidth,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: WindowSize.of(context).margin,
                    ),
                    child: ActivityDetailPane(event: e, today: today),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(currentRoleProvider);
    final size = WindowSize.of(context);
    final split = size.isExpanded;
    final uid = ref.watch(currentUidProvider);

    if (role != Role.owner) {
      return Scaffold(
        appBar: AppBar(title: const Text('Recent activity')),
        body: role == null
            ? const Center(child: CircularProgressIndicator())
            : const EmptyState(
                key: ValueKey<String>('activity_owner_only'),
                icon: Icons.lock_outline,
                title: 'Only owners can see activity',
              ),
      );
    }

    final feed = ref.watch(activityFeedProvider);
    final view = feed.value;
    final unread = view == null
        ? 0
        : view.days
              .expand((ActivityDay d) => d.events)
              .where((ActivityEvent e) => _isUnread(e, uid))
              .length;

    ActivityEvent? selected;
    if (split && view != null && _selectedId != null) {
      for (final d in view.days) {
        for (final e in d.events) {
          if (e.id == _selectedId) selected = e;
        }
      }
    }

    final today = ref.watch(todayProvider);
    final body = ListDetailLayout(
      list: _list(feed, today, uid, split),
      detail: selected == null
          ? null
          : ActivityDetailPane(event: selected, today: today),
      emptyDetail: const EmptyState(
        key: ValueKey<String>('activity_detail_empty'),
        icon: Icons.touch_app_outlined,
        title: 'Select an entry',
        message: 'Who did it, when, and what changed appear here.',
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text('Recent activity'),
            if (unread > 0)
              Text(
                '$unread unread',
                key: const ValueKey<String>('activity_unread_count'),
                style: AppTextStyles.labelMdTabular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
        actions: <Widget>[
          TextButton.icon(
            key: const ValueKey<String>('activity_mark_read'),
            onPressed: _markAllRead,
            icon: const Icon(Icons.done_all),
            label: const Text('Mark all read'),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: WindowSize.maxContentWidth,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: size.margin),
            child: body,
          ),
        ),
      ),
    );
  }

  Widget _list(
    AsyncValue<ActivityFeedView> feed,
    CivilDate today,
    String? uid,
    bool split,
  ) {
    final filter = ref.watch(activityFilterControllerProvider);
    final members = ref.watch(companyMembersProvider).value ?? const <Member>[];
    final view = feed.value;

    final children = <Widget>[
      ActivityFilterBar(
        filter: filter,
        members: members,
        today: today,
        onChanged: (ActivityFilter f) {
          setState(() => _selectedId = null);
          ref.read(activityFilterControllerProvider.notifier).set(f);
        },
      ),
    ];

    if (view == null) {
      children.add(
        feed.hasError
            ? const EmptyState(
                key: ValueKey<String>('activity_error'),
                icon: Icons.cloud_off_outlined,
                title: "Couldn't load activity",
              )
            : const Padding(
                padding: EdgeInsets.all(AppSpacing.xl),
                child: Center(child: CircularProgressIndicator()),
              ),
      );
    } else if (view.days.isEmpty) {
      children.add(
        EmptyState(
          key: const ValueKey<String>('activity_empty'),
          icon: Icons.history,
          title: filter.isDefault
              ? 'No activity yet'
              : 'No activity matches these filters',
          message: filter.isDefault
              ? "Loans, payments and team changes appear here as they're "
                    'recorded.'
              : null,
        ),
      );
    } else {
      for (final d in view.days) {
        children
          ..add(
            ActivityDayHeader(
              key: ValueKey<String>('activity_day_${d.day}'),
              label: activityDayLabel(d.day, today),
              count: d.events.length,
            ),
          )
          ..add(
            Container(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadii.lgAll,
              ),
              foregroundDecoration: AppDecorations.cardOutline,
              child: ClipRRect(
                borderRadius: AppRadii.lgAll,
                child: Column(
                  children: <Widget>[
                    for (var i = 0; i < d.events.length; i++) ...<Widget>[
                      if (i > 0) const Divider(height: AppSizes.borderWidth),
                      ActivityTile(
                        event: d.events[i],
                        unread: _isUnread(d.events[i], uid),
                        selected: split && d.events[i].id == _selectedId,
                        onTap: () => _open(d.events[i], split: split),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
      }
      children.add(const SizedBox(height: AppSpacing.md));
      if (view.loadError != null) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(
              view.loadError!,
              key: const ValueKey<String>('activity_load_error'),
              style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
            ),
          ),
        );
      }
      if (view.hasMore) {
        children.add(
          OutlinedButton(
            key: const ValueKey<String>('activity_load_older'),
            onPressed: view.loadingMore
                ? null
                : () => unawaited(
                    ref.read(activityOlderPagesProvider.notifier).loadMore(),
                  ),
            child: view.loadingMore
                ? const SizedBox.square(
                    dimension: AppSizes.iconSm,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Load older activity'),
          ),
        );
      } else if (filter.isDefault) {
        children.add(
          Text(
            activityFeedEndNote(view.oldestDay!.day),
            key: const ValueKey<String>('activity_end_note'),
            style: AppTextStyles.bodySmTabular.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        );
      } else {
        children.add(
          Text(
            'No older activity matches these filters.',
            key: const ValueKey<String>('activity_end_filtered'),
            style: AppTextStyles.bodySm.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        );
      }
    }

    return ListView(
      key: const ValueKey<String>('activity_list'),
      padding: AppInsets.pageBody,
      children: children,
    );
  }
}
