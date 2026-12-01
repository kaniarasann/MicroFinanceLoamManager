import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/firebase/firebase_providers.dart';
import '../../../core/time/clock_provider.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/activity/activity_feed.dart';
import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart';
import '../../onboarding/application/onboarding_providers.dart';
import '../data/activity_repository.dart';

part 'activity_providers.g.dart';

@Riverpod(keepAlive: true)
ActivityRepository activityRepository(Ref ref) =>
    ActivityRepository(firestore: ref.watch(firestoreProvider));

/// The Activity screen's filters. Reset when the screen closes or the
/// active company changes.
@riverpod
class ActivityFilterController extends _$ActivityFilterController {
  @override
  ActivityFilter build() {
    ref.watch(
      activeCompanyIdProvider.select((AsyncValue<String?> a) => a.value),
    );
    return const ActivityFilter();
  }

  // A setter would read oddly at call sites (`notifier.filter = …`).
  // ignore: use_setters_to_change_properties
  void set(ActivityFilter filter) => state = filter;
}

/// Per company: the client time of this session's last "mark seen". The
/// stored `lastSeenActivityAt` is a `serverTimestamp()`, which reads back as
/// null until the server acks it; this keeps the badge cleared meanwhile
/// (and offline). See [activityUnreadSince].
@Riverpod(keepAlive: true)
class LocalActivitySeen extends _$LocalActivitySeen {
  @override
  Map<String, DateTime> build() {
    ref.watch(currentUidProvider); // reset per user
    return const <String, DateTime>{};
  }

  void mark(String cid, DateTime at) =>
      state = <String, DateTime>{...state, cid: at};
}

/// The instant the active company's badge counts from (null while the
/// settings load or without a company).
@Riverpod(keepAlive: true)
DateTime? activityBadgeSince(Ref ref) {
  final cid = ref.watch(activeCompanyIdProvider).value;
  if (cid == null) return null;
  final settings = ref.watch(userSettingsProvider);
  if (!settings.hasValue && !settings.hasError) return null;
  final server = settings.value?.lastSeenActivityAt[cid];
  final local = ref.watch(
    localActivitySeenProvider.select((Map<String, DateTime> m) => m[cid]),
  );
  return activityUnreadSince(
    server: server,
    local: local,
    now: istInstantFromWall(ref.read(clockProvider).nowIst()),
  );
}

/// Entries recorded after [activityBadgeSinceProvider]. **Owners only**:
/// for anyone else (or while the role is unknown) no listener is opened.
@Riverpod(keepAlive: true)
Stream<List<ActivityEvent>> unreadActivityEntries(Ref ref) {
  const none = <ActivityEvent>[];
  if (ref.watch(currentRoleProvider) != Role.owner) {
    return Stream<List<ActivityEvent>>.value(none);
  }
  final since = ref.watch(activityBadgeSinceProvider);
  if (since == null) return Stream<List<ActivityEvent>>.value(none);
  final repo = ref.watch(activityRepositoryProvider);
  return watchCompanyScoped<List<ActivityEvent>>(
    ref,
    label: 'activity badge',
    none: none,
    attach: (String cid) => repo.watchRecordedSince(cid, since),
  );
}

/// The bell's unread count: other members' entries since the last visit.
/// The UI caps the label at "99+".
@Riverpod(keepAlive: true)
int unreadActivityCount(Ref ref) {
  final uid = ref.watch(currentUidProvider);
  final since = ref.watch(activityBadgeSinceProvider);
  final entries = ref.watch(unreadActivityEntriesProvider).value;
  if (uid == null || since == null || entries == null) return 0;
  return countUnreadActivity(entries, uid: uid, since: since);
}

const ActivityPage _emptyPage = ActivityPage(
  events: <ActivityEvent>[],
  cursor: null,
  hasMore: false,
);

/// The newest page for the current filters (live). Owners only.
@riverpod
Stream<ActivityPage> activityFirstPage(Ref ref) {
  if (ref.watch(currentRoleProvider) != Role.owner) {
    return Stream<ActivityPage>.value(_emptyPage);
  }
  final filter = ref.watch(activityFilterControllerProvider);
  final window = filter.window(ref.watch(todayProvider));
  final repo = ref.watch(activityRepositoryProvider);
  return watchCompanyScoped<ActivityPage>(
    ref,
    label: 'activity feed',
    none: _emptyPage,
    attach: (String cid) => repo.watchFirstPage(
      cid,
      category: filter.category,
      actorUid: filter.actorUid,
      window: window,
    ),
  );
}

/// Pages loaded with "Load older activity".
final class ActivityOlderState {
  const ActivityOlderState({
    this.events = const <ActivityEvent>[],
    this.cursor,
    this.hasMore = true,
    this.loading = false,
    this.error,
  });

  final List<ActivityEvent> events;

  /// The oldest doc loaded so far by "Load older" (null before the first).
  final DocumentSnapshot<Map<String, dynamic>>? cursor;

  /// Meaningful once [cursor] is set; before that the first page decides.
  final bool hasMore;
  final bool loading;

  /// A user-facing message for the last failed load.
  final String? error;
}

/// "Load older activity": pages after the first page, 30 at a time.
/// Activity docs are immutable and never deleted, so pages only grow; a
/// doc that slides out of the live first page stays in the feed.
@riverpod
class ActivityOlderPages extends _$ActivityOlderPages {
  int _generation = 0;

  @override
  ActivityOlderState build() {
    ref
      ..watch(activityFilterControllerProvider)
      ..watch(
        activeCompanyIdProvider.select((AsyncValue<String?> a) => a.value),
      );
    _generation++;
    return const ActivityOlderState();
  }

  Future<void> loadMore() async {
    if (state.loading) return;
    final first = ref.read(activityFirstPageProvider).value;
    final cursor = state.cursor ?? first?.cursor;
    final hasMore = state.cursor == null
        ? (first?.hasMore ?? false)
        : state.hasMore;
    final cid = ref.read(activeCompanyIdProvider).value;
    if (cursor == null || !hasMore || cid == null) return;
    final filter = ref.read(activityFilterControllerProvider);
    final window = filter.window(ref.read(todayProvider));
    final generation = _generation;
    final before = state;
    state = ActivityOlderState(
      events: before.events,
      cursor: before.cursor,
      hasMore: before.hasMore,
      loading: true,
    );
    try {
      final page = await ref
          .read(activityRepositoryProvider)
          .fetchPageAfter(
            cid,
            cursor,
            category: filter.category,
            actorUid: filter.actorUid,
            window: window,
          );
      if (!ref.mounted || generation != _generation) return;
      state = ActivityOlderState(
        events: <ActivityEvent>[...before.events, ...page.events],
        cursor: page.cursor ?? cursor,
        hasMore: page.hasMore,
      );
    } on AppFailure catch (f) {
      if (!ref.mounted || generation != _generation) return;
      state = ActivityOlderState(
        events: before.events,
        cursor: before.cursor,
        hasMore: before.hasMore,
        error: f.userMessage,
      );
    }
  }
}

/// What the Activity screen renders.
final class ActivityFeedView {
  const ActivityFeedView({
    required this.days,
    required this.count,
    required this.hasMore,
    required this.loadingMore,
    this.loadError,
  });

  final List<ActivityDay> days;
  final int count;
  final bool hasMore;
  final bool loadingMore;
  final String? loadError;

  /// The IST day of the oldest loaded entry (end-of-feed note).
  ActivityDay? get oldestDay => days.isEmpty ? null : days.last;
}

/// The first page plus older pages, de-duplicated and grouped by IST day.
@riverpod
AsyncValue<ActivityFeedView> activityFeed(Ref ref) {
  final first = ref.watch(activityFirstPageProvider);
  final older = ref.watch(activityOlderPagesProvider);
  return first.whenData((ActivityPage page) {
    final days = groupActivityByDay(<ActivityEvent>[
      ...page.events,
      ...older.events,
    ]);
    return ActivityFeedView(
      days: days,
      count: days.fold<int>(0, (int n, ActivityDay d) => n + d.events.length),
      hasMore: older.cursor == null ? page.hasMore : older.hasMore,
      loadingMore: older.loading,
      loadError: older.error,
    );
  });
}

@Riverpod(keepAlive: true)
ActivityActions activityActions(Ref ref) => ActivityActions(ref);

/// Activity use-cases.
class ActivityActions {
  ActivityActions(this._ref);

  final Ref _ref;

  /// Marks the active company's feed as seen now: clears the badge on this
  /// device at once and stores `lastSeenActivityAt[cid]` (server time;
  /// queued offline). Other devices clear after they sync.
  Future<void> markSeen() async {
    final uid = _ref.read(currentUidProvider);
    final cid = _ref.read(activeCompanyIdProvider).value;
    if (uid == null || cid == null) return;
    _ref
        .read(localActivitySeenProvider.notifier)
        .mark(cid, istInstantFromWall(_ref.read(clockProvider).nowIst()));
    try {
      await _ref
          .read(userSettingsRepositoryProvider)
          .markActivitySeen(uid, cid);
    } on Object catch (e) {
      developer.log('markActivitySeen failed', name: 'activity', error: e);
    }
  }
}
