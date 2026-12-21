import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/sync/resilient_stream.dart' show neverStream;
import '../../../core/time/civil_date.dart';
import '../../../core/time/clock_provider.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/ledger/financial_year.dart';
import '../../../domain/ledger/lender_interest.dart';
import '../../../domain/ledger/vault_ledger.dart' as engine;
import '../../../domain/ledger/vault_ledger.dart'
    show VaultBalances, VaultFlow, VaultYearSummary, balancesAsOf, vaultYear;
import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart';
import '../data/lender_repository.dart';
import '../data/vault_repository.dart';

part 'vault_providers.g.dart';

// The Vault application layer (2026-12-17 run, Task 6).
//
// Every `vault*` collection is owner only in the rules: a collector's
// listener would be denied. So every Vault listener here checks
// [vaultReadableProvider] FIRST and, for anyone but an owner (a role not
// known yet included), attaches nothing and returns the empty state. The
// loan-money listener is gated the same way.
//
// Figures are derived on the device from the live (cache-first) snapshots:
// a write lands in the local cache before the server ack, the listeners
// emit it, and the balances move at once (offline too). No count() / sum().

@Riverpod(keepAlive: true)
VaultRepository vaultRepository(Ref ref) => VaultRepository(
  firestore: ref.watch(firestoreProvider),
  clock: ref.watch(clockProvider),
);

/// Whether the caller may read the Vault: the active company's owner.
/// False while the role is unknown, so nothing is attached before it is.
@Riverpod(keepAlive: true)
bool vaultReadable(Ref ref) => ref.watch(currentRoleProvider) == Role.owner;

/// `vaultSettings/main` (live; null before set-up, and for non-owners).
@Riverpod(keepAlive: true)
Stream<VaultSettings?> vaultSettings(Ref ref) {
  if (!ref.watch(vaultReadableProvider)) {
    return Stream<VaultSettings?>.value(null);
  }
  final repo = ref.watch(vaultRepositoryProvider);
  return watchCompanyScoped<VaultSettings?>(
    ref,
    label: 'vault settings',
    none: null,
    attach: repo.watchSettings,
  );
}

/// Every Vault account, archived included (live; empty for non-owners).
@Riverpod(keepAlive: true)
Stream<List<VaultAccount>> vaultAccounts(Ref ref) {
  const none = <VaultAccount>[];
  if (!ref.watch(vaultReadableProvider)) {
    return Stream<List<VaultAccount>>.value(none);
  }
  final repo = ref.watch(vaultRepositoryProvider);
  return watchCompanyScoped<List<VaultAccount>>(
    ref,
    label: 'vault accounts',
    none: none,
    attach: repo.watchAccounts,
  );
}

/// Every Vault entry (live; empty for non-owners).
@Riverpod(keepAlive: true)
Stream<List<VaultEntry>> vaultEntries(Ref ref) {
  const none = <VaultEntry>[];
  if (!ref.watch(vaultReadableProvider)) {
    return Stream<List<VaultEntry>>.value(none);
  }
  final repo = ref.watch(vaultRepositoryProvider);
  return watchCompanyScoped<List<VaultEntry>>(
    ref,
    label: 'vault entries',
    none: none,
    attach: repo.watchEntries,
  );
}

/// Custom expense categories (live; empty for non-owners).
@Riverpod(keepAlive: true)
Stream<List<VaultCategory>> vaultCategories(Ref ref) {
  const none = <VaultCategory>[];
  if (!ref.watch(vaultReadableProvider)) {
    return Stream<List<VaultCategory>>.value(none);
  }
  final repo = ref.watch(vaultRepositoryProvider);
  return watchCompanyScoped<List<VaultCategory>>(
    ref,
    label: 'vault categories',
    none: none,
    attach: repo.watchCategories,
  );
}

/// Loan disbursements / payments / reversals (every tx, in fact: the
/// engine filters the types) with `paidOn >= startOn` (live).
///
/// The app's existing listeners cannot serve this: `activeTransactions`
/// holds only active contracts, and the history listener only the chart
/// window, while the Vault counts closed and rolled-over loans' money since
/// the start. So this is the one range query of Section 2 §4 (automatic
/// `paidOn` index). Owner only; empty before set-up; re-attached only when
/// `startOn` changes.
@Riverpod(keepAlive: true)
Stream<List<LedgerTransaction>> vaultLoanTransactions(Ref ref) {
  const none = <LedgerTransaction>[];
  if (!ref.watch(vaultReadableProvider)) {
    return Stream<List<LedgerTransaction>>.value(none);
  }
  final start = ref.watch(
    vaultSettingsProvider.select(
      (AsyncValue<VaultSettings?> s) =>
          (ready: s.hasValue && !s.isLoading, startOn: s.value?.startOn),
    ),
  );
  if (!start.ready) return neverStream<List<LedgerTransaction>>();
  final startOn = start.startOn;
  if (startOn == null) return Stream<List<LedgerTransaction>>.value(none);
  final repo = ref.watch(vaultRepositoryProvider);
  return watchCompanyScoped<List<LedgerTransaction>>(
    ref,
    label: 'vault loan money',
    none: none,
    attach: (String cid) => repo.watchLoanTransactionsSince(cid, startOn),
  );
}

/// The company's cancelled contracts: their money never counts (E-4).
/// Owner only.
@Riverpod(keepAlive: true)
Stream<List<Contract>> vaultCancelledContracts(Ref ref) {
  const none = <Contract>[];
  if (!ref.watch(vaultReadableProvider)) {
    return Stream<List<Contract>>.value(none);
  }
  final repo = ref.watch(vaultRepositoryProvider);
  return watchCompanyScoped<List<Contract>>(
    ref,
    label: 'cancelled contracts',
    none: none,
    attach: repo.watchCancelledContracts,
  );
}

/// The company doc's Vault fields: `ready` once it has delivered.
typedef _CompanyBank = ({bool ready, String? defaultBankId});

_CompanyBank _companyBank(AsyncValue<Company?> a) =>
    (ready: a.hasValue, defaultBankId: a.value?.defaultBankAccountId);

/// Memo for the Vault figures (NFR: memoised per input identity). The
/// engine is re-run only when one of its input snapshots is a new
/// instance (a listener emitted), the default bank, the FY / start or
/// today changed; otherwise the previous result instance is returned, so
/// dependants do not rebuild either.
final class VaultMemo {
  /// How many times each engine function ran (tests / diagnostics).
  int flowsComputeCount = 0;
  int yearComputeCount = 0;
  int balancesComputeCount = 0;

  _FlowsKey? _flowsKey;
  List<VaultFlow>? _flows;

  final Map<FinancialYear, _YearEntry> _years = <FinancialYear, _YearEntry>{};

  _BalancesEntry? _balances;

  List<VaultFlow> flows({
    required VaultSettings settings,
    required List<VaultAccount> accounts,
    required List<VaultEntry> entries,
    required List<LedgerTransaction> loanTxs,
    required List<Contract> cancelledContracts,
    required String? defaultBankId,
  }) {
    final key = _FlowsKey(
      settings,
      accounts,
      entries,
      loanTxs,
      cancelledContracts,
      defaultBankId,
    );
    final cached = _flows;
    if (cached != null && _flowsKey!.sameAs(key)) return cached;
    flowsComputeCount++;
    final out = List<VaultFlow>.unmodifiable(
      engine.vaultFlows(
        settings: settings,
        accounts: accounts,
        entries: entries,
        loanTxs: loanTxs,
        contractsById: <String, Contract>{
          for (final c in cancelledContracts) c.id: c,
        },
        defaultBankId: defaultBankId,
      ),
    );
    _flowsKey = key;
    _flows = out;
    return out;
  }

  VaultYearSummary year({
    required List<VaultFlow> flows,
    required FinancialYear fy,
    required CivilDate startOn,
    required CivilDate today,
    required List<VaultAccount> accounts,
  }) {
    final cached = _years[fy];
    if (cached != null &&
        identical(cached.flows, flows) &&
        identical(cached.accounts, accounts) &&
        cached.startOn == startOn &&
        cached.today == today) {
      return cached.summary;
    }
    yearComputeCount++;
    final summary = vaultYear(
      flows,
      fy,
      startOn,
      today,
      accountIds: <String>[for (final a in accounts) a.id],
    );
    _years[fy] = _YearEntry(flows, accounts, startOn, today, summary);
    return summary;
  }

  VaultBalances balances({
    required List<VaultFlow> flows,
    required List<VaultAccount> accounts,
    required CivilDate today,
  }) {
    final cached = _balances;
    if (cached != null &&
        identical(cached.flows, flows) &&
        identical(cached.accounts, accounts) &&
        cached.today == today) {
      return cached.balances;
    }
    balancesComputeCount++;
    final b = balancesAsOf(flows, <String>[
      for (final a in accounts) a.id,
    ], today);
    _balances = _BalancesEntry(flows, accounts, today, b);
    return b;
  }
}

final class _FlowsKey {
  const _FlowsKey(
    this.settings,
    this.accounts,
    this.entries,
    this.loanTxs,
    this.cancelled,
    this.defaultBankId,
  );

  final VaultSettings settings;
  final List<VaultAccount> accounts;
  final List<VaultEntry> entries;
  final List<LedgerTransaction> loanTxs;
  final List<Contract> cancelled;
  final String? defaultBankId;

  bool sameAs(_FlowsKey o) =>
      identical(settings, o.settings) &&
      identical(accounts, o.accounts) &&
      identical(entries, o.entries) &&
      identical(loanTxs, o.loanTxs) &&
      identical(cancelled, o.cancelled) &&
      defaultBankId == o.defaultBankId;
}

final class _YearEntry {
  const _YearEntry(
    this.flows,
    this.accounts,
    this.startOn,
    this.today,
    this.summary,
  );

  final List<VaultFlow> flows;
  final List<VaultAccount> accounts;
  final CivilDate startOn;
  final CivilDate today;
  final VaultYearSummary summary;
}

final class _BalancesEntry {
  const _BalancesEntry(this.flows, this.accounts, this.today, this.balances);

  final List<VaultFlow> flows;
  final List<VaultAccount> accounts;
  final CivilDate today;
  final VaultBalances balances;
}

/// One memo per active company (and role: a role change drops it).
@Riverpod(keepAlive: true)
VaultMemo vaultMemo(Ref ref) {
  ref
    ..watch(activeCompanyIdProvider.select((AsyncValue<String?> v) => v.value))
    ..watch(vaultReadableProvider);
  return VaultMemo();
}

/// The first error among [values], or null.
AsyncError<T>? _firstError<T>(List<AsyncValue<Object?>> values) {
  for (final v in values) {
    if (v.hasError) {
      return AsyncError<T>(v.error!, v.stackTrace ?? StackTrace.current);
    }
  }
  return null;
}

/// Whether any of [values] is loading (a company switch included) or has
/// not delivered yet.
bool _pending(List<AsyncValue<Object?>> values) =>
    values.any((AsyncValue<Object?> v) => v.isLoading || !v.hasValue);

/// Every cash-in-hand flow (`vaultFlows`, the single source for balances,
/// the statement and XIRR). Empty for non-owners and before set-up.
/// Loading until the settings, accounts, entries, loan money, cancelled
/// contracts and company doc have all delivered for the current company.
@Riverpod(keepAlive: true)
AsyncValue<List<VaultFlow>> vaultFlows(Ref ref) {
  const none = <VaultFlow>[];
  if (!ref.watch(vaultReadableProvider)) {
    return const AsyncData<List<VaultFlow>>(none);
  }
  final settings = ref.watch(vaultSettingsProvider);
  final accounts = ref.watch(vaultAccountsProvider);
  final entries = ref.watch(vaultEntriesProvider);
  final loanTxs = ref.watch(vaultLoanTransactionsProvider);
  final cancelled = ref.watch(vaultCancelledContractsProvider);
  final bank = ref.watch(activeCompanyProvider.select(_companyBank));
  final memo = ref.watch(vaultMemoProvider);

  final inputs = <AsyncValue<Object?>>[settings, accounts, entries, cancelled];
  final error = _firstError<List<VaultFlow>>(<AsyncValue<Object?>>[
    ...inputs,
    loanTxs,
  ]);
  if (error != null) return error;
  if (_pending(inputs) || !bank.ready) {
    return const AsyncLoading<List<VaultFlow>>();
  }
  final s = settings.requireValue;
  if (s == null) return const AsyncData<List<VaultFlow>>(none);
  if (_pending(<AsyncValue<Object?>>[loanTxs])) {
    return const AsyncLoading<List<VaultFlow>>();
  }
  return AsyncData<List<VaultFlow>>(
    memo.flows(
      settings: s,
      accounts: accounts.requireValue,
      entries: entries.requireValue,
      loanTxs: loanTxs.requireValue,
      cancelledContracts: cancelled.requireValue,
      defaultBankId: bank.defaultBankId,
    ),
  );
}

/// Balances per account (archived included) and in total as of IST
/// today. Null for non-owners and before set-up.
@Riverpod(keepAlive: true)
AsyncValue<VaultBalances?> vaultBalances(Ref ref) {
  final flows = ref.watch(vaultFlowsProvider);
  final settings = ref.watch(vaultSettingsProvider);
  final accounts = ref.watch(vaultAccountsProvider);
  final today = ref.watch(todayProvider);
  final memo = ref.watch(vaultMemoProvider);
  if (flows.hasError) {
    return AsyncError<VaultBalances?>(flows.error!, flows.stackTrace!);
  }
  if (!flows.hasValue || flows.isLoading) {
    return const AsyncLoading<VaultBalances?>();
  }
  if (settings.value == null) return const AsyncData<VaultBalances?>(null);
  return AsyncData<VaultBalances?>(
    memo.balances(
      flows: flows.requireValue,
      accounts: accounts.requireValue,
      today: today,
    ),
  );
}

/// The FY picker: every FY from the Vault start's to today's, oldest
/// first (F-5, F-7). Empty for non-owners and before set-up.
@Riverpod(keepAlive: true)
List<FinancialYear> vaultYears(Ref ref) {
  final startOn = ref.watch(
    vaultSettingsProvider.select(
      (AsyncValue<VaultSettings?> s) => s.value?.startOn,
    ),
  );
  if (startOn == null) return const <FinancialYear>[];
  return FinancialYear.yearsBetween(startOn, ref.watch(todayProvider));
}

/// [fy]'s opening / in / out / closing per account and in total
/// (`vaultYear`). Null for non-owners and before set-up.
@riverpod
AsyncValue<VaultYearSummary?> vaultYearSummary(Ref ref, FinancialYear fy) {
  final flows = ref.watch(vaultFlowsProvider);
  final settings = ref.watch(vaultSettingsProvider);
  final accounts = ref.watch(vaultAccountsProvider);
  final today = ref.watch(todayProvider);
  final memo = ref.watch(vaultMemoProvider);
  if (flows.hasError) {
    return AsyncError<VaultYearSummary?>(flows.error!, flows.stackTrace!);
  }
  if (!flows.hasValue || flows.isLoading) {
    return const AsyncLoading<VaultYearSummary?>();
  }
  final s = settings.value;
  if (s == null) return const AsyncData<VaultYearSummary?>(null);
  return AsyncData<VaultYearSummary?>(
    memo.year(
      flows: flows.requireValue,
      fy: fy,
      startOn: s.startOn,
      today: today,
      accounts: accounts.requireValue,
    ),
  );
}

/// What the Vault write paths (`VaultRepository`) need: the company and
/// its Vault docs. Null for non-owners and while the company doc is
/// missing; [VaultSnapshot.settings] is null before set-up.
@Riverpod(keepAlive: true)
AsyncValue<VaultSnapshot?> vaultSnapshot(Ref ref) {
  if (!ref.watch(vaultReadableProvider)) {
    return const AsyncData<VaultSnapshot?>(null);
  }
  final company = ref.watch(activeCompanyProvider);
  final settings = ref.watch(vaultSettingsProvider);
  final accounts = ref.watch(vaultAccountsProvider);
  final entries = ref.watch(vaultEntriesProvider);
  final categories = ref.watch(vaultCategoriesProvider);
  final all = <AsyncValue<Object?>>[
    company,
    settings,
    accounts,
    entries,
    categories,
  ];
  final error = _firstError<VaultSnapshot?>(all);
  if (error != null) return error;
  if (_pending(all)) return const AsyncLoading<VaultSnapshot?>();
  final c = company.requireValue;
  if (c == null) return const AsyncData<VaultSnapshot?>(null);
  return AsyncData<VaultSnapshot?>(
    VaultSnapshot(
      company: c,
      settings: settings.requireValue,
      accounts: accounts.requireValue,
      entries: entries.requireValue,
      categories: categories.requireValue,
    ),
  );
}

// ----------------------------------------------------------- lenders
// Capital lenders (Task 11). Owner only, like every Vault collection: the
// listener is not attached for anyone else.

@Riverpod(keepAlive: true)
LenderRepository lenderRepository(Ref ref) => LenderRepository(
  firestore: ref.watch(firestoreProvider),
  clock: ref.watch(clockProvider),
);

/// Every capital lender (live; empty for non-owners).
@Riverpod(keepAlive: true)
Stream<List<VaultLender>> vaultLenders(Ref ref) {
  const none = <VaultLender>[];
  if (!ref.watch(vaultReadableProvider)) {
    return Stream<List<VaultLender>>.value(none);
  }
  final repo = ref.watch(lenderRepositoryProvider);
  return watchCompanyScoped<List<VaultLender>>(
    ref,
    label: 'vault lenders',
    none: none,
    attach: repo.watchLenders,
  );
}

/// D-2: every lender's derived figures as of IST today (`replayLender`
/// from the Vault start), sorted by name. Empty for non-owners and before
/// set-up. Re-derived only when the lenders, the entries, the start or
/// today change.
@Riverpod(keepAlive: true)
AsyncValue<List<LenderState>> lenderStates(Ref ref) {
  const none = <LenderState>[];
  if (!ref.watch(vaultReadableProvider)) {
    return const AsyncData<List<LenderState>>(none);
  }
  final settings = ref.watch(vaultSettingsProvider);
  final lenders = ref.watch(vaultLendersProvider);
  final entries = ref.watch(vaultEntriesProvider);
  final today = ref.watch(todayProvider);
  final all = <AsyncValue<Object?>>[settings, lenders, entries];
  final error = _firstError<List<LenderState>>(all);
  if (error != null) return error;
  if (_pending(all)) return const AsyncLoading<List<LenderState>>();
  final s = settings.requireValue;
  if (s == null) return const AsyncData<List<LenderState>>(none);
  final list = entries.requireValue;
  final sorted = <VaultLender>[
    ...lenders.requireValue,
  ]..sort((VaultLender a, VaultLender b) => a.nameLower.compareTo(b.nameLower));
  return AsyncData<List<LenderState>>(
    List<LenderState>.unmodifiable(<LenderState>[
      for (final l in sorted)
        replayLender(l, list, asOf: today, startOn: s.startOn),
    ]),
  );
}
