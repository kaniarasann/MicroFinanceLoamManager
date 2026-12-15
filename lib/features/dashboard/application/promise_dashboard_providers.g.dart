// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'promise_dashboard_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The dashboard Promises card figures (G-4) for the active company, from
/// the cached snapshots the dashboard already listens to (no extra
/// query): the active projections and their promise overlays, the closed /
/// rolled-over loans, the dashboard transactions and the company promises.
///
/// Null (the card is not shown) until the active projections and the
/// promises listener have a value, and while that listener is in error
/// (e.g. denied before the rules are deployed). It never blocks or fails
/// the dashboard, like [activePromiseViewsProvider].

@ProviderFor(promiseDashboardStats)
final promiseDashboardStatsProvider = PromiseDashboardStatsProvider._();

/// The dashboard Promises card figures (G-4) for the active company, from
/// the cached snapshots the dashboard already listens to (no extra
/// query): the active projections and their promise overlays, the closed /
/// rolled-over loans, the dashboard transactions and the company promises.
///
/// Null (the card is not shown) until the active projections and the
/// promises listener have a value, and while that listener is in error
/// (e.g. denied before the rules are deployed). It never blocks or fails
/// the dashboard, like [activePromiseViewsProvider].

final class PromiseDashboardStatsProvider
    extends
        $FunctionalProvider<
          PromiseDashboardStats?,
          PromiseDashboardStats?,
          PromiseDashboardStats?
        >
    with $Provider<PromiseDashboardStats?> {
  /// The dashboard Promises card figures (G-4) for the active company, from
  /// the cached snapshots the dashboard already listens to (no extra
  /// query): the active projections and their promise overlays, the closed /
  /// rolled-over loans, the dashboard transactions and the company promises.
  ///
  /// Null (the card is not shown) until the active projections and the
  /// promises listener have a value, and while that listener is in error
  /// (e.g. denied before the rules are deployed). It never blocks or fails
  /// the dashboard, like [activePromiseViewsProvider].
  PromiseDashboardStatsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'promiseDashboardStatsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$promiseDashboardStatsHash();

  @$internal
  @override
  $ProviderElement<PromiseDashboardStats?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PromiseDashboardStats? create(Ref ref) {
    return promiseDashboardStats(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PromiseDashboardStats? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PromiseDashboardStats?>(value),
    );
  }
}

String _$promiseDashboardStatsHash() =>
    r'4eeca08bfc8b5f57c1309730ea73e3bf6b82d16c';
