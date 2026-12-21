// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(vaultRepository)
final vaultRepositoryProvider = VaultRepositoryProvider._();

final class VaultRepositoryProvider
    extends
        $FunctionalProvider<VaultRepository, VaultRepository, VaultRepository>
    with $Provider<VaultRepository> {
  VaultRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultRepositoryHash();

  @$internal
  @override
  $ProviderElement<VaultRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  VaultRepository create(Ref ref) {
    return vaultRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VaultRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VaultRepository>(value),
    );
  }
}

String _$vaultRepositoryHash() => r'14c384f2422cc8126d26094e617deedf57085125';

/// Whether the caller may read the Vault: the active company's owner.
/// False while the role is unknown, so nothing is attached before it is.

@ProviderFor(vaultReadable)
final vaultReadableProvider = VaultReadableProvider._();

/// Whether the caller may read the Vault: the active company's owner.
/// False while the role is unknown, so nothing is attached before it is.

final class VaultReadableProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether the caller may read the Vault: the active company's owner.
  /// False while the role is unknown, so nothing is attached before it is.
  VaultReadableProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultReadableProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultReadableHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return vaultReadable(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$vaultReadableHash() => r'7a0721444fe8d71759a46327c82af9bc74fae418';

/// `vaultSettings/main` (live; null before set-up, and for non-owners).

@ProviderFor(vaultSettings)
final vaultSettingsProvider = VaultSettingsProvider._();

/// `vaultSettings/main` (live; null before set-up, and for non-owners).

final class VaultSettingsProvider
    extends
        $FunctionalProvider<
          AsyncValue<VaultSettings?>,
          VaultSettings?,
          Stream<VaultSettings?>
        >
    with $FutureModifier<VaultSettings?>, $StreamProvider<VaultSettings?> {
  /// `vaultSettings/main` (live; null before set-up, and for non-owners).
  VaultSettingsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultSettingsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultSettingsHash();

  @$internal
  @override
  $StreamProviderElement<VaultSettings?> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<VaultSettings?> create(Ref ref) {
    return vaultSettings(ref);
  }
}

String _$vaultSettingsHash() => r'e3451ae3ddae4e293d83c5f9feb57752d21bb2f3';

/// Every Vault account, archived included (live; empty for non-owners).

@ProviderFor(vaultAccounts)
final vaultAccountsProvider = VaultAccountsProvider._();

/// Every Vault account, archived included (live; empty for non-owners).

final class VaultAccountsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<VaultAccount>>,
          List<VaultAccount>,
          Stream<List<VaultAccount>>
        >
    with
        $FutureModifier<List<VaultAccount>>,
        $StreamProvider<List<VaultAccount>> {
  /// Every Vault account, archived included (live; empty for non-owners).
  VaultAccountsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultAccountsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultAccountsHash();

  @$internal
  @override
  $StreamProviderElement<List<VaultAccount>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<VaultAccount>> create(Ref ref) {
    return vaultAccounts(ref);
  }
}

String _$vaultAccountsHash() => r'c497026e4c3ac1a92c2aad6cba241f48617d6f6e';

/// Every Vault entry (live; empty for non-owners).

@ProviderFor(vaultEntries)
final vaultEntriesProvider = VaultEntriesProvider._();

/// Every Vault entry (live; empty for non-owners).

final class VaultEntriesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<VaultEntry>>,
          List<VaultEntry>,
          Stream<List<VaultEntry>>
        >
    with $FutureModifier<List<VaultEntry>>, $StreamProvider<List<VaultEntry>> {
  /// Every Vault entry (live; empty for non-owners).
  VaultEntriesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultEntriesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultEntriesHash();

  @$internal
  @override
  $StreamProviderElement<List<VaultEntry>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<VaultEntry>> create(Ref ref) {
    return vaultEntries(ref);
  }
}

String _$vaultEntriesHash() => r'ec115566c6b72b837dc3f0b7849db8477c164cd4';

/// Custom expense categories (live; empty for non-owners).

@ProviderFor(vaultCategories)
final vaultCategoriesProvider = VaultCategoriesProvider._();

/// Custom expense categories (live; empty for non-owners).

final class VaultCategoriesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<VaultCategory>>,
          List<VaultCategory>,
          Stream<List<VaultCategory>>
        >
    with
        $FutureModifier<List<VaultCategory>>,
        $StreamProvider<List<VaultCategory>> {
  /// Custom expense categories (live; empty for non-owners).
  VaultCategoriesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultCategoriesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultCategoriesHash();

  @$internal
  @override
  $StreamProviderElement<List<VaultCategory>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<VaultCategory>> create(Ref ref) {
    return vaultCategories(ref);
  }
}

String _$vaultCategoriesHash() => r'0076c68b0fe448e28c331e7a5dab20aef18368fe';

/// Loan disbursements / payments / reversals (every tx, in fact: the
/// engine filters the types) with `paidOn >= startOn` (live).
///
/// The app's existing listeners cannot serve this: `activeTransactions`
/// holds only active contracts, and the history listener only the chart
/// window, while the Vault counts closed and rolled-over loans' money since
/// the start. So this is the one range query of Section 2 §4 (automatic
/// `paidOn` index). Owner only; empty before set-up; re-attached only when
/// `startOn` changes.

@ProviderFor(vaultLoanTransactions)
final vaultLoanTransactionsProvider = VaultLoanTransactionsProvider._();

/// Loan disbursements / payments / reversals (every tx, in fact: the
/// engine filters the types) with `paidOn >= startOn` (live).
///
/// The app's existing listeners cannot serve this: `activeTransactions`
/// holds only active contracts, and the history listener only the chart
/// window, while the Vault counts closed and rolled-over loans' money since
/// the start. So this is the one range query of Section 2 §4 (automatic
/// `paidOn` index). Owner only; empty before set-up; re-attached only when
/// `startOn` changes.

final class VaultLoanTransactionsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<LedgerTransaction>>,
          List<LedgerTransaction>,
          Stream<List<LedgerTransaction>>
        >
    with
        $FutureModifier<List<LedgerTransaction>>,
        $StreamProvider<List<LedgerTransaction>> {
  /// Loan disbursements / payments / reversals (every tx, in fact: the
  /// engine filters the types) with `paidOn >= startOn` (live).
  ///
  /// The app's existing listeners cannot serve this: `activeTransactions`
  /// holds only active contracts, and the history listener only the chart
  /// window, while the Vault counts closed and rolled-over loans' money since
  /// the start. So this is the one range query of Section 2 §4 (automatic
  /// `paidOn` index). Owner only; empty before set-up; re-attached only when
  /// `startOn` changes.
  VaultLoanTransactionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultLoanTransactionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultLoanTransactionsHash();

  @$internal
  @override
  $StreamProviderElement<List<LedgerTransaction>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<LedgerTransaction>> create(Ref ref) {
    return vaultLoanTransactions(ref);
  }
}

String _$vaultLoanTransactionsHash() =>
    r'0c9ffc4720555910efe1ad32e1ab7d3ab32de691';

/// The company's cancelled contracts: their money never counts (E-4).
/// Owner only.

@ProviderFor(vaultCancelledContracts)
final vaultCancelledContractsProvider = VaultCancelledContractsProvider._();

/// The company's cancelled contracts: their money never counts (E-4).
/// Owner only.

final class VaultCancelledContractsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Contract>>,
          List<Contract>,
          Stream<List<Contract>>
        >
    with $FutureModifier<List<Contract>>, $StreamProvider<List<Contract>> {
  /// The company's cancelled contracts: their money never counts (E-4).
  /// Owner only.
  VaultCancelledContractsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultCancelledContractsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultCancelledContractsHash();

  @$internal
  @override
  $StreamProviderElement<List<Contract>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<Contract>> create(Ref ref) {
    return vaultCancelledContracts(ref);
  }
}

String _$vaultCancelledContractsHash() =>
    r'790f6dab448b40b36fc903726c1e9bc87081a07e';

/// One memo per active company (and role: a role change drops it).

@ProviderFor(vaultMemo)
final vaultMemoProvider = VaultMemoProvider._();

/// One memo per active company (and role: a role change drops it).

final class VaultMemoProvider
    extends $FunctionalProvider<VaultMemo, VaultMemo, VaultMemo>
    with $Provider<VaultMemo> {
  /// One memo per active company (and role: a role change drops it).
  VaultMemoProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultMemoProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultMemoHash();

  @$internal
  @override
  $ProviderElement<VaultMemo> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  VaultMemo create(Ref ref) {
    return vaultMemo(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VaultMemo value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VaultMemo>(value),
    );
  }
}

String _$vaultMemoHash() => r'2caaa859b383b8d27fd18ab5c3dbf833cc6bc099';

/// Every cash-in-hand flow (`vaultFlows`, the single source for balances,
/// the statement and XIRR). Empty for non-owners and before set-up.
/// Loading until the settings, accounts, entries, loan money, cancelled
/// contracts and company doc have all delivered for the current company.

@ProviderFor(vaultFlows)
final vaultFlowsProvider = VaultFlowsProvider._();

/// Every cash-in-hand flow (`vaultFlows`, the single source for balances,
/// the statement and XIRR). Empty for non-owners and before set-up.
/// Loading until the settings, accounts, entries, loan money, cancelled
/// contracts and company doc have all delivered for the current company.

final class VaultFlowsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<engine.VaultFlow>>,
          AsyncValue<List<engine.VaultFlow>>,
          AsyncValue<List<engine.VaultFlow>>
        >
    with $Provider<AsyncValue<List<engine.VaultFlow>>> {
  /// Every cash-in-hand flow (`vaultFlows`, the single source for balances,
  /// the statement and XIRR). Empty for non-owners and before set-up.
  /// Loading until the settings, accounts, entries, loan money, cancelled
  /// contracts and company doc have all delivered for the current company.
  VaultFlowsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultFlowsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultFlowsHash();

  @$internal
  @override
  $ProviderElement<AsyncValue<List<engine.VaultFlow>>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<List<engine.VaultFlow>> create(Ref ref) {
    return vaultFlows(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<List<engine.VaultFlow>> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<List<engine.VaultFlow>>>(
        value,
      ),
    );
  }
}

String _$vaultFlowsHash() => r'c27433a4c087ac0268ecfa28d1c8a7ead77970a8';

/// Balances per account (archived included) and in total as of IST
/// today. Null for non-owners and before set-up.

@ProviderFor(vaultBalances)
final vaultBalancesProvider = VaultBalancesProvider._();

/// Balances per account (archived included) and in total as of IST
/// today. Null for non-owners and before set-up.

final class VaultBalancesProvider
    extends
        $FunctionalProvider<
          AsyncValue<engine.VaultBalances?>,
          AsyncValue<engine.VaultBalances?>,
          AsyncValue<engine.VaultBalances?>
        >
    with $Provider<AsyncValue<engine.VaultBalances?>> {
  /// Balances per account (archived included) and in total as of IST
  /// today. Null for non-owners and before set-up.
  VaultBalancesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultBalancesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultBalancesHash();

  @$internal
  @override
  $ProviderElement<AsyncValue<engine.VaultBalances?>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<engine.VaultBalances?> create(Ref ref) {
    return vaultBalances(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<engine.VaultBalances?> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<engine.VaultBalances?>>(
        value,
      ),
    );
  }
}

String _$vaultBalancesHash() => r'7df313da9c13b22ff1e24082898cd1875e542bd6';

/// The FY picker: every FY from the Vault start's to today's, oldest
/// first (F-5, F-7). Empty for non-owners and before set-up.

@ProviderFor(vaultYears)
final vaultYearsProvider = VaultYearsProvider._();

/// The FY picker: every FY from the Vault start's to today's, oldest
/// first (F-5, F-7). Empty for non-owners and before set-up.

final class VaultYearsProvider
    extends
        $FunctionalProvider<
          List<FinancialYear>,
          List<FinancialYear>,
          List<FinancialYear>
        >
    with $Provider<List<FinancialYear>> {
  /// The FY picker: every FY from the Vault start's to today's, oldest
  /// first (F-5, F-7). Empty for non-owners and before set-up.
  VaultYearsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultYearsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultYearsHash();

  @$internal
  @override
  $ProviderElement<List<FinancialYear>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  List<FinancialYear> create(Ref ref) {
    return vaultYears(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<FinancialYear> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<FinancialYear>>(value),
    );
  }
}

String _$vaultYearsHash() => r'5ce87e9dc0175fd1f3419adddab04fe7661ea777';

/// [fy]'s opening / in / out / closing per account and in total
/// (`vaultYear`). Null for non-owners and before set-up.

@ProviderFor(vaultYearSummary)
final vaultYearSummaryProvider = VaultYearSummaryFamily._();

/// [fy]'s opening / in / out / closing per account and in total
/// (`vaultYear`). Null for non-owners and before set-up.

final class VaultYearSummaryProvider
    extends
        $FunctionalProvider<
          AsyncValue<engine.VaultYearSummary?>,
          AsyncValue<engine.VaultYearSummary?>,
          AsyncValue<engine.VaultYearSummary?>
        >
    with $Provider<AsyncValue<engine.VaultYearSummary?>> {
  /// [fy]'s opening / in / out / closing per account and in total
  /// (`vaultYear`). Null for non-owners and before set-up.
  VaultYearSummaryProvider._({
    required VaultYearSummaryFamily super.from,
    required FinancialYear super.argument,
  }) : super(
         retry: null,
         name: r'vaultYearSummaryProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$vaultYearSummaryHash();

  @override
  String toString() {
    return r'vaultYearSummaryProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<AsyncValue<engine.VaultYearSummary?>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<engine.VaultYearSummary?> create(Ref ref) {
    final argument = this.argument as FinancialYear;
    return vaultYearSummary(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<engine.VaultYearSummary?> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride:
          $SyncValueProvider<AsyncValue<engine.VaultYearSummary?>>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is VaultYearSummaryProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$vaultYearSummaryHash() => r'027481740e0c458dd714657b1b713c1233339feb';

/// [fy]'s opening / in / out / closing per account and in total
/// (`vaultYear`). Null for non-owners and before set-up.

final class VaultYearSummaryFamily extends $Family
    with
        $FunctionalFamilyOverride<
          AsyncValue<engine.VaultYearSummary?>,
          FinancialYear
        > {
  VaultYearSummaryFamily._()
    : super(
        retry: null,
        name: r'vaultYearSummaryProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// [fy]'s opening / in / out / closing per account and in total
  /// (`vaultYear`). Null for non-owners and before set-up.

  VaultYearSummaryProvider call(FinancialYear fy) =>
      VaultYearSummaryProvider._(argument: fy, from: this);

  @override
  String toString() => r'vaultYearSummaryProvider';
}

/// What the Vault write paths (`VaultRepository`) need: the company and
/// its Vault docs. Null for non-owners and while the company doc is
/// missing; [VaultSnapshot.settings] is null before set-up.

@ProviderFor(vaultSnapshot)
final vaultSnapshotProvider = VaultSnapshotProvider._();

/// What the Vault write paths (`VaultRepository`) need: the company and
/// its Vault docs. Null for non-owners and while the company doc is
/// missing; [VaultSnapshot.settings] is null before set-up.

final class VaultSnapshotProvider
    extends
        $FunctionalProvider<
          AsyncValue<VaultSnapshot?>,
          AsyncValue<VaultSnapshot?>,
          AsyncValue<VaultSnapshot?>
        >
    with $Provider<AsyncValue<VaultSnapshot?>> {
  /// What the Vault write paths (`VaultRepository`) need: the company and
  /// its Vault docs. Null for non-owners and while the company doc is
  /// missing; [VaultSnapshot.settings] is null before set-up.
  VaultSnapshotProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultSnapshotProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultSnapshotHash();

  @$internal
  @override
  $ProviderElement<AsyncValue<VaultSnapshot?>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<VaultSnapshot?> create(Ref ref) {
    return vaultSnapshot(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<VaultSnapshot?> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<VaultSnapshot?>>(value),
    );
  }
}

String _$vaultSnapshotHash() => r'866e5ffa6268c026e1335620ce36412475a571ea';

@ProviderFor(lenderRepository)
final lenderRepositoryProvider = LenderRepositoryProvider._();

final class LenderRepositoryProvider
    extends
        $FunctionalProvider<
          LenderRepository,
          LenderRepository,
          LenderRepository
        >
    with $Provider<LenderRepository> {
  LenderRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'lenderRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$lenderRepositoryHash();

  @$internal
  @override
  $ProviderElement<LenderRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  LenderRepository create(Ref ref) {
    return lenderRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LenderRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LenderRepository>(value),
    );
  }
}

String _$lenderRepositoryHash() => r'b0b629cbe56c5f39c21ba55414f543e1941e4a8c';

/// Every capital lender (live; empty for non-owners).

@ProviderFor(vaultLenders)
final vaultLendersProvider = VaultLendersProvider._();

/// Every capital lender (live; empty for non-owners).

final class VaultLendersProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<VaultLender>>,
          List<VaultLender>,
          Stream<List<VaultLender>>
        >
    with
        $FutureModifier<List<VaultLender>>,
        $StreamProvider<List<VaultLender>> {
  /// Every capital lender (live; empty for non-owners).
  VaultLendersProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultLendersProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultLendersHash();

  @$internal
  @override
  $StreamProviderElement<List<VaultLender>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<VaultLender>> create(Ref ref) {
    return vaultLenders(ref);
  }
}

String _$vaultLendersHash() => r'44038cf131b42cb18e2e4bb57b66b1b1855166a9';

/// D-2: every lender's derived figures as of IST today (`replayLender`
/// from the Vault start), sorted by name. Empty for non-owners and before
/// set-up. Re-derived only when the lenders, the entries, the start or
/// today change.

@ProviderFor(lenderStates)
final lenderStatesProvider = LenderStatesProvider._();

/// D-2: every lender's derived figures as of IST today (`replayLender`
/// from the Vault start), sorted by name. Empty for non-owners and before
/// set-up. Re-derived only when the lenders, the entries, the start or
/// today change.

final class LenderStatesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<LenderState>>,
          AsyncValue<List<LenderState>>,
          AsyncValue<List<LenderState>>
        >
    with $Provider<AsyncValue<List<LenderState>>> {
  /// D-2: every lender's derived figures as of IST today (`replayLender`
  /// from the Vault start), sorted by name. Empty for non-owners and before
  /// set-up. Re-derived only when the lenders, the entries, the start or
  /// today change.
  LenderStatesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'lenderStatesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$lenderStatesHash();

  @$internal
  @override
  $ProviderElement<AsyncValue<List<LenderState>>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<List<LenderState>> create(Ref ref) {
    return lenderStates(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<List<LenderState>> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<List<LenderState>>>(
        value,
      ),
    );
  }
}

String _$lenderStatesHash() => r'5fa6b3af562674ef97eb3c745080f6acc63733f9';
