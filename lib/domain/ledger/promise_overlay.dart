import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/enums.dart';
import '../models/ledger_transaction.dart';
import '../models/promise.dart';
import 'contract_projection.dart';

/// Promise-to-pay overlay on a [ContractProjection] (Section 2,
/// Architecture Decision 1). Pure: neither ledger engine changes; this only
/// re-labels the overdue (and due-today) amounts an open promise covers as
/// "Promised". Every overdue consumer reads [PromiseView.effectiveOverdue]
/// instead of [ContractProjection.overdueAmount].
final class PromiseView {
  const PromiseView({
    required this.open,
    required this.held,
    required this.heldOverdue,
    required this.heldRowKeys,
    required this.heldByRow,
    required this.effectiveOverdue,
    required this.outcomes,
    required this.collectedAgainst,
  });

  /// The one open promise, if any.
  final Promise? open;

  /// Amount shown as Promised instead of Overdue / due today. Zero when no
  /// promise is open.
  final Money held;

  /// The part of [held] that came out of the overdue amount (the rest is
  /// due-today money).
  final Money heldOverdue;

  /// [promiseRowKey] of the overdue (then due-today) open rows that [held]
  /// covers, oldest first. A row only partly covered is included; its
  /// covered part is in [heldByRow].
  final List<String> heldRowKeys;

  /// Held part per row key (same keys as [heldRowKeys]).
  final Map<String, Money> heldByRow;

  /// `overdueAmount − heldOverdue`, never negative.
  final Money effectiveOverdue;

  /// Derived outcome per promise id (promise docs only, not withdrawals).
  final Map<String, PromiseOutcome> outcomes;

  /// Net cash collected in each promise's window [recordedOnDate,
  /// promisedOn], per promise id.
  final Map<String, Money> collectedAgainst;

  bool get hasEffectiveOverdue => effectiveOverdue.isPositive;
  bool get hasOpen => open != null;

  /// Whether an open promise covers some money (overdue or due today).
  bool get isHolding => held.isPositive;

  /// The part of [row] the open promise covers (zero when none).
  Money heldOn(ProjectedRow row) => heldByRow[promiseRowKey(row)] ?? Money.zero;

  /// The part of [row] still shown at its own status (overdue / due
  /// today) after the hold: `remaining − heldOn(row)`, never negative.
  Money uncoveredOn(ProjectedRow row) =>
      Money.max(row.remaining - heldOn(row), Money.zero);

  /// Whether the open promise covers all of [row]'s unpaid money.
  bool fullyHolds(ProjectedRow row) =>
      heldOn(row).isPositive && !uncoveredOn(row).isPositive;
}

/// Overdue rows of [p] still overdue after [view]'s hold (some uncovered
/// money left), oldest first. With no view these are the projection's
/// open overdue rows.
List<ProjectedRow> effectiveOverdueRows(
  ContractProjection p,
  PromiseView? view,
) => <ProjectedRow>[
  for (final r in _openRowsOldestFirst(p, RowStatus.overdue))
    if (view == null || view.uncoveredOn(r).isPositive) r,
];

/// Number of overdue rows after the hold. Without a holding view it is
/// exactly [ContractProjection.overdueCount] (F-4).
int effectiveOverdueCount(ContractProjection p, PromiseView? view) =>
    view == null || !view.isHolding
    ? p.overdueCount
    : effectiveOverdueRows(p, view).length;

/// Highest days overdue after the hold. Without a holding view it is
/// exactly [ContractProjection.maxDaysOverdue] (F-4).
int effectiveMaxDaysOverdue(ContractProjection p, PromiseView? view) {
  if (view == null || !view.isHolding) return p.maxDaysOverdue;
  var max = 0;
  for (final r in effectiveOverdueRows(p, view)) {
    if (r.daysOverdue > max) max = r.daysOverdue;
  }
  return max;
}

/// Stable key of a projected row: its installment id, else `seq@dueDate`
/// (interest-loan periods and extension rows have no installment id).
String promiseRowKey(ProjectedRow row) =>
    row.installmentId ?? '${row.seq}@${row.dueDate}';

/// The most a new promise may cover (B-1): the overdue amount plus what is
/// still open on rows due today. The promise form defaults to it and
/// `PromiseRepository.record` caps the amount with it.
Money promisableAmount(ContractProjection p) =>
    p.overdueAmount +
    Money.sum(
      _openRowsOldestFirst(
        p,
        RowStatus.dueToday,
      ).map((ProjectedRow r) => r.remaining),
    );

/// Derives every promise's outcome and the open promise's held amount for
/// one contract.
///
/// - **withdrawn** if a withdrawal doc names it;
/// - else **kept** once net cash (payments minus payment reversals, as in
///   `portfolio_metrics` `_cashDelta`) with `paidOn` in [recordedOnDate,
///   promisedOn] reaches the amount, even before the promised date. A
///   reversal is dated by the payment it reverses (live reversals carry
///   the day they are recorded), so undoing a window payment un-keeps the
///   promise;
/// - else **open** while `today ≤ promisedOn`;
/// - else **broken**.
///
/// **At most one open promise.** If two are open (an offline race), the
/// newest by (recordedOnDate, effectiveRecordedAt, id) stays open and the
/// older ones are treated as superseded, i.e. [PromiseOutcome.withdrawn].
///
/// Docs and transactions of other contracts are ignored.
PromiseView promiseViewFor(
  ContractProjection p,
  List<Promise> promisesOfContract,
  List<LedgerTransaction> txs,
  CivilDate today,
) {
  final derived = promiseOutcomesFor(
    p.contract.id,
    promisesOfContract,
    txs,
    today,
  );
  final open = derived.open;

  if (open == null) {
    return PromiseView(
      open: null,
      held: Money.zero,
      heldOverdue: Money.zero,
      heldRowKeys: const <String>[],
      heldByRow: const <String, Money>{},
      effectiveOverdue: p.overdueAmount,
      outcomes: derived.outcomes,
      collectedAgainst: derived.collectedAgainst,
    );
  }

  final overdueRows = _openRowsOldestFirst(p, RowStatus.overdue);
  final todayRows = _openRowsOldestFirst(p, RowStatus.dueToday);
  final overdueCap = p.overdueAmount;
  final todayOpen = Money.sum(todayRows.map((ProjectedRow r) => r.remaining));
  // promised > 0: otherwise the promise would be kept, not open.
  final promised =
      (open.amount ?? Money.zero) - derived.collectedAgainst[open.id]!;
  final held = Money.min(promised, overdueCap + todayOpen);
  final heldOverdue = Money.min(held, overdueCap);

  final byRow = <String, Money>{};
  void take(List<ProjectedRow> rows, Money budget) {
    var left = budget;
    for (final r in rows) {
      if (!left.isPositive) break;
      final part = Money.min(left, r.remaining);
      byRow[promiseRowKey(r)] = part;
      left -= part;
    }
  }

  take(overdueRows, heldOverdue);
  take(todayRows, held - heldOverdue);

  return PromiseView(
    open: open,
    held: held,
    heldOverdue: heldOverdue,
    heldRowKeys: List<String>.unmodifiable(byRow.keys),
    heldByRow: Map<String, Money>.unmodifiable(byRow),
    effectiveOverdue: Money.max(p.overdueAmount - heldOverdue, Money.zero),
    outcomes: derived.outcomes,
    collectedAgainst: derived.collectedAgainst,
  );
}

/// The outcome of every promise of one contract, the cash collected in each
/// promise's window and the one open promise (rules on [promiseViewFor]).
/// Needs no projection, so a report can derive outcomes for loans it does
/// not project; [promiseViewFor] reads the same result.
final class PromiseOutcomes {
  const PromiseOutcomes({
    required this.open,
    required this.outcomes,
    required this.collectedAgainst,
  });

  /// The newest open promise, if any.
  final Promise? open;

  /// Derived outcome per promise id (promise docs only).
  final Map<String, PromiseOutcome> outcomes;

  /// Net cash collected in each promise's window, per promise id.
  final Map<String, Money> collectedAgainst;
}

/// Derives [PromiseOutcomes] of contract [contractId] as of [today] (the
/// rules of [promiseViewFor]). Docs and transactions of other contracts are
/// ignored.
PromiseOutcomes promiseOutcomesFor(
  String contractId,
  List<Promise> promisesOfContract,
  List<LedgerTransaction> txs,
  CivilDate today,
) {
  final own = promisesOfContract
      .where((Promise x) => x.contractId == contractId)
      .toList(growable: false);
  final withdrawnIds = <String>{
    for (final x in own)
      if (x.isWithdrawal && x.withdrawsId != null) x.withdrawsId!,
  };

  final ownTxs = txs
      .where((LedgerTransaction t) => t.contractId == contractId)
      .toList(growable: false);
  final typeById = <String, TxType>{for (final t in ownTxs) t.id: t.type};
  final dateById = <String, CivilDate>{for (final t in ownTxs) t.id: t.paidOn};

  final outcomes = <String, PromiseOutcome>{};
  final collected = <String, Money>{};
  final openCandidates = <Promise>[];
  for (final x in own) {
    if (x.isWithdrawal) continue;
    final amount = x.amount ?? Money.zero;
    final until = x.promisedOn ?? x.recordedOnDate;
    var cash = 0;
    for (final t in ownTxs) {
      // A reversal counts on its original payment's date: undoing a
      // window payment un-keeps the promise whenever it is recorded.
      final on = dateById[t.reversesTxId] ?? t.paidOn;
      if (on.isBefore(x.recordedOnDate) || on.isAfter(until)) {
        continue;
      }
      cash += _cashDelta(t, typeById);
    }
    final got = Money(cash);
    collected[x.id] = got;
    if (withdrawnIds.contains(x.id)) {
      outcomes[x.id] = PromiseOutcome.withdrawn;
    } else if (got >= amount) {
      outcomes[x.id] = PromiseOutcome.kept;
    } else if (!today.isAfter(until)) {
      outcomes[x.id] = PromiseOutcome.open;
      openCandidates.add(x);
    } else {
      outcomes[x.id] = PromiseOutcome.broken;
    }
  }

  Promise? open;
  if (openCandidates.isNotEmpty) {
    openCandidates.sort(_compareNewestFirst);
    open = openCandidates.first;
    for (final older in openCandidates.skip(1)) {
      outcomes[older.id] = PromiseOutcome.withdrawn;
    }
  }

  return PromiseOutcomes(
    open: open,
    outcomes: Map<String, PromiseOutcome>.unmodifiable(outcomes),
    collectedAgainst: Map<String, Money>.unmodifiable(collected),
  );
}

List<ProjectedRow> _openRowsOldestFirst(
  ContractProjection p,
  RowStatus status,
) {
  final rows = p.rows
      .where((ProjectedRow r) => r.status == status && r.remaining.isPositive)
      .toList();
  rows.sort((ProjectedRow a, ProjectedRow b) {
    final byDate = a.dueDate.compareTo(b.dueDate);
    return byDate != 0 ? byDate : a.seq.compareTo(b.seq);
  });
  return rows;
}

/// Newest first by (recordedOnDate, effectiveRecordedAt, id).
int _compareNewestFirst(Promise a, Promise b) {
  final byDate = b.recordedOnDate.compareTo(a.recordedOnDate);
  if (byDate != 0) return byDate;
  final byTime = b.effectiveRecordedAt.compareTo(a.effectiveRecordedAt);
  if (byTime != 0) return byTime;
  return b.id.compareTo(a.id);
}

/// Cash moved by [tx] (mirrors `portfolio_metrics` `_cashDelta`): payments
/// count, reversals of payments subtract, everything else is not cash.
int _cashDelta(LedgerTransaction tx, Map<String, TxType> typeById) {
  switch (tx.type) {
    case TxType.payment:
      return tx.amount.paise;
    case TxType.reversal:
      final original = tx.reversesTxId == null
          ? null
          : typeById[tx.reversesTxId];
      if (original != null && original != TxType.payment) return 0;
      // Unknown original with no mode: a waiver reversal (payments always
      // carry a mode and reversals copy it). Not cash.
      if (original == null && tx.mode == null) return 0;
      return -tx.amount.paise;
    case TxType.disbursement:
    case TxType.rolloverSettlement:
    case TxType.reschedule:
    case TxType.waiver:
      return 0;
  }
}
