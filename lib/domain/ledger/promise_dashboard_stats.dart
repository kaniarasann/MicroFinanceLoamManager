import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/contract.dart';
import '../models/ledger_transaction.dart';
import '../models/promise.dart';
import 'contract_projection.dart';
import 'promise_overlay.dart';

/// One open promise due today, for the card's "Due today" list.
final class DueTodayPromise {
  const DueTodayPromise({
    required this.promiseId,
    required this.contractId,
    required this.borrowerName,
    required this.loanNo,
    required this.remaining,
    this.reasonCode,
    this.reasonText,
  });

  final String promiseId;
  final String contractId;
  final String borrowerName;
  final int loanNo;

  /// Promised amount − collected against it (positive).
  final Money remaining;
  final PromiseReason? reasonCode;
  final String? reasonText;
}

/// Figures of the dashboard Promises card (G-4). Pure: built by
/// [promiseDashboardStats] from the same overlay ([promiseViewFor]) every
/// other promise consumer reads, so the card never disagrees with the loan
/// detail, the overdue tracker or the timeline.
final class PromiseDashboardStats {
  const PromiseDashboardStats({
    required this.monthStart,
    required this.dueToday,
    required this.kept,
    required this.broken,
    required this.withdrawn,
    required this.recordedThisMonth,
    required this.promisedThisMonth,
    required this.collectedThisMonth,
  });

  /// First day of today's IST calendar month.
  final CivilDate monthStart;

  /// Open promises whose promised date is today (active loans only), by
  /// loan number.
  final List<DueTodayPromise> dueToday;

  /// Number of [dueToday] promises.
  int get dueTodayCount => dueToday.length;

  /// Σ remaining of [dueToday].
  Money get dueTodayAmount =>
      Money.sum(dueToday.map((DueTodayPromise p) => p.remaining));

  /// Their loans, by loan number (for navigation).
  List<String> get dueTodayContractIds => <String>[
    for (final p in dueToday) p.contractId,
  ];

  /// Promises kept this month: the first day the window cash reached the
  /// amount falls in the month.
  final int kept;

  /// Promises broken this month: the day after the promised date falls in
  /// the month.
  final int broken;

  /// Promises withdrawn this month (by a withdrawal doc dated in the
  /// month). Informational only: never part of the kept / broken %.
  final int withdrawn;

  /// Promises recorded this month, withdrawn ones excluded.
  final int recordedThisMonth;

  /// Σ amount of the [recordedThisMonth] promises.
  final Money promisedThisMonth;

  /// Σ cash collected against the [recordedThisMonth] promises, each
  /// capped at its promised amount (so it never exceeds
  /// [promisedThisMonth]).
  final Money collectedThisMonth;

  /// Kept + broken: the base of the percentages.
  int get resolved => kept + broken;

  /// Whole % of [resolved] kept (half up); null when nothing resolved.
  int? get keptPercent =>
      resolved == 0 ? null : (kept * 200 + resolved) ~/ (resolved * 2);

  /// `100 − keptPercent`, so the two always add up to 100.
  int? get brokenPercent {
    final k = keptPercent;
    return k == null ? null : 100 - k;
  }

  /// [collectedThisMonth] as basis points of [promisedThisMonth] (0 when
  /// nothing was promised).
  int get collectedBps => promisedThisMonth.isPositive
      ? collectedThisMonth.paise * 10000 ~/ promisedThisMonth.paise
      : 0;

  /// Anything to show for this month (resolved, withdrawn or recorded).
  bool get hasMonthActivity =>
      resolved > 0 || withdrawn > 0 || recordedThisMonth > 0;

  /// Nothing due today and nothing this month (the card's empty state).
  bool get isEmpty => dueTodayCount == 0 && !hasMonthActivity;
}

/// Builds the Promises card figures for [today]'s IST calendar month.
///
/// - [projections]: the active loans' projections
///   (`activeProjectionsProvider`); [views]: their overlays
///   (`activePromiseViewsProvider`), used as they are. A missing view is
///   computed with [promiseViewFor].
/// - [historyContracts]: the closed and rolled-over loans. Their promises
///   still count: their outcomes come from [promiseViewFor] on a settled
///   stand-in projection (outcomes depend only on the promise docs and the
///   loan's transactions, never on the schedule).
/// - Promises of any other loan (cancelled, or not loaded) are ignored.
/// - [txs]: the dashboard transactions (active, plus the 12-month history
///   window, which covers every promise window that can resolve this
///   month).
PromiseDashboardStats promiseDashboardStats({
  required List<Promise> promises,
  required Map<String, ContractProjection> projections,
  Map<String, PromiseView> views = const <String, PromiseView>{},
  required Iterable<Contract> historyContracts,
  required List<LedgerTransaction> txs,
  required CivilDate today,
}) {
  final monthStart = CivilDate(today.year, today.month, 1);
  bool inMonth(CivilDate x) =>
      x.year == monthStart.year && x.month == monthStart.month;

  // An active projection wins over a history doc caught mid-close.
  final loans = <String, ContractProjection>{
    for (final c in historyContracts) c.id: _settledShell(c, today),
    ...projections,
  };
  final byContract = <String, List<Promise>>{};
  for (final x in promises) {
    if (loans.containsKey(x.contractId)) {
      (byContract[x.contractId] ??= <Promise>[]).add(x);
    }
  }
  final txBy = <String, List<LedgerTransaction>>{};
  for (final t in txs) {
    (txBy[t.contractId] ??= <LedgerTransaction>[]).add(t);
  }

  final due = <DueTodayPromise>[];
  var kept = 0;
  var broken = 0;
  var withdrawn = 0;
  var recorded = 0;
  var promised = Money.zero;
  var collected = Money.zero;

  for (final MapEntry<String, List<Promise>>(key: id, value: own)
      in byContract.entries) {
    final ownTxs = txBy[id] ?? const <LedgerTransaction>[];
    final projection = loans[id]!;
    final isActive = projections.containsKey(id);
    final view =
        (isActive ? views[id] : null) ??
        promiseViewFor(projection, own, ownTxs, today);
    final withdrawnOn = <String, CivilDate>{
      for (final w in own)
        if (w.isWithdrawal && w.withdrawsId != null)
          w.withdrawsId!: w.recordedOnDate,
    };

    final open = view.open;
    if (isActive && open != null && open.promisedOn == today) {
      due.add(
        DueTodayPromise(
          promiseId: open.id,
          contractId: id,
          borrowerName: projection.contract.borrowerName,
          loanNo: projection.contract.loanNo,
          // Open means an amount with collected < amount (a promise
          // without an amount is kept at once), so this is positive.
          remaining: open.amount! - view.collectedAgainst[open.id]!,
          reasonCode: open.reasonCode,
          reasonText: open.reasonText,
        ),
      );
    }

    for (final x in own) {
      final outcome = view.outcomes[x.id];
      if (outcome == null) continue; // a withdrawal doc
      final amount = x.amount ?? Money.zero;
      switch (outcome) {
        case PromiseOutcome.kept:
          if (inMonth(_keptOn(x, ownTxs, today, projection))) kept++;
        case PromiseOutcome.broken:
          if (inMonth(_until(x).addDays(1))) broken++;
        case PromiseOutcome.withdrawn:
          final on = withdrawnOn[x.id];
          if (on != null && inMonth(on)) withdrawn++;
        case PromiseOutcome.open:
          break;
      }
      if (outcome != PromiseOutcome.withdrawn && inMonth(x.recordedOnDate)) {
        recorded++;
        promised += amount;
        collected += Money.min(view.collectedAgainst[x.id]!, amount);
      }
    }
  }

  due.sort(
    (DueTodayPromise a, DueTodayPromise b) => a.loanNo.compareTo(b.loanNo),
  );

  return PromiseDashboardStats(
    monthStart: monthStart,
    dueToday: List<DueTodayPromise>.unmodifiable(due),
    kept: kept,
    broken: broken,
    withdrawn: withdrawn,
    recordedThisMonth: recorded,
    promisedThisMonth: promised,
    collectedThisMonth: collected,
  );
}

/// Last day of the promise's payment window (as the overlay reads it).
CivilDate _until(Promise x) => x.promisedOn ?? x.recordedOnDate;

/// The day a kept promise was kept: the first day of its window by which
/// the overlay already calls it kept (the same cash rule, with the window
/// cut at that day). The promised date when only the full window does.
CivilDate _keptOn(
  Promise x,
  List<LedgerTransaction> txs,
  CivilDate today,
  ContractProjection projection,
) {
  final until = _until(x);
  var day = x.recordedOnDate;
  while (day.isBefore(until)) {
    final probe = promiseViewFor(
      projection,
      <Promise>[x.copyWith(promisedOn: day)],
      txs,
      today,
    );
    if (probe.outcomes[x.id] == PromiseOutcome.kept) return day;
    day = day.addDays(1);
  }
  return until;
}

/// A stand-in projection for a loan without an active projection (closed
/// or rolled over): no rows, nothing overdue. [promiseViewFor] reads only
/// the contract id from it to derive outcomes.
ContractProjection _settledShell(Contract contract, CivilDate today) =>
    ContractProjection(
      contract: contract,
      today: today,
      rows: const <ProjectedRow>[],
      totalPaid: Money.zero,
      totalWaived: Money.zero,
      outstanding: Money.zero,
      excess: Money.zero,
      overdueAmount: Money.zero,
      overdueCount: 0,
      maxDaysOverdue: 0,
      nextDue: null,
      maturityDate: today,
      cyclesTotal: 0,
      cyclesPaid: 0,
      clearedBps: 0,
    );
