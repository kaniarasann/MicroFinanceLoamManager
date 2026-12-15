// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'promise_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(promiseRepository)
final promiseRepositoryProvider = PromiseRepositoryProvider._();

final class PromiseRepositoryProvider
    extends
        $FunctionalProvider<
          PromiseRepository,
          PromiseRepository,
          PromiseRepository
        >
    with $Provider<PromiseRepository> {
  PromiseRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'promiseRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$promiseRepositoryHash();

  @$internal
  @override
  $ProviderElement<PromiseRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PromiseRepository create(Ref ref) {
    return promiseRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PromiseRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PromiseRepository>(value),
    );
  }
}

String _$promiseRepositoryHash() => r'31a4179c071463327b7f186a4bf5f986ae9d1882';

/// The active company's promise and withdrawal docs of the last
/// [PromiseRepository.listenDays] days (live; see [watchCompanyScoped]).
/// The window start is read once per attach, so the listener is not
/// re-attached at midnight (the margin covers the drift).

@ProviderFor(companyPromises)
final companyPromisesProvider = CompanyPromisesProvider._();

/// The active company's promise and withdrawal docs of the last
/// [PromiseRepository.listenDays] days (live; see [watchCompanyScoped]).
/// The window start is read once per attach, so the listener is not
/// re-attached at midnight (the margin covers the drift).

final class CompanyPromisesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Promise>>,
          List<Promise>,
          Stream<List<Promise>>
        >
    with $FutureModifier<List<Promise>>, $StreamProvider<List<Promise>> {
  /// The active company's promise and withdrawal docs of the last
  /// [PromiseRepository.listenDays] days (live; see [watchCompanyScoped]).
  /// The window start is read once per attach, so the listener is not
  /// re-attached at midnight (the margin covers the drift).
  CompanyPromisesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'companyPromisesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$companyPromisesHash();

  @$internal
  @override
  $StreamProviderElement<List<Promise>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<Promise>> create(Ref ref) {
    return companyPromises(ref);
  }
}

String _$companyPromisesHash() => r'241f47706a61acda47bdcdcb4b4609e94684585a';

/// One memo per active company.

@ProviderFor(promiseViewMemo)
final promiseViewMemoProvider = PromiseViewMemoProvider._();

/// One memo per active company.

final class PromiseViewMemoProvider
    extends
        $FunctionalProvider<PromiseViewMemo, PromiseViewMemo, PromiseViewMemo>
    with $Provider<PromiseViewMemo> {
  /// One memo per active company.
  PromiseViewMemoProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'promiseViewMemoProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$promiseViewMemoHash();

  @$internal
  @override
  $ProviderElement<PromiseViewMemo> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PromiseViewMemo create(Ref ref) {
    return promiseViewMemo(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PromiseViewMemo value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PromiseViewMemo>(value),
    );
  }
}

String _$promiseViewMemoHash() => r'd9b321d795257582a9566f459cfda6843dd167da';

/// The promise overlay of every active contract, keyed by contract id
/// (Section 2, Architecture Decision 1): every overdue consumer reads
/// [PromiseView.effectiveOverdue] from here.
///
/// It follows the projections only: loading / error while they are, data
/// once they have a value. The promises listener can never block or fail
/// it. While that listener is loading with no value yet, or in error
/// (e.g. denied before the rules are deployed; logged), the views are
/// computed with NO promises, so `effectiveOverdue == overdueAmount` and
/// every figure is the pre-promise one. When the listener delivers (or
/// recovers), the real views follow.

@ProviderFor(activePromiseViews)
final activePromiseViewsProvider = ActivePromiseViewsProvider._();

/// The promise overlay of every active contract, keyed by contract id
/// (Section 2, Architecture Decision 1): every overdue consumer reads
/// [PromiseView.effectiveOverdue] from here.
///
/// It follows the projections only: loading / error while they are, data
/// once they have a value. The promises listener can never block or fail
/// it. While that listener is loading with no value yet, or in error
/// (e.g. denied before the rules are deployed; logged), the views are
/// computed with NO promises, so `effectiveOverdue == overdueAmount` and
/// every figure is the pre-promise one. When the listener delivers (or
/// recovers), the real views follow.

final class ActivePromiseViewsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, PromiseView>>,
          AsyncValue<Map<String, PromiseView>>,
          AsyncValue<Map<String, PromiseView>>
        >
    with $Provider<AsyncValue<Map<String, PromiseView>>> {
  /// The promise overlay of every active contract, keyed by contract id
  /// (Section 2, Architecture Decision 1): every overdue consumer reads
  /// [PromiseView.effectiveOverdue] from here.
  ///
  /// It follows the projections only: loading / error while they are, data
  /// once they have a value. The promises listener can never block or fail
  /// it. While that listener is loading with no value yet, or in error
  /// (e.g. denied before the rules are deployed; logged), the views are
  /// computed with NO promises, so `effectiveOverdue == overdueAmount` and
  /// every figure is the pre-promise one. When the listener delivers (or
  /// recovers), the real views follow.
  ActivePromiseViewsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activePromiseViewsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activePromiseViewsHash();

  @$internal
  @override
  $ProviderElement<AsyncValue<Map<String, PromiseView>>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<Map<String, PromiseView>> create(Ref ref) {
    return activePromiseViews(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<Map<String, PromiseView>> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride:
          $SyncValueProvider<AsyncValue<Map<String, PromiseView>>>(value),
    );
  }
}

String _$activePromiseViewsHash() =>
    r'0bdc635ce3af5e568c27656361f044e5eb7d269e';

/// The promise overlay of one loan (any status) for its detail screen,
/// from the loan's own projection and transactions ([contractViewProvider])
/// and the company promises listener. Null until the loan has loaded. While
/// the promises listener is loading or in error the view has no promises,
/// so the figures are the projection's (as [activePromiseViewsProvider]).

@ProviderFor(contractPromiseView)
final contractPromiseViewProvider = ContractPromiseViewFamily._();

/// The promise overlay of one loan (any status) for its detail screen,
/// from the loan's own projection and transactions ([contractViewProvider])
/// and the company promises listener. Null until the loan has loaded. While
/// the promises listener is loading or in error the view has no promises,
/// so the figures are the projection's (as [activePromiseViewsProvider]).

final class ContractPromiseViewProvider
    extends $FunctionalProvider<PromiseView?, PromiseView?, PromiseView?>
    with $Provider<PromiseView?> {
  /// The promise overlay of one loan (any status) for its detail screen,
  /// from the loan's own projection and transactions ([contractViewProvider])
  /// and the company promises listener. Null until the loan has loaded. While
  /// the promises listener is loading or in error the view has no promises,
  /// so the figures are the projection's (as [activePromiseViewsProvider]).
  ContractPromiseViewProvider._({
    required ContractPromiseViewFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'contractPromiseViewProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$contractPromiseViewHash();

  @override
  String toString() {
    return r'contractPromiseViewProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<PromiseView?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PromiseView? create(Ref ref) {
    final argument = this.argument as String;
    return contractPromiseView(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PromiseView? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PromiseView?>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ContractPromiseViewProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$contractPromiseViewHash() =>
    r'7e70d56b16103769dc27066431d49f156de75d18';

/// The promise overlay of one loan (any status) for its detail screen,
/// from the loan's own projection and transactions ([contractViewProvider])
/// and the company promises listener. Null until the loan has loaded. While
/// the promises listener is loading or in error the view has no promises,
/// so the figures are the projection's (as [activePromiseViewsProvider]).

final class ContractPromiseViewFamily extends $Family
    with $FunctionalFamilyOverride<PromiseView?, String> {
  ContractPromiseViewFamily._()
    : super(
        retry: null,
        name: r'contractPromiseViewProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The promise overlay of one loan (any status) for its detail screen,
  /// from the loan's own projection and transactions ([contractViewProvider])
  /// and the company promises listener. Null until the loan has loaded. While
  /// the promises listener is loading or in error the view has no promises,
  /// so the figures are the projection's (as [activePromiseViewsProvider]).

  ContractPromiseViewProvider call(String contractId) =>
      ContractPromiseViewProvider._(argument: contractId, from: this);

  @override
  String toString() => r'contractPromiseViewProvider';
}

/// Promise use-cases for the UI (any member records; the owner or the
/// recorder withdraws). The actor and company come from the session, the
/// guards from [PromiseRepository].

@ProviderFor(promiseActions)
final promiseActionsProvider = PromiseActionsProvider._();

/// Promise use-cases for the UI (any member records; the owner or the
/// recorder withdraws). The actor and company come from the session, the
/// guards from [PromiseRepository].

final class PromiseActionsProvider
    extends $FunctionalProvider<PromiseActions, PromiseActions, PromiseActions>
    with $Provider<PromiseActions> {
  /// Promise use-cases for the UI (any member records; the owner or the
  /// recorder withdraws). The actor and company come from the session, the
  /// guards from [PromiseRepository].
  PromiseActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'promiseActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$promiseActionsHash();

  @$internal
  @override
  $ProviderElement<PromiseActions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PromiseActions create(Ref ref) {
    return promiseActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PromiseActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PromiseActions>(value),
    );
  }
}

String _$promiseActionsHash() => r'd1a3a75c0cd4239dd088711ed4b96e491d349bd8';
