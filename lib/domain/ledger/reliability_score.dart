/// Borrower reliability score (Section 1 D-1 / D-2 / G-2; Section 2,
/// Architecture Decision 3). Pure and on the device; advisory only (D-4),
/// never stored.
///
/// **Window.** The 12 calendar months ending with today's month: a due or
/// a broken promise counts when its date is in `[1st of (today's month −
/// 11), today]`. Calendar-aligned (rather than a rolling 365 days) so the
/// 12 [MonthOutcome] buckets cover the window exactly and the monthly
/// counts always sum to the totals (G-2). The history streams load from
/// today − 365 days, which always covers it.
///
/// **What is a due.** One per [ScoredDue] of a [ScoredLoan]; see
/// [scoredLoanFrom]. A due with `dueDate < today` counts; a due with
/// `dueDate == today` counts only once it is cleared (an open due today is
/// not late yet); future dues never count.
///
/// **Weights.** Cleared on or before the due date = 1 (on time); cleared
/// 1–7 days after = 0.5 (late); cleared 8+ days after, or not cleared =
/// 0 (missed).
///
/// **Score.** `weighted ÷ dues × 100 − 5 × broken promises`, floored at 0,
/// rounded half up to a whole percent. Fewer than [reliabilityMinDues] dues →
/// [ReliabilityBand.newBorrower] with no percent.
library;

import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/enums.dart';
import '../models/ledger_transaction.dart';
import '../models/promise.dart';
import 'contract_projection.dart';
import 'row_settlement.dart';

/// Score bands (D-2).
enum ReliabilityBand {
  /// ≥ 90%.
  reliable,

  /// 70–89%.
  fair,

  /// < 70%.
  risky,

  /// Fewer than 3 dues counted: no percentage.
  newBorrower,
}

/// Fewer dues than this → [ReliabilityBand.newBorrower].
const int reliabilityMinDues = 3;

/// Days late that still score 0.5.
const int reliabilityLateDays = 7;

/// Points taken off per broken promise in the window.
const int reliabilityBrokenPenalty = 5;

/// One due of a loan: an upfront installment row or an interest period.
final class ScoredDue {
  const ScoredDue({required this.dueDate, required this.due, this.clearedOn});

  final CivilDate dueDate;

  /// Effective due (informational; already filtered by [scoredLoanFrom]).
  final Money due;

  /// When the due was first fully covered (payment, waiver, rollover
  /// settlement, or for interest periods a waive / capitalise / defer
  /// event); `null` while open.
  final CivilDate? clearedOn;
}

/// The minimal per-loan input of [scoreBorrower].
final class ScoredLoan {
  const ScoredLoan({
    required this.contractId,
    required this.kind,
    required this.dues,
  });

  final String contractId;
  final ContractKind kind;
  final List<ScoredDue> dues;
}

/// The minimal per-promise input of [scoreBorrower]: only
/// [PromiseOutcome.broken] promises affect the score, dated by
/// [promisedOn] (the day the borrower failed to pay).
final class ScoredPromise {
  const ScoredPromise({required this.promisedOn, required this.outcome});

  final CivilDate promisedOn;
  final PromiseOutcome outcome;
}

/// One calendar month of the G-2 chart.
final class MonthOutcome {
  const MonthOutcome({
    required this.month,
    required this.onTime,
    required this.late,
    required this.missed,
    required this.brokenPromises,
  });

  /// `'yyyy-MM'`.
  final String month;
  final int onTime;
  final int late;
  final int missed;
  final int brokenPromises;

  int get dues => onTime + late + missed;
}

/// Result of [scoreBorrower].
final class ReliabilityScore {
  const ReliabilityScore({
    required this.percent,
    required this.band,
    required this.onTime,
    required this.late,
    required this.missed,
    required this.brokenPromises,
    required this.monthly,
  });

  /// 0–100; `null` for [ReliabilityBand.newBorrower].
  final int? percent;
  final ReliabilityBand band;
  final int onTime;
  final int late;
  final int missed;
  final int brokenPromises;

  /// The 12 months of the window, oldest first; sums equal the totals.
  final List<MonthOutcome> monthly;

  int get duesCounted => onTime + late + missed;
}

/// Builds a [ScoredLoan] from a projection (from `projectAny`, with the
/// same `today`) and the contract's transactions.
///
/// - **Upfront:** one due per stored row with an effective due > 0.
///   Rescheduled-away rows (their amount moved to a rescheduled row, which
///   is counted instead) and computed auto-extension rows (the shortfall of
///   a row already scored as late / missed) are excluded so a miss is not
///   counted twice. The clearing date comes from [rowSettlements]
///   (waivers count as paid; reversals un-clear).
/// - **Interest:** one due per period whose interest + principal part was
///   > 0, i.e. effective due > 0, or cleared by a waive / capitalise /
///   defer event (which leaves the row's due at 0). Cleared on
///   [ProjectedRow.clearedOn].
/// - **Cancelled** loans contribute no dues (entered by mistake).
ScoredLoan scoredLoanFrom(
  ContractProjection projection,
  Iterable<LedgerTransaction> transactions,
) {
  final contract = projection.contract;
  final dues = <ScoredDue>[];
  if (contract.status != ContractStatus.cancelled) {
    if (projection.interest != null) {
      for (final row in projection.rows) {
        if (row.due.isPositive || row.clearedOn != null) {
          dues.add(
            ScoredDue(
              dueDate: row.dueDate,
              due: row.due,
              clearedOn: row.clearedOn,
            ),
          );
        }
      }
    } else {
      final settled = rowSettlements(projection, transactions);
      for (final row in projection.rows) {
        if (row.isExtension || row.isRescheduledAway) continue;
        dues.add(
          ScoredDue(
            dueDate: row.dueDate,
            due: row.due,
            clearedOn: settled[row.installmentId]?.clearedOn,
          ),
        );
      }
    }
  }
  return ScoredLoan(contractId: contract.id, kind: contract.kind, dues: dues);
}

/// [ScoredPromise]s from promise docs and their derived outcomes (the
/// union of each contract's `PromiseView.outcomes`). Withdrawal docs,
/// promises without a date and promises with no outcome are skipped.
List<ScoredPromise> scoredPromisesFrom(
  Iterable<Promise> promises,
  Map<String, PromiseOutcome> outcomes,
) => <ScoredPromise>[
  for (final p in promises)
    if (!p.isWithdrawal && p.promisedOn != null && outcomes[p.id] != null)
      ScoredPromise(promisedOn: p.promisedOn!, outcome: outcomes[p.id]!),
];

/// First day of the score window for [today] (see the library docs).
CivilDate reliabilityWindowStart(CivilDate today) =>
    CivilDate(today.year, today.month, 1).addMonthsClamped(-11);

/// Scores one borrower in one company (D-1, D-2, G-2).
ReliabilityScore scoreBorrower({
  required List<ScoredLoan> loans,
  required List<ScoredPromise> promises,
  required CivilDate today,
}) {
  final start = reliabilityWindowStart(today);
  // Per month: [onTime, late, missed, broken].
  final buckets = List<List<int>>.generate(12, (_) => <int>[0, 0, 0, 0]);
  int bucketOf(CivilDate d) =>
      (d.year - start.year) * 12 + (d.month - start.month);
  bool inWindow(CivilDate d) => !d.isBefore(start) && !d.isAfter(today);

  for (final loan in loans) {
    for (final due in loan.dues) {
      final cleared = due.clearedOn;
      if (!inWindow(due.dueDate)) continue;
      // An open due today is not late yet.
      if (due.dueDate == today && cleared == null) continue;
      final int outcome;
      if (cleared == null) {
        outcome = 2;
      } else {
        final daysLate = due.dueDate.daysBetween(cleared);
        outcome = daysLate <= 0
            ? 0
            : daysLate <= reliabilityLateDays
            ? 1
            : 2;
      }
      buckets[bucketOf(due.dueDate)][outcome]++;
    }
  }
  for (final p in promises) {
    if (p.outcome == PromiseOutcome.broken && inWindow(p.promisedOn)) {
      buckets[bucketOf(p.promisedOn)][3]++;
    }
  }

  var onTime = 0;
  var late = 0;
  var missed = 0;
  var broken = 0;
  final monthly = <MonthOutcome>[];
  for (var i = 0; i < 12; i++) {
    final m = start.addMonthsClamped(i);
    final b = buckets[i];
    onTime += b[0];
    late += b[1];
    missed += b[2];
    broken += b[3];
    monthly.add(
      MonthOutcome(
        month:
            '${m.year.toString().padLeft(4, '0')}-'
            '${m.month.toString().padLeft(2, '0')}',
        onTime: b[0],
        late: b[1],
        missed: b[2],
        brokenPromises: b[3],
      ),
    );
  }

  final dues = onTime + late + missed;
  int? percent;
  final ReliabilityBand band;
  if (dues < reliabilityMinDues) {
    band = ReliabilityBand.newBorrower;
  } else {
    // Exact integer maths in half points: score = n / d.
    final n =
        (2 * onTime + late) * 100 -
        2 * reliabilityBrokenPenalty * broken * dues;
    final d = 2 * dues;
    final p = n <= 0 ? 0 : (2 * n + d) ~/ (2 * d); // round half up
    percent = p;
    band = p >= 90
        ? ReliabilityBand.reliable
        : p >= 70
        ? ReliabilityBand.fair
        : ReliabilityBand.risky;
  }
  return ReliabilityScore(
    percent: percent,
    band: band,
    onTime: onTime,
    late: late,
    missed: missed,
    brokenPromises: broken,
    monthly: monthly,
  );
}
