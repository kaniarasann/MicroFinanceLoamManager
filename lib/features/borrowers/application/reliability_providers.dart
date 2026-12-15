import 'dart:developer' as developer;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/time/civil_date.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart';
import '../../contracts/application/ledger_providers.dart';
import '../../promises/application/promise_providers.dart';
import 'borrower_providers.dart';

part 'reliability_providers.g.dart';

/// One borrower's reliability score for the UI (Section 1 D-1 to D-4).
///
/// [score] is null when it could not be computed at all ("Score
/// unavailable"). [partial] is true when it was computed from what was
/// available (the history or the promises listener failed). Never written
/// anywhere (D-4).
final class BorrowerReliability {
  const BorrowerReliability({
    required this.score,
    required this.today,
    this.partial = false,
  });

  /// The neutral "Score unavailable" state.
  const BorrowerReliability.unavailable(this.today)
    : score = null,
      partial = true;

  final ReliabilityScore? score;
  final CivilDate today;
  final bool partial;

  /// First day of the score window (`reliabilityWindowStart`).
  CivilDate get windowStart => reliabilityWindowStart(today);

  bool get isAvailable => score != null;
}

/// Installments of a borrower's closed / rolled-over / cancelled loans, in
/// full (see `watchBorrowerHistoryInstallments`). On demand.
@riverpod
Stream<List<Installment>> borrowerHistoryInstallments(
  Ref ref,
  String borrowerId,
) {
  final repo = ref.watch(ledgerSnapshotRepositoryProvider);
  return watchCompanyScoped<List<Installment>>(
    ref,
    label: 'borrower history installments',
    none: const <Installment>[],
    attach: (String cid) =>
        repo.watchBorrowerHistoryInstallments(cid, borrowerId),
  );
}

/// The reliability score of one borrower in the active company (lazy,
/// auto-disposed family; Section 2, Architecture Decision 3).
///
/// Inputs, all filtered to [borrowerId]:
/// - active loans: [activeProjectionsProvider] (memoised `projectAny`) and
///   [activeTransactionsProvider];
/// - closed / rolled-over loans: the borrower's history contracts,
///   transactions and installments (in full, so the FIFO replay is exact),
///   projected here with `projectAny` and the company's contract events.
///   The installment listener is attached only when the borrower has a
///   non-cancelled history loan (cancelled loans score nothing);
/// - promises: [companyPromisesProvider] (400 days, which covers the
///   window), outcomes from `promiseViewFor` per loan.
///
/// Never an [AsyncError]: loading until the active projections and the
/// history have delivered; a history or promise error scores from what is
/// available (`partial`); an active-ledger error or an unexpected failure
/// gives [BorrowerReliability.unavailable].
@riverpod
AsyncValue<BorrowerReliability> borrowerReliability(
  Ref ref,
  String borrowerId,
) {
  final today = ref.watch(todayProvider);
  final projections = ref.watch(activeProjectionsProvider);
  if (projections.hasError) {
    return AsyncData<BorrowerReliability>(
      BorrowerReliability.unavailable(today),
    );
  }
  if (projections.isLoading || !projections.hasValue) {
    return const AsyncLoading<BorrowerReliability>();
  }
  final history = ref.watch(borrowerHistoryContractsProvider(borrowerId));
  if (history.isLoading && !history.hasError) {
    return const AsyncLoading<BorrowerReliability>();
  }
  var partial = history.hasError;
  final scoredHistory = <Contract>[
    if (!history.hasError)
      for (final c in history.value ?? const <Contract>[])
        if (c.status != ContractStatus.cancelled) c,
  ];

  var historyTx = const <LedgerTransaction>[];
  var historyInst = const <Installment>[];
  if (scoredHistory.isNotEmpty) {
    final tx = ref.watch(borrowerHistoryTransactionsProvider(borrowerId));
    final inst = ref.watch(borrowerHistoryInstallmentsProvider(borrowerId));
    if ((tx.isLoading && !tx.hasError) || (inst.isLoading && !inst.hasError)) {
      return const AsyncLoading<BorrowerReliability>();
    }
    if (tx.hasError || inst.hasError) {
      // Without both, the closed loans cannot be replayed: score the
      // active ones only.
      partial = true;
      scoredHistory.clear();
    } else {
      historyTx = tx.requireValue;
      historyInst = inst.requireValue;
    }
  }

  final events = ref.watch(companyContractEventsProvider);
  final promises = ref.watch(companyPromisesProvider);
  if (promises.hasError) partial = true;
  final activeTx =
      ref.watch(activeTransactionsProvider).value ??
      const <LedgerTransaction>[];

  try {
    final score = _score(
      borrowerId: borrowerId,
      active: projections.requireValue,
      activeTx: activeTx,
      history: scoredHistory,
      historyTx: historyTx,
      historyInst: historyInst,
      events: events.value ?? const <ContractEvent>[],
      promises: promises.hasError
          ? const <Promise>[]
          : promises.value ?? const <Promise>[],
      today: today,
    );
    return AsyncData<BorrowerReliability>(
      BorrowerReliability(score: score, today: today, partial: partial),
    );
  } on Object catch (e, st) {
    developer.log(
      'reliability score unavailable',
      name: 'ledger.reliability',
      error: e,
      stackTrace: st,
    );
    return AsyncData<BorrowerReliability>(
      BorrowerReliability.unavailable(today),
    );
  }
}

ReliabilityScore _score({
  required String borrowerId,
  required Map<String, ContractProjection> active,
  required List<LedgerTransaction> activeTx,
  required List<Contract> history,
  required List<LedgerTransaction> historyTx,
  required List<Installment> historyInst,
  required List<ContractEvent> events,
  required List<Promise> promises,
  required CivilDate today,
}) {
  final txBy = <String, List<LedgerTransaction>>{};
  for (final t in <LedgerTransaction>[...activeTx, ...historyTx]) {
    if (t.borrowerId == borrowerId) {
      (txBy[t.contractId] ??= <LedgerTransaction>[]).add(t);
    }
  }
  final promisesBy = <String, List<Promise>>{};
  for (final p in promises) {
    if (p.borrowerId == borrowerId) {
      (promisesBy[p.contractId] ??= <Promise>[]).add(p);
    }
  }

  // An active projection wins over a history doc caught mid-close.
  final loans = <String, ContractProjection>{};
  if (history.isNotEmpty) {
    final instBy = <String, List<Installment>>{};
    for (final i in historyInst) {
      (instBy[i.contractId] ??= <Installment>[]).add(i);
    }
    final evBy = <String, List<ContractEvent>>{};
    for (final e in events) {
      (evBy[e.contractId] ??= <ContractEvent>[]).add(e);
    }
    for (final c in history) {
      loans[c.id] = projectAny(
        contract: c,
        installments: (instBy[c.id] ?? <Installment>[])
          ..sort((Installment a, Installment b) => a.id.compareTo(b.id)),
        transactions: (txBy[c.id] ?? <LedgerTransaction>[])
          ..sort(
            (LedgerTransaction a, LedgerTransaction b) => a.id.compareTo(b.id),
          ),
        events: (evBy[c.id] ?? <ContractEvent>[])
          ..sort((ContractEvent a, ContractEvent b) => a.id.compareTo(b.id)),
        today: today,
      );
    }
  }
  for (final p in active.values) {
    if (p.contract.borrowerId == borrowerId) loans[p.contract.id] = p;
  }

  final scoredLoans = <ScoredLoan>[];
  final outcomes = <String, PromiseOutcome>{};
  final ownPromises = <Promise>[];
  for (final MapEntry<String, ContractProjection>(:key, :value)
      in loans.entries) {
    final txs = txBy[key] ?? const <LedgerTransaction>[];
    scoredLoans.add(scoredLoanFrom(value, txs));
    final own = promisesBy[key];
    if (own == null || own.isEmpty) continue;
    ownPromises.addAll(own);
    outcomes.addAll(promiseViewFor(value, own, txs, today).outcomes);
  }
  return scoreBorrower(
    loans: scoredLoans,
    promises: scoredPromisesFrom(ownPromises, outcomes),
    today: today,
  );
}
