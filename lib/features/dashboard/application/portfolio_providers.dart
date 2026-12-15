import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/time/civil_date.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart'
    show activeCompanyIdProvider, watchCompanyScoped;
import '../../contracts/application/ledger_providers.dart';
import '../../promises/application/promise_providers.dart';

part 'portfolio_providers.g.dart';

/// First day of the dashboard's history window (changes once a month).
@Riverpod(keepAlive: true)
CivilDate historyWindowStart(Ref ref) =>
    ref.watch(todayProvider.select(chartWindowStart));

/// The active company's closed and rolled-over contracts (live).
@Riverpod(keepAlive: true)
Stream<List<Contract>> historyContracts(Ref ref) {
  final repo = ref.watch(ledgerSnapshotRepositoryProvider);
  return watchCompanyScoped<List<Contract>>(
    ref,
    label: 'history contracts',
    none: const <Contract>[],
    attach: repo.watchHistoryContracts,
  );
}

/// Transactions of inactive contracts inside the chart window (live).
@Riverpod(keepAlive: true)
Stream<List<LedgerTransaction>> historyTransactions(Ref ref) {
  final repo = ref.watch(ledgerSnapshotRepositoryProvider);
  final since = ref.watch(historyWindowStartProvider);
  return watchCompanyScoped<List<LedgerTransaction>>(
    ref,
    label: 'history transactions',
    none: const <LedgerTransaction>[],
    attach: (String cid) => repo.watchHistoryTransactions(cid, since),
  );
}

/// Installments of inactive contracts inside the chart window (live).
@Riverpod(keepAlive: true)
Stream<List<Installment>> historyInstallments(Ref ref) {
  final repo = ref.watch(ledgerSnapshotRepositoryProvider);
  final since = ref.watch(historyWindowStartProvider);
  return watchCompanyScoped<List<Installment>>(
    ref,
    label: 'history installments',
    none: const <Installment>[],
    attach: (String cid) => repo.watchHistoryInstallments(cid, since),
  );
}

/// Ids of the closed / rolled-over INTEREST loans, sorted and joined (a
/// stable key, so the listener below re-attaches only when the set
/// changes).
@Riverpod(keepAlive: true)
String historyInterestIds(Ref ref) {
  final list = ref.watch(historyContractsProvider).value ?? const <Contract>[];
  final ids = <String>[
    for (final c in list)
      if (c.isInterest) c.id,
  ]..sort();
  return ids.join(',');
}

/// Every transaction of the closed interest loans (Sprint 11). Their
/// replays need the full history, not just the chart window, so that
/// interest earned and the excess check use the exact splits.
@Riverpod(keepAlive: true)
Stream<List<LedgerTransaction>> historyInterestTransactions(Ref ref) {
  final key = ref.watch(historyInterestIdsProvider);
  // No closed interest loan (every company before Sprint 11): no listener.
  if (key.isEmpty) {
    return Stream<List<LedgerTransaction>>.value(const <LedgerTransaction>[]);
  }
  final repo = ref.watch(ledgerSnapshotRepositoryProvider);
  final ids = key.split(',');
  return watchCompanyScoped<List<LedgerTransaction>>(
    ref,
    label: 'history interest transactions',
    none: const <LedgerTransaction>[],
    attach: (String cid) => repo.watchTransactionsOfContracts(cid, ids),
  );
}

/// One memo for the closed interest loans of the active company.
@Riverpod(keepAlive: true)
ProjectionMemo historyProjectionMemo(Ref ref) {
  ref.watch(activeCompanyIdProvider.select((AsyncValue<String?> v) => v.value));
  return ProjectionMemo();
}

/// Replays of the closed / rolled-over interest loans (memoised; the
/// events come from the company-wide listener). Passed to
/// [computePortfolio] so their interest earned counts and their excess is
/// the replay's.
@Riverpod(keepAlive: true)
AsyncValue<List<ContractProjection>> historyInterestProjections(Ref ref) {
  final history = ref.watch(historyContractsProvider);
  final txs = ref.watch(historyInterestTransactionsProvider);
  if (ref.watch(historyInterestIdsProvider).isEmpty) {
    return const AsyncData<List<ContractProjection>>(<ContractProjection>[]);
  }
  final events = ref.watch(companyContractEventsProvider);
  final today = ref.watch(todayProvider);
  final memo = ref.watch(historyProjectionMemoProvider);
  for (final AsyncValue<Object?> v in <AsyncValue<Object?>>[
    history,
    txs,
    events,
  ]) {
    if (v.hasError) {
      return AsyncError<List<ContractProjection>>(
        v.error!,
        v.stackTrace ?? StackTrace.current,
      );
    }
    if (v.isLoading || !v.hasValue) {
      return const AsyncLoading<List<ContractProjection>>();
    }
  }
  final projections = memo.project(
    contracts: <Contract>[
      for (final c in history.requireValue)
        if (c.isInterest) c,
    ],
    installments: const <Installment>[],
    transactions: txs.requireValue,
    events: events.requireValue,
    today: today,
  );
  return AsyncData<List<ContractProjection>>(
    projections.values.toList(growable: false),
  );
}

/// The last [PortfolioMetrics] computed for the active company. Reset on a
/// company switch, so a stale value never crosses companies.
final class PortfolioHolder {
  PortfolioMetrics? last;
}

/// One holder per active company (see [portfolioProvider]).
@Riverpod(keepAlive: true)
PortfolioHolder portfolioHolder(Ref ref) {
  ref.watch(activeCompanyIdProvider.select((AsyncValue<String?> v) => v.value));
  return PortfolioHolder();
}

/// Dashboard, calendar and overdue figures for the active company. Loading
/// until the active projections and the three history listeners have
/// delivered for this company. While a listener reloads afterwards (a
/// re-subscription at the month change, a loan closing), the last figures
/// stay on screen instead of a spinner.
@Riverpod(keepAlive: true)
AsyncValue<PortfolioMetrics> portfolio(Ref ref) {
  final projections = ref.watch(activeProjectionsProvider);
  final activeTx = ref.watch(activeTransactionsProvider);
  final history = ref.watch(historyContractsProvider);
  final historyTx = ref.watch(historyTransactionsProvider);
  final historyInst = ref.watch(historyInstallmentsProvider);
  final historyInterest = ref.watch(historyInterestProjectionsProvider);
  final today = ref.watch(todayProvider);
  final holder = ref.watch(portfolioHolderProvider);
  // Never blocks: no promises (the raw figures) until the views are ready.
  final promiseViews = ref.watch(activePromiseViewsProvider).value;

  for (final AsyncValue<Object?> v in <AsyncValue<Object?>>[
    projections,
    activeTx,
    history,
    historyTx,
    historyInst,
    historyInterest,
  ]) {
    if (v.hasError) {
      return AsyncError<PortfolioMetrics>(
        v.error!,
        v.stackTrace ?? StackTrace.current,
      );
    }
  }
  final inputs = <AsyncValue<Object?>>[
    projections,
    activeTx,
    history,
    historyTx,
    historyInst,
    historyInterest,
  ];
  // isLoading also covers a company switch, where a listener still holds
  // the previous company's value; the holder is reset then.
  if (inputs.any((AsyncValue<Object?> v) => v.isLoading || !v.hasValue)) {
    final last = holder.last;
    return last == null
        ? const AsyncLoading<PortfolioMetrics>()
        : AsyncData<PortfolioMetrics>(last);
  }

  final active = projections.requireValue;
  final metrics = computePortfolio(
    // Closed interest loans too: their interest earned counts and their
    // excess is the replay's (computePortfolio keeps only active ones for
    // the live figures).
    projections: <ContractProjection>[
      ...active.values,
      ...historyInterest.requireValue,
    ],
    allTransactions: dashboardTransactions(
      active: activeTx.requireValue,
      history: historyTx.requireValue,
      historyContractIds: <String>{for (final c in history.requireValue) c.id},
    ),
    today: today,
    contractsById: <String, Contract>{
      for (final p in active.values) p.contract.id: p.contract,
    },
    historyContracts: history.requireValue,
    // Deduped by id; rows of contracts that are active are dropped in the
    // domain (active wins).
    historyInstallments: <String, Installment>{
      for (final i in historyInst.requireValue) i.id: i,
    }.values,
    promiseViews: promiseViews,
  );
  holder.last = metrics;
  return AsyncData<PortfolioMetrics>(metrics);
}

/// The transactions the dashboard folds: every active one, plus inactive
/// ones only of closed / rolled-over contracts ([historyContractIds]). A
/// cancelled contract's transactions (inactive, contract not in history)
/// are dropped, so a cancelled onboarded loan leaves collected, today,
/// this month, the chart and the calendar entirely. A transaction caught
/// between the two listeners during a close / reopen appears once: the
/// active side wins.
List<LedgerTransaction> dashboardTransactions({
  required Iterable<LedgerTransaction> active,
  required Iterable<LedgerTransaction> history,
  required Set<String> historyContractIds,
}) => <String, LedgerTransaction>{
  for (final t in history)
    if (historyContractIds.contains(t.contractId)) t.id: t,
  for (final t in active) t.id: t,
}.values.toList(growable: false);

/// Memoised collections chart series for [period].
@riverpod
List<CollectionBucket>? collectionsSeries(Ref ref, ChartPeriod period) =>
    ref.watch(portfolioProvider).value?.collectionsSeries(period);

/// Memoised calendar buckets for one month.
@riverpod
List<CalendarDay>? calendarMonth(Ref ref, int year, int month) =>
    ref.watch(portfolioProvider).value?.calendarBuckets(year, month);

/// Memoised schedule rows due in [from]..[to] (calendar day and month
/// lists).
@riverpod
List<DueRowItem>? dueItems(Ref ref, CivilDate from, CivilDate to) =>
    ref.watch(portfolioProvider).value?.dueItemsBetween(from, to);

/// Overdue loans of the active company, grouped per contract.
@Riverpod(keepAlive: true)
List<OverdueLoan>? overdueLoans(Ref ref) {
  final m = ref.watch(portfolioProvider).value;
  return m == null ? null : groupOverdueByLoan(m.overdueList);
}
