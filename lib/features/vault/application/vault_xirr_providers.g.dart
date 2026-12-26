// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_xirr_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(vaultLedgerRepository)
final vaultLedgerRepositoryProvider = VaultLedgerRepositoryProvider._();

final class VaultLedgerRepositoryProvider
    extends
        $FunctionalProvider<
          VaultLedgerRepository,
          VaultLedgerRepository,
          VaultLedgerRepository
        >
    with $Provider<VaultLedgerRepository> {
  VaultLedgerRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultLedgerRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultLedgerRepositoryHash();

  @$internal
  @override
  $ProviderElement<VaultLedgerRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  VaultLedgerRepository create(Ref ref) {
    return vaultLedgerRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VaultLedgerRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VaultLedgerRepository>(value),
    );
  }
}

String _$vaultLedgerRepositoryHash() =>
    r'880828a7858863cfcb2ddd909305592e4033bc03';

/// How long the XIRR waits after a Vault change (a loan payment, an entry,
/// a lender edit) before it re-loads and re-solves. Tests use zero (one
/// microtask).

@ProviderFor(vaultXirrDebounce)
final vaultXirrDebounceProvider = VaultXirrDebounceProvider._();

/// How long the XIRR waits after a Vault change (a loan payment, an entry,
/// a lender edit) before it re-loads and re-solves. Tests use zero (one
/// microtask).

final class VaultXirrDebounceProvider
    extends $FunctionalProvider<Duration, Duration, Duration>
    with $Provider<Duration> {
  /// How long the XIRR waits after a Vault change (a loan payment, an entry,
  /// a lender edit) before it re-loads and re-solves. Tests use zero (one
  /// microtask).
  VaultXirrDebounceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultXirrDebounceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultXirrDebounceHash();

  @$internal
  @override
  $ProviderElement<Duration> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Duration create(Ref ref) {
    return vaultXirrDebounce(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Duration value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Duration>(value),
    );
  }
}

String _$vaultXirrDebounceHash() => r'7a07a67724add16dd2d6fbe8098f39cd1c5abe35';

@ProviderFor(vaultXirrRunner)
final vaultXirrRunnerProvider = VaultXirrRunnerProvider._();

final class VaultXirrRunnerProvider
    extends
        $FunctionalProvider<VaultXirrRunner, VaultXirrRunner, VaultXirrRunner>
    with $Provider<VaultXirrRunner> {
  VaultXirrRunnerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultXirrRunnerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultXirrRunnerHash();

  @$internal
  @override
  $ProviderElement<VaultXirrRunner> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  VaultXirrRunner create(Ref ref) {
    return vaultXirrRunner(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VaultXirrRunner value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VaultXirrRunner>(value),
    );
  }
}

String _$vaultXirrRunnerHash() => r'c5cfbb9dc54137cd6f10972c2458e706d403fb22';

/// `vaultXirrProvider(fy)`: [fy]'s lending and net-of-funding XIRR.
///
/// - Null for anyone but an owner, and before set-up (nothing attached).
/// - Loading until the Vault flows, entries and lenders have delivered,
///   then the FY load and the solve (in `compute`).
/// - A Vault change afterwards (loan money, an entry or reversal, a lender
///   edit, an account / default bank change) re-loads and re-solves after
///   [vaultXirrDebounce]; the previous figures stay on screen meanwhile.
/// - So does a promise or contract event recorded afterwards (a promise
///   can shield a 90+ day loan; a rate change, waiver, capitalisation or
///   deferral re-prices an interest loan). Those two company listeners are
///   attached only after the owner gate, and their first delivery does not
///   re-solve (the FY load already holds the server's docs).
/// - A company, role, start date or day change rebuilds it from scratch.

@ProviderFor(VaultXirrNotifier)
final vaultXirrProvider = VaultXirrNotifierFamily._();

/// `vaultXirrProvider(fy)`: [fy]'s lending and net-of-funding XIRR.
///
/// - Null for anyone but an owner, and before set-up (nothing attached).
/// - Loading until the Vault flows, entries and lenders have delivered,
///   then the FY load and the solve (in `compute`).
/// - A Vault change afterwards (loan money, an entry or reversal, a lender
///   edit, an account / default bank change) re-loads and re-solves after
///   [vaultXirrDebounce]; the previous figures stay on screen meanwhile.
/// - So does a promise or contract event recorded afterwards (a promise
///   can shield a 90+ day loan; a rate change, waiver, capitalisation or
///   deferral re-prices an interest loan). Those two company listeners are
///   attached only after the owner gate, and their first delivery does not
///   re-solve (the FY load already holds the server's docs).
/// - A company, role, start date or day change rebuilds it from scratch.
final class VaultXirrNotifierProvider
    extends $AsyncNotifierProvider<VaultXirrNotifier, VaultXirrFigures?> {
  /// `vaultXirrProvider(fy)`: [fy]'s lending and net-of-funding XIRR.
  ///
  /// - Null for anyone but an owner, and before set-up (nothing attached).
  /// - Loading until the Vault flows, entries and lenders have delivered,
  ///   then the FY load and the solve (in `compute`).
  /// - A Vault change afterwards (loan money, an entry or reversal, a lender
  ///   edit, an account / default bank change) re-loads and re-solves after
  ///   [vaultXirrDebounce]; the previous figures stay on screen meanwhile.
  /// - So does a promise or contract event recorded afterwards (a promise
  ///   can shield a 90+ day loan; a rate change, waiver, capitalisation or
  ///   deferral re-prices an interest loan). Those two company listeners are
  ///   attached only after the owner gate, and their first delivery does not
  ///   re-solve (the FY load already holds the server's docs).
  /// - A company, role, start date or day change rebuilds it from scratch.
  VaultXirrNotifierProvider._({
    required VaultXirrNotifierFamily super.from,
    required FinancialYear super.argument,
  }) : super(
         retry: null,
         name: r'vaultXirrProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$vaultXirrNotifierHash();

  @override
  String toString() {
    return r'vaultXirrProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  VaultXirrNotifier create() => VaultXirrNotifier();

  @override
  bool operator ==(Object other) {
    return other is VaultXirrNotifierProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$vaultXirrNotifierHash() => r'f315e35a8a1ebbf7ed8a7cfccfc7eeafcdf332f2';

/// `vaultXirrProvider(fy)`: [fy]'s lending and net-of-funding XIRR.
///
/// - Null for anyone but an owner, and before set-up (nothing attached).
/// - Loading until the Vault flows, entries and lenders have delivered,
///   then the FY load and the solve (in `compute`).
/// - A Vault change afterwards (loan money, an entry or reversal, a lender
///   edit, an account / default bank change) re-loads and re-solves after
///   [vaultXirrDebounce]; the previous figures stay on screen meanwhile.
/// - So does a promise or contract event recorded afterwards (a promise
///   can shield a 90+ day loan; a rate change, waiver, capitalisation or
///   deferral re-prices an interest loan). Those two company listeners are
///   attached only after the owner gate, and their first delivery does not
///   re-solve (the FY load already holds the server's docs).
/// - A company, role, start date or day change rebuilds it from scratch.

final class VaultXirrNotifierFamily extends $Family
    with
        $ClassFamilyOverride<
          VaultXirrNotifier,
          AsyncValue<VaultXirrFigures?>,
          VaultXirrFigures?,
          FutureOr<VaultXirrFigures?>,
          FinancialYear
        > {
  VaultXirrNotifierFamily._()
    : super(
        retry: null,
        name: r'vaultXirrProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// `vaultXirrProvider(fy)`: [fy]'s lending and net-of-funding XIRR.
  ///
  /// - Null for anyone but an owner, and before set-up (nothing attached).
  /// - Loading until the Vault flows, entries and lenders have delivered,
  ///   then the FY load and the solve (in `compute`).
  /// - A Vault change afterwards (loan money, an entry or reversal, a lender
  ///   edit, an account / default bank change) re-loads and re-solves after
  ///   [vaultXirrDebounce]; the previous figures stay on screen meanwhile.
  /// - So does a promise or contract event recorded afterwards (a promise
  ///   can shield a 90+ day loan; a rate change, waiver, capitalisation or
  ///   deferral re-prices an interest loan). Those two company listeners are
  ///   attached only after the owner gate, and their first delivery does not
  ///   re-solve (the FY load already holds the server's docs).
  /// - A company, role, start date or day change rebuilds it from scratch.

  VaultXirrNotifierProvider call(FinancialYear fy) =>
      VaultXirrNotifierProvider._(argument: fy, from: this);

  @override
  String toString() => r'vaultXirrProvider';
}

/// `vaultXirrProvider(fy)`: [fy]'s lending and net-of-funding XIRR.
///
/// - Null for anyone but an owner, and before set-up (nothing attached).
/// - Loading until the Vault flows, entries and lenders have delivered,
///   then the FY load and the solve (in `compute`).
/// - A Vault change afterwards (loan money, an entry or reversal, a lender
///   edit, an account / default bank change) re-loads and re-solves after
///   [vaultXirrDebounce]; the previous figures stay on screen meanwhile.
/// - So does a promise or contract event recorded afterwards (a promise
///   can shield a 90+ day loan; a rate change, waiver, capitalisation or
///   deferral re-prices an interest loan). Those two company listeners are
///   attached only after the owner gate, and their first delivery does not
///   re-solve (the FY load already holds the server's docs).
/// - A company, role, start date or day change rebuilds it from scratch.

abstract class _$VaultXirrNotifier extends $AsyncNotifier<VaultXirrFigures?> {
  late final _$args = ref.$arg as FinancialYear;
  FinancialYear get fy => _$args;

  FutureOr<VaultXirrFigures?> build(FinancialYear fy);
  @$mustCallSuper
  @override
  void runBuild() {
    final ref =
        this.ref as $Ref<AsyncValue<VaultXirrFigures?>, VaultXirrFigures?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<VaultXirrFigures?>, VaultXirrFigures?>,
              AsyncValue<VaultXirrFigures?>,
              Object?,
              Object?
            >;
    element.handleCreate(ref, () => build(_$args));
  }
}
