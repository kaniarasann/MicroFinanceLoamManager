// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'resume_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The screen to return to after an auto-lock (see [ResumePoint]). Saved by
/// the router when the session goes unlocked → locked, cleared on sign-out
/// and consumed by the root widget once the unlock lands.

@ProviderFor(ResumePointStore)
final resumePointStoreProvider = ResumePointStoreProvider._();

/// The screen to return to after an auto-lock (see [ResumePoint]). Saved by
/// the router when the session goes unlocked → locked, cleared on sign-out
/// and consumed by the root widget once the unlock lands.
final class ResumePointStoreProvider
    extends $NotifierProvider<ResumePointStore, ResumePoint?> {
  /// The screen to return to after an auto-lock (see [ResumePoint]). Saved by
  /// the router when the session goes unlocked → locked, cleared on sign-out
  /// and consumed by the root widget once the unlock lands.
  ResumePointStoreProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'resumePointStoreProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$resumePointStoreHash();

  @$internal
  @override
  ResumePointStore create() => ResumePointStore();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ResumePoint? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ResumePoint?>(value),
    );
  }
}

String _$resumePointStoreHash() => r'da72a46e5c76eff74914e1aa9b370fb84d3a46e2';

/// The screen to return to after an auto-lock (see [ResumePoint]). Saved by
/// the router when the session goes unlocked → locked, cleared on sign-out
/// and consumed by the root widget once the unlock lands.

abstract class _$ResumePointStore extends $Notifier<ResumePoint?> {
  ResumePoint? build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<ResumePoint?, ResumePoint?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<ResumePoint?, ResumePoint?>,
              ResumePoint?,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}

@ProviderFor(shellTabTracker)
final shellTabTrackerProvider = ShellTabTrackerProvider._();

final class ShellTabTrackerProvider
    extends
        $FunctionalProvider<ShellTabTracker, ShellTabTracker, ShellTabTracker>
    with $Provider<ShellTabTracker> {
  ShellTabTrackerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'shellTabTrackerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$shellTabTrackerHash();

  @$internal
  @override
  $ProviderElement<ShellTabTracker> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ShellTabTracker create(Ref ref) {
    return shellTabTracker(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ShellTabTracker value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ShellTabTracker>(value),
    );
  }
}

String _$shellTabTrackerHash() => r'9b7ff438c7ba2b232f118a3276815d30bed1730a';

/// The saved point once it may be restored: unlocked, a company ready and
/// no auto-lock decision in flight (as for notification deep links). Null
/// otherwise.

@ProviderFor(readyResumePoint)
final readyResumePointProvider = ReadyResumePointProvider._();

/// The saved point once it may be restored: unlocked, a company ready and
/// no auto-lock decision in flight (as for notification deep links). Null
/// otherwise.

final class ReadyResumePointProvider
    extends $FunctionalProvider<ResumePoint?, ResumePoint?, ResumePoint?>
    with $Provider<ResumePoint?> {
  /// The saved point once it may be restored: unlocked, a company ready and
  /// no auto-lock decision in flight (as for notification deep links). Null
  /// otherwise.
  ReadyResumePointProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'readyResumePointProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$readyResumePointHash();

  @$internal
  @override
  $ProviderElement<ResumePoint?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ResumePoint? create(Ref ref) {
    return readyResumePoint(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ResumePoint? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ResumePoint?>(value),
    );
  }
}

String _$readyResumePointHash() => r'dad105ad8fe513a31f29f604ad1e9694285c7f84';
