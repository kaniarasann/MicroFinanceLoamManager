// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'activity_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(activityRepository)
final activityRepositoryProvider = ActivityRepositoryProvider._();

final class ActivityRepositoryProvider
    extends
        $FunctionalProvider<
          ActivityRepository,
          ActivityRepository,
          ActivityRepository
        >
    with $Provider<ActivityRepository> {
  ActivityRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activityRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activityRepositoryHash();

  @$internal
  @override
  $ProviderElement<ActivityRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ActivityRepository create(Ref ref) {
    return activityRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ActivityRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ActivityRepository>(value),
    );
  }
}

String _$activityRepositoryHash() =>
    r'9722351ab85695ec8d20dc59004ee55301178a2f';

/// The Activity screen's filters. Reset when the screen closes or the
/// active company changes.

@ProviderFor(ActivityFilterController)
final activityFilterControllerProvider = ActivityFilterControllerProvider._();

/// The Activity screen's filters. Reset when the screen closes or the
/// active company changes.
final class ActivityFilterControllerProvider
    extends $NotifierProvider<ActivityFilterController, ActivityFilter> {
  /// The Activity screen's filters. Reset when the screen closes or the
  /// active company changes.
  ActivityFilterControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activityFilterControllerProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activityFilterControllerHash();

  @$internal
  @override
  ActivityFilterController create() => ActivityFilterController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ActivityFilter value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ActivityFilter>(value),
    );
  }
}

String _$activityFilterControllerHash() =>
    r'2ff6a8d54881baad71b9399eea20a8c1f05c9213';

/// The Activity screen's filters. Reset when the screen closes or the
/// active company changes.

abstract class _$ActivityFilterController extends $Notifier<ActivityFilter> {
  ActivityFilter build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<ActivityFilter, ActivityFilter>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ActivityFilter, ActivityFilter>,
              ActivityFilter,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}

/// Per company: the client time of this session's last "mark seen". The
/// stored `lastSeenActivityAt` is a `serverTimestamp()`, which reads back as
/// null until the server acks it; this keeps the badge cleared meanwhile
/// (and offline). See [activityUnreadSince].

@ProviderFor(LocalActivitySeen)
final localActivitySeenProvider = LocalActivitySeenProvider._();

/// Per company: the client time of this session's last "mark seen". The
/// stored `lastSeenActivityAt` is a `serverTimestamp()`, which reads back as
/// null until the server acks it; this keeps the badge cleared meanwhile
/// (and offline). See [activityUnreadSince].
final class LocalActivitySeenProvider
    extends $NotifierProvider<LocalActivitySeen, Map<String, DateTime>> {
  /// Per company: the client time of this session's last "mark seen". The
  /// stored `lastSeenActivityAt` is a `serverTimestamp()`, which reads back as
  /// null until the server acks it; this keeps the badge cleared meanwhile
  /// (and offline). See [activityUnreadSince].
  LocalActivitySeenProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localActivitySeenProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$localActivitySeenHash();

  @$internal
  @override
  LocalActivitySeen create() => LocalActivitySeen();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Map<String, DateTime> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Map<String, DateTime>>(value),
    );
  }
}

String _$localActivitySeenHash() => r'7b2b8ec4cc23e41b024efb0284a96d2c97114a90';

/// Per company: the client time of this session's last "mark seen". The
/// stored `lastSeenActivityAt` is a `serverTimestamp()`, which reads back as
/// null until the server acks it; this keeps the badge cleared meanwhile
/// (and offline). See [activityUnreadSince].

abstract class _$LocalActivitySeen extends $Notifier<Map<String, DateTime>> {
  Map<String, DateTime> build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<Map<String, DateTime>, Map<String, DateTime>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Map<String, DateTime>, Map<String, DateTime>>,
              Map<String, DateTime>,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}

/// The instant the active company's badge counts from (null while the
/// settings load or without a company).

@ProviderFor(activityBadgeSince)
final activityBadgeSinceProvider = ActivityBadgeSinceProvider._();

/// The instant the active company's badge counts from (null while the
/// settings load or without a company).

final class ActivityBadgeSinceProvider
    extends $FunctionalProvider<DateTime?, DateTime?, DateTime?>
    with $Provider<DateTime?> {
  /// The instant the active company's badge counts from (null while the
  /// settings load or without a company).
  ActivityBadgeSinceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activityBadgeSinceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activityBadgeSinceHash();

  @$internal
  @override
  $ProviderElement<DateTime?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  DateTime? create(Ref ref) {
    return activityBadgeSince(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DateTime? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DateTime?>(value),
    );
  }
}

String _$activityBadgeSinceHash() =>
    r'39c4e728f3ace5225f3b921571220d2b919e3dd9';

/// Entries recorded after [activityBadgeSinceProvider]. **Owners only**:
/// for anyone else (or while the role is unknown) no listener is opened.

@ProviderFor(unreadActivityEntries)
final unreadActivityEntriesProvider = UnreadActivityEntriesProvider._();

/// Entries recorded after [activityBadgeSinceProvider]. **Owners only**:
/// for anyone else (or while the role is unknown) no listener is opened.

final class UnreadActivityEntriesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ActivityEvent>>,
          List<ActivityEvent>,
          Stream<List<ActivityEvent>>
        >
    with
        $FutureModifier<List<ActivityEvent>>,
        $StreamProvider<List<ActivityEvent>> {
  /// Entries recorded after [activityBadgeSinceProvider]. **Owners only**:
  /// for anyone else (or while the role is unknown) no listener is opened.
  UnreadActivityEntriesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'unreadActivityEntriesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$unreadActivityEntriesHash();

  @$internal
  @override
  $StreamProviderElement<List<ActivityEvent>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ActivityEvent>> create(Ref ref) {
    return unreadActivityEntries(ref);
  }
}

String _$unreadActivityEntriesHash() =>
    r'25feb73ec63c6f24ca15a343d11627b6d8a90e95';

/// The bell's unread count: other members' entries since the last visit.
/// The UI caps the label at "99+".

@ProviderFor(unreadActivityCount)
final unreadActivityCountProvider = UnreadActivityCountProvider._();

/// The bell's unread count: other members' entries since the last visit.
/// The UI caps the label at "99+".

final class UnreadActivityCountProvider
    extends $FunctionalProvider<int, int, int>
    with $Provider<int> {
  /// The bell's unread count: other members' entries since the last visit.
  /// The UI caps the label at "99+".
  UnreadActivityCountProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'unreadActivityCountProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$unreadActivityCountHash();

  @$internal
  @override
  $ProviderElement<int> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  int create(Ref ref) {
    return unreadActivityCount(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$unreadActivityCountHash() =>
    r'31c65618705ae637a6ebaa2be2a065d866ce6d17';

/// The newest page for the current filters (live). Owners only.

@ProviderFor(activityFirstPage)
final activityFirstPageProvider = ActivityFirstPageProvider._();

/// The newest page for the current filters (live). Owners only.

final class ActivityFirstPageProvider
    extends
        $FunctionalProvider<
          AsyncValue<ActivityPage>,
          ActivityPage,
          Stream<ActivityPage>
        >
    with $FutureModifier<ActivityPage>, $StreamProvider<ActivityPage> {
  /// The newest page for the current filters (live). Owners only.
  ActivityFirstPageProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activityFirstPageProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activityFirstPageHash();

  @$internal
  @override
  $StreamProviderElement<ActivityPage> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<ActivityPage> create(Ref ref) {
    return activityFirstPage(ref);
  }
}

String _$activityFirstPageHash() => r'60964c98640753b1a3fdc6a2e705953508baeee3';

/// "Load older activity": pages after the first page, 30 at a time.
/// Activity docs are immutable and never deleted, so pages only grow; a
/// doc that slides out of the live first page stays in the feed.

@ProviderFor(ActivityOlderPages)
final activityOlderPagesProvider = ActivityOlderPagesProvider._();

/// "Load older activity": pages after the first page, 30 at a time.
/// Activity docs are immutable and never deleted, so pages only grow; a
/// doc that slides out of the live first page stays in the feed.
final class ActivityOlderPagesProvider
    extends $NotifierProvider<ActivityOlderPages, ActivityOlderState> {
  /// "Load older activity": pages after the first page, 30 at a time.
  /// Activity docs are immutable and never deleted, so pages only grow; a
  /// doc that slides out of the live first page stays in the feed.
  ActivityOlderPagesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activityOlderPagesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activityOlderPagesHash();

  @$internal
  @override
  ActivityOlderPages create() => ActivityOlderPages();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ActivityOlderState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ActivityOlderState>(value),
    );
  }
}

String _$activityOlderPagesHash() =>
    r'bb5b386cf97bce5c294698ddf559664e5bc268af';

/// "Load older activity": pages after the first page, 30 at a time.
/// Activity docs are immutable and never deleted, so pages only grow; a
/// doc that slides out of the live first page stays in the feed.

abstract class _$ActivityOlderPages extends $Notifier<ActivityOlderState> {
  ActivityOlderState build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<ActivityOlderState, ActivityOlderState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ActivityOlderState, ActivityOlderState>,
              ActivityOlderState,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}

/// The first page plus older pages, de-duplicated and grouped by IST day.

@ProviderFor(activityFeed)
final activityFeedProvider = ActivityFeedProvider._();

/// The first page plus older pages, de-duplicated and grouped by IST day.

final class ActivityFeedProvider
    extends
        $FunctionalProvider<
          AsyncValue<ActivityFeedView>,
          AsyncValue<ActivityFeedView>,
          AsyncValue<ActivityFeedView>
        >
    with $Provider<AsyncValue<ActivityFeedView>> {
  /// The first page plus older pages, de-duplicated and grouped by IST day.
  ActivityFeedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activityFeedProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activityFeedHash();

  @$internal
  @override
  $ProviderElement<AsyncValue<ActivityFeedView>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<ActivityFeedView> create(Ref ref) {
    return activityFeed(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<ActivityFeedView> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<ActivityFeedView>>(value),
    );
  }
}

String _$activityFeedHash() => r'eb677e03e0425ca48d078752828621ac2d6fe062';

@ProviderFor(activityActions)
final activityActionsProvider = ActivityActionsProvider._();

final class ActivityActionsProvider
    extends
        $FunctionalProvider<ActivityActions, ActivityActions, ActivityActions>
    with $Provider<ActivityActions> {
  ActivityActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activityActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activityActionsHash();

  @$internal
  @override
  $ProviderElement<ActivityActions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ActivityActions create(Ref ref) {
    return activityActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ActivityActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ActivityActions>(value),
    );
  }
}

String _$activityActionsHash() => r'd7b30a0da8c103966aabefd7f0486089ff8ff1c6';
