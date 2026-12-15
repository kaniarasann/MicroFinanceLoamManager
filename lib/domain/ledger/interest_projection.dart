/// Interest-loan engine (Section 2 addendum 2026-12-03 (b), §3): a pure,
/// deterministic replay of an interest-per-period loan's transactions and
/// owner events into periods, splits and totals. Nothing it derives is
/// stored.
library;

import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../activity/activity_builder.dart' show activityRatePercent;
import '../models/contract.dart';
import '../models/contract_event.dart';
import '../models/enums.dart';
import '../models/ledger_transaction.dart';
import '../reports/report_range.dart' show istCivilDateOf;
import 'contract_projection.dart';
import 'schedule_generator.dart';
import 'upfront.dart' show bpsScale;

/// The period anchors of interest loan [contract]: the stored ones, with
/// the weekday and month day defaulting to the first due date's (as
/// `generateSchedule` does).
SchedulePrefs interestSchedulePrefs(Contract contract) => SchedulePrefs(
  weekday: contract.preferredWeekday ?? contract.firstDueDate.weekday,
  monthDay: contract.preferredMonthDay ?? contract.firstDueDate.day,
  monthDays: contract.scheduleMonthDays,
  everyNWeeks: contract.everyNWeeks,
);

/// d_1 of interest loan [contract]: the first period due date on or after
/// its `firstDueDate`.
CivilDate interestFirstDue(Contract contract) => firstDueOnOrAfter(
  contract.firstDueDate,
  contract.frequency,
  interestSchedulePrefs(contract),
);

/// The next [count] period due dates of [contract] strictly after [after],
/// whether or not the replay has generated those periods yet (the
/// rate-change "effective from" choices).
List<CivilDate> interestDueDatesAfter(
  Contract contract,
  CivilDate after, {
  int count = 3,
}) {
  final prefs = interestSchedulePrefs(contract);
  final out = <CivilDate>[];
  var date = interestFirstDue(contract);
  while (out.length < count) {
    if (date.isAfter(after)) out.add(date);
    date = nextDueDate(date, contract.frequency, prefs);
  }
  return out;
}

/// Due date of [contract]'s period running on [today]: the first period
/// due date on or after [today] (d_1 before the first due). That period
/// keeps its rate; a rate change starts strictly after it.
CivilDate interestCurrentPeriodDue(Contract contract, CivilDate today) {
  final prefs = interestSchedulePrefs(contract);
  var d = interestFirstDue(contract);
  while (d.isBefore(today)) {
    d = nextDueDate(d, contract.frequency, prefs);
  }
  return d;
}

/// The "effective from" choices of a rate change on [today]: the next
/// [count] period due dates after the current period
/// ([interestCurrentPeriodDue]); the first is the next period.
List<CivilDate> interestRateChangeDates(
  Contract contract,
  CivilDate today, {
  int count = 3,
}) => interestDueDatesAfter(
  contract,
  interestCurrentPeriodDue(contract, today),
  count: count,
);

/// Whether [date] is one of [contract]'s period due dates.
bool isInterestDueDate(Contract contract, CivilDate date) {
  final prefs = interestSchedulePrefs(contract);
  var d = interestFirstDue(contract);
  while (d.isBefore(date)) {
    d = nextDueDate(d, contract.frequency, prefs);
  }
  return d == date;
}

/// `round_half_up_to_rupee(rateBps × principal / 10000)`, in paise.
///
/// ₹10,000 at 200 bps → ₹200; ₹9,800 → ₹196; ₹9,825 at 2% (₹196.50) →
/// ₹197. [principalPaise] is never negative.
int interestForPeriodPaise(int rateBps, int principalPaise) {
  // rateBps × paise / 10000 is the interest in paise; / 100 more gives
  // rupees. Half up: add half a rupee (50 paise × 10000) before flooring.
  final scaled = rateBps * principalPaise;
  return (scaled + 500000) ~/ 1000000 * 100;
}

/// Derived status of one interest period. Never stored.
enum InterestPeriodStatus {
  /// Interest (and the fixed-style principal part) fully settled.
  paid,

  /// Some paid, some still unpaid, not yet past due.
  partial,

  /// Past its due date (`dueDate < today`) with unpaid interest or
  /// principal part.
  overdue,

  /// Not yet due and nothing paid.
  upcoming,

  /// The unpaid interest was forgiven (`interestWaive`).
  waived,

  /// The unpaid interest was added to principal (`interestCapitalise`).
  capitalised,

  /// The unpaid interest is payable only at closing (`interestDefer`) and
  /// some of it is still unpaid.
  deferred,
}

/// One period `k`, covering `(d_{k-1}, d_k]`.
///
/// Amounts are kept as paise and exposed as [Money] (a daily loan has 366
/// periods a year; this keeps the replay inside its benchmark).
final class InterestPeriod {
  InterestPeriod._({
    required this.seq,
    required this.dueDate,
    required int opening,
    required this.rateBps,
    required int interest,
    required int part,
    List<String>? labels,
  }) : _opening = opening,
       _interest = interest,
       _part = part,
       _labels = labels;

  /// 1-based period number.
  final int seq;

  /// `d_k`: the whole [interest] (and [principalPart]) is due on this date.
  final CivilDate dueDate;
  final int rateBps;

  int _opening;
  int _interest;
  final int _part;
  int _paidInterest = 0;
  int _paidPart = 0;

  /// The owner action applied to this period (most periods have none, so
  /// it lives in a side object).
  _Action? _action;
  List<String>? _labels;
  InterestPeriodStatus _status = InterestPeriodStatus.upcoming;
  int _daysOverdue = 0;
  CivilDate? _clearedOn;

  /// `P_k`: principal after every timeline item dated `≤ d_{k-1}`.
  Money get openingPrincipal => Money(_opening);

  /// `I_k`, whole rupees.
  Money get interest => Money(_interest);

  /// `Q_k` (fixed style); zero for open-ended loans.
  Money get principalPart => Money(_part);

  /// Regular (not deferred) interest settled by payments or waiver txs.
  Money get paidInterest => Money(_paidInterest);

  /// Part of [principalPart] settled.
  Money get paidPrincipal => Money(_paidPart);

  /// Interest forgiven by an `interestWaive` event.
  Money get interestWaived => Money(_waived);

  /// Interest moved into principal by an `interestCapitalise` event.
  Money get interestCapitalised => Money(_capitalised);

  /// Interest moved to closing by an `interestDefer` event.
  Money get interestDeferred => Money(_deferred);

  /// Part of [interestDeferred] settled (allocation step 5).
  Money get deferredPaid => Money(_paidDeferred);

  /// The owner event (waive, capitalise or defer) that applied to this
  /// period; `null` when none did. Reports date the action by it.
  ContractEvent? get actionEvent => _action?.event;

  InterestPeriodStatus get status => _status;

  /// `today − dueDate` when [status] is overdue, else 0.
  int get daysOverdue => _daysOverdue;

  /// Settlement date: the date of the replay item (a payment's or waiver
  /// tx's `paidOn`, or a waive / capitalise / defer event's IST date) after
  /// which this period's regular interest + principal part (net of waived,
  /// capitalised or deferred interest) is first fully covered; `null` while
  /// any of it is unpaid.
  ///
  /// Derived from the replay order (date, clientRecordedAt, rank, id), so a
  /// back-dated payment dates the period it covers by its own `paidOn`. A
  /// reversed tx is not in the replay, so the period clears on the first
  /// non-reversed item that covers it. A capitalise / defer event clears a
  /// period only when nothing else (a fixed-style principal part) is
  /// unpaid; deferred interest paid later (step 5) does not move the date.
  /// The next period a capitalise re-prices is never settled yet (FIFO), so
  /// it clears once its re-priced due is covered. A period with nothing due
  /// (0% rate, no
  /// part) is never cleared by an item and stays `null`. Informational:
  /// changes no amount.
  CivilDate? get clearedOn => _clearedOn;

  /// "Rate 2% → 1.5%", "Interest waived", "Added to principal",
  /// "Deferred to closing".
  List<String> get eventLabels =>
      _labels == null ? const <String>[] : List<String>.unmodifiable(_labels!);

  /// Regular interest still owed (not waived, capitalised or deferred).
  Money get unpaidInterest => Money(_regularUnpaid);

  /// Principal part still owed.
  Money get unpaidPrincipalPart => Money(_partUnpaid);

  /// Deferred interest still owed.
  Money get deferredUnpaid => Money(_deferredUnpaid);

  int _actionAmount(ContractEventType type) {
    final a = _action;
    return a != null && a.type == type ? a.amount : 0;
  }

  int get _waived => _actionAmount(ContractEventType.interestWaive);
  int get _capitalised => _actionAmount(ContractEventType.interestCapitalise);
  int get _deferred => _actionAmount(ContractEventType.interestDefer);
  int get _paidDeferred => _action?.paid ?? 0;

  int get _regularUnpaid => _interest - _paidInterest - (_action?.amount ?? 0);
  int get _partUnpaid => _part - _paidPart;
  int get _deferredUnpaid => _deferred - _paidDeferred;

  /// Regular interest + principal part still owed.
  int get _openPaise => _regularUnpaid + _partUnpaid;

  @override
  String toString() =>
      'InterestPeriod(#$seq $dueDate open=$_opening i=$_interest q=$_part '
      'paidI=$_paidInterest paidQ=$_paidPart ${_status.name})';
}

/// A period action: [amount] is the regular interest it took out of the
/// period (waived, capitalised or deferred); [paid] is the deferred part
/// paid since (step 5).
final class _Action {
  _Action(this.event, this.amount) : type = event.type;

  /// The owner event that applied this action.
  final ContractEvent event;
  final ContractEventType type;
  final int amount;
  int paid = 0;
}

/// How one payment or waiver tx was split by the replay.
final class InterestAllocation {
  const InterestAllocation._({
    required this.txId,
    required this.date,
    required this.isWaiver,
    required int amount,
    required int interest,
    required int principal,
    required int deferred,
    required int excess,
    required int principalAfter,
  }) : _amount = amount,
       _interest = interest,
       _principal = principal,
       _deferred = deferred,
       _excess = excess,
       _principalAfter = principalAfter;

  final String txId;

  /// The tx's `paidOn`.
  final CivilDate date;

  /// True for an owner early-closure waiver (not cash).
  final bool isWaiver;
  final int _amount;
  final int _interest;
  final int _principal;
  final int _deferred;
  final int _excess;
  final int _principalAfter;

  Money get amount => Money(_amount);

  /// Steps 1–2: overdue and current regular interest.
  Money get interest => Money(_interest);

  /// Steps 3–4: principal parts and remaining principal.
  Money get principal => Money(_principal);

  /// Step 5: deferred interest.
  Money get deferred => Money(_deferred);

  /// Left over after step 5 (a waiver's leftover is dropped, not excess).
  Money get excess => Money(_excess);

  /// Principal outstanding right after this item.
  Money get principalAfter => Money(_principalAfter);
}

/// The next unpaid due on or after today.
final class InterestNextDue {
  const InterestNextDue({required this.date, required this.amount});

  final CivilDate date;

  /// Unpaid interest + unpaid principal part of that period.
  final Money amount;
}

/// One non-reversed `rateChange`.
final class InterestRateChange {
  const InterestRateChange({
    required this.eventId,
    required this.effectiveFrom,
    required this.rateBpsBefore,
    required this.rateBpsAfter,
    required this.recordedByName,
    required this.recordedAt,
    this.note,
  });

  final String eventId;
  final CivilDate effectiveFrom;

  /// As recorded on the event (informational).
  final int? rateBpsBefore;
  final int rateBpsAfter;
  final String recordedByName;

  /// The event's `clientRecordedAt`.
  final DateTime recordedAt;
  final String? note;
}

/// Result of [InterestProjection.previewAllocation].
final class InterestPaymentPreview {
  const InterestPaymentPreview({
    required this.interest,
    required this.principal,
    required this.deferred,
    required this.principalAfter,
    required this.refusedOver,
    required this.closesLoan,
  });

  /// Steps 1–2.
  final Money interest;

  /// Steps 3–4.
  final Money principal;

  /// Step 5.
  final Money deferred;
  final Money principalAfter;

  /// The part above the payoff (the write path refuses a payment with any).
  final Money refusedOver;

  /// True when this payment would close a loan that is open now.
  final bool closesLoan;
}

/// Everything the UI shows for one interest loan.
final class InterestProjection {
  InterestProjection._({
    required this.contract,
    required this.today,
    required this.periods,
    required this.principalOutstanding,
    required this.interestDueToDate,
    required this.overdueInterest,
    required this.overduePrincipalParts,
    required this.deferredOutstanding,
    required this.interestCollected,
    required this.principalCollected,
    required this.interestWaived,
    required this.principalWaived,
    required this.interestCapitalised,
    required this.cashCollected,
    required this.waiverTotal,
    required this.excess,
    required this.nextDue,
    required this.maxDaysOverdue,
    required this.closedOn,
    required this.projectedLastDue,
    required this.rateHistory,
    required this.allocations,
    required List<LedgerTransaction> transactions,
    required List<ContractEvent> events,
    required List<_Rate> rates,
  }) : _transactions = transactions,
       _events = events,
       _rates = rates;

  final Contract contract;
  final CivilDate today;
  final List<InterestPeriod> periods;

  /// Principal still owed (sanctioned + capitalised − repaid − waived).
  final Money principalOutstanding;

  /// Unpaid regular interest of periods due on or before today, plus all
  /// deferred interest still owed. Waived interest is excluded.
  final Money interestDueToDate;

  /// Unpaid regular interest of periods due before today.
  final Money overdueInterest;

  /// Fixed style: unpaid principal parts of periods due before today.
  final Money overduePrincipalParts;

  /// Deferred interest still owed.
  final Money deferredOutstanding;

  /// Cash allocated to interest (regular + deferred).
  final Money interestCollected;

  /// Cash allocated to principal.
  final Money principalCollected;

  /// Interest forgiven: `interestWaive` events + the interest share of
  /// waiver txs.
  final Money interestWaived;

  /// Principal share of waiver txs.
  final Money principalWaived;
  final Money interestCapitalised;

  /// Σ non-reversed payments (cash in).
  final Money cashCollected;

  /// Σ non-reversed waiver txs.
  final Money waiverTotal;

  /// Cash left over after step 5 (only from concurrent offline payments;
  /// the write path refuses it).
  final Money excess;
  final InterestNextDue? nextDue;

  /// Days since the oldest overdue period's due date (0 when none).
  final int maxDaysOverdue;

  /// Date of the item that cleared the loan; `null` while open.
  final CivilDate? closedOn;

  /// Fixed style: the projected last period if every part is paid on time;
  /// `null` for open-ended loans.
  final CivilDate? projectedLastDue;

  /// Non-reversed rate changes by (effectiveFrom, clientRecordedAt, id).
  final List<InterestRateChange> rateHistory;

  /// One entry per non-reversed payment / waiver tx, in timeline order.
  final List<InterestAllocation> allocations;

  final List<LedgerTransaction> _transactions;
  final List<ContractEvent> _events;
  final List<_Rate> _rates;

  bool get isClosed => closedOn != null;

  bool get hasOverdue =>
      overdueInterest.isPositive || overduePrincipalParts.isPositive;

  /// True when the loan was cleared on or before [date].
  bool isClosedBy(CivilDate date) =>
      closedOn != null && !closedOn!.isAfter(date);

  /// Due date of the period running on [today]
  /// ([interestCurrentPeriodDue]).
  CivilDate get currentPeriodDue => interestCurrentPeriodDue(contract, today);

  /// The first recorded rate change that starts after the current period,
  /// as (effectiveFrom, rate then); `null` when none differs from the
  /// current period's rate.
  (CivilDate, int)? get upcomingRateChange {
    final current = currentPeriodDue;
    final now = rateBpsFor(current);
    for (final r in _rates) {
      if (!r.from.isAfter(current)) continue;
      final bps = rateBpsFor(r.from);
      if (bps != now) return (r.from, bps);
    }
    return null;
  }

  /// The rate per period that applies to a period due on [dueDate].
  int rateBpsFor(CivilDate dueDate) {
    var rate = contract.interestRateBps ?? 0;
    for (final r in _rates) {
      if (r.from.isAfter(dueDate)) break;
      rate = r.bps;
    }
    return rate;
  }

  /// Splits a payment of [amount] on [date] exactly as the replay would
  /// (it is replayed with every recorded item; back-dated dates work).
  ///
  /// [InterestPaymentPreview.refusedOver] is the total excess the payment
  /// adds to the loan: its own leftover plus any later payments it pushes
  /// into excess when [date] is back-dated before them.
  InterestPaymentPreview previewAllocation(Money amount, CivilDate date) {
    final (a, replay) = _probeRun(amount.paise, date);
    final added = replay.excess - excess.paise;
    return InterestPaymentPreview(
      interest: a.interest,
      principal: a.principal,
      deferred: a.deferred,
      principalAfter: a.principalAfter,
      refusedOver: Money(added > 0 ? added : 0),
      closesLoan: closedOn == null && replay.closedOn != null,
    );
  }

  /// The replay as it stood on [date]: only payments and waivers dated on
  /// or before it (and reversals of those) count, and [date] is "today".
  /// Used for "as of the payment date" figures on a back-dated payment.
  InterestProjection asOf(CivilDate date) {
    final kept = <String>{
      for (final t in _transactions)
        if (t.type != TxType.reversal && !t.paidOn.isAfter(date)) t.id,
    };
    return projectInterestLoan(
      contract: contract,
      transactions: <LedgerTransaction>[
        for (final t in _transactions)
          if (kept.contains(t.id) ||
              (t.type == TxType.reversal && kept.contains(t.reversesTxId)))
            t,
      ],
      events: _events,
      today: date,
    );
  }

  (InterestAllocation, _Replay) _probeRun(int amount, CivilDate date) {
    final probe = _Item(
      id: _probeId,
      date: date,
      recorded: _probeTime,
      rank: 0,
      amount: amount,
    );
    final (timeline, _) = _timeline(contract, _transactions, _events);
    final items = <_Item>[...timeline, probe]..sort(_compareItems);
    final replay = _Replay(contract, _rates)..run(items);
    return (replay.probe!, replay);
  }

  /// The most the loan can take on [date] without adding excess: principal
  /// + unpaid interest of every period due up to the current one (its full
  /// interest included) + deferred interest, less whatever later recorded
  /// payments still cover when [date] is back-dated before them. Zero once
  /// closed.
  Money payoff(CivilDate date) {
    final (a, replay) = _probeRun(_unbounded, date);
    final absorbed = a.interest.paise + a.principal.paise + a.deferred.paise;
    // Later payments the unbounded probe pushed into excess.
    final pushed = replay.excess - excess.paise - a.excess.paise;
    if (pushed <= 0) return Money(absorbed);
    bool fits(int amount) =>
        _probeRun(amount, date).$2.excess - excess.paise <= 0;
    // Usual answer: the later payments keep covering what they covered.
    final guess = absorbed - pushed;
    if (guess > 0 && fits(guess) && !fits(guess + 1)) return Money(guess);
    // Interest depends on timing, so search: excess grows with the amount.
    var lo = 0;
    var hi = absorbed;
    while (lo < hi) {
      final mid = lo + (hi - lo + 1) ~/ 2;
      if (fits(mid)) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return Money(lo);
  }
}

const String _probeId = '\u{10FFFF}preview';
final DateTime _probeTime = DateTime.utc(9999);

/// Larger than any real payoff (₹1 lakh crore), small enough to stay exact.
const int _unbounded = 1 << 52;

/// Replays one interest loan ([Contract.kind] `interest`).
///
/// Inputs for other contracts are ignored. Pure: same inputs, same output.
InterestProjection projectInterestLoan({
  required Contract contract,
  required List<LedgerTransaction> transactions,
  required List<ContractEvent> events,
  required CivilDate today,
}) {
  final (items, rateEvents) = _timeline(contract, transactions, events);
  final rates = <_Rate>[
    for (final e in rateEvents) _Rate(e.effectiveFrom!, e.rateBpsAfter!),
  ];

  final replay = _Replay(contract, rates)..run(items);

  // Horizon: periods through max(today, last item date), plus the next
  // upcoming one; one more when that one is already settled in advance.
  final lastItem = items.isEmpty ? today : items.last.date;
  final horizon = lastItem.isAfter(today) ? lastItem : today;
  while (replay.principal > 0 && !replay.lastDue.isAfter(horizon)) {
    replay.generate();
  }
  if (replay.principal > 0 && replay.periods.last._openPaise == 0) {
    replay.generate();
  }

  return replay.finish(
    today: today,
    transactions: transactions,
    events: events,
    rates: rates,
    rateHistory: <InterestRateChange>[
      for (final e in rateEvents)
        InterestRateChange(
          eventId: e.id,
          effectiveFrom: e.effectiveFrom!,
          rateBpsBefore: e.rateBpsBefore,
          rateBpsAfter: e.rateBpsAfter!,
          recordedByName: e.recordedByName,
          recordedAt: e.clientRecordedAt,
          note: e.note,
        ),
    ],
  );
}

/// The sorted timeline (non-reversed payments, waivers and period actions)
/// and the non-reversed, well-formed rate changes in their order.
(List<_Item>, List<ContractEvent>) _timeline(
  Contract contract,
  List<LedgerTransaction> transactions,
  List<ContractEvent> events,
) {
  // One pass: candidate payments / waivers and the ids reversals remove.
  final candidates = <_Item>[];
  final reversedTx = <String>{};
  for (final t in transactions) {
    if (t.contractId != contract.id) continue;
    switch (t.type) {
      case TxType.payment:
      case TxType.waiver:
        candidates.add(
          _Item(
            id: t.id,
            date: t.paidOn,
            recorded: t.clientRecordedAt,
            rank: t.type == TxType.waiver ? 1 : 0,
            amount: t.amount.paise,
          ),
        );
      case TxType.reversal:
        final target = t.reversesTxId;
        if (target != null) reversedTx.add(target);
      case TxType.disbursement:
      case TxType.rolloverSettlement:
      case TxType.reschedule:
        break;
    }
  }
  final ownEvents = events
      .where((ContractEvent e) => e.contractId == contract.id)
      .toList(growable: false);
  final reversedEvents = <String>{
    for (final e in ownEvents)
      if (e.type == ContractEventType.eventReversal &&
          e.reversesEventId != null)
        e.reversesEventId!,
  };

  final items = reversedTx.isEmpty
      ? candidates
      : <_Item>[
          for (final i in candidates)
            if (!reversedTx.contains(i.id)) i,
        ];
  final rateEvents = <ContractEvent>[];
  for (final e in ownEvents) {
    if (reversedEvents.contains(e.id)) continue;
    if (e.type == ContractEventType.rateChange) {
      if (e.effectiveFrom != null && e.rateBpsAfter != null) {
        rateEvents.add(e);
      }
    } else if (e.type.isPeriodAction) {
      items.add(
        _Item(
          id: e.id,
          date: istCivilDateOf(e.clientRecordedAt),
          recorded: e.clientRecordedAt,
          rank: 2,
          event: e,
        ),
      );
    }
  }
  items.sort(_compareItems);
  rateEvents.sort((ContractEvent a, ContractEvent b) {
    final byFrom = a.effectiveFrom!.compareTo(b.effectiveFrom!);
    if (byFrom != 0) return byFrom;
    final byTime = a.clientRecordedAt.compareTo(b.clientRecordedAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return (items, rateEvents);
}

/// [ContractProjection] view of an interest loan, so the dashboard,
/// calendar, overdue tracker, notifications and borrower summary consume
/// it unchanged (§3 adapter table). Each row is one period:
/// `installmentId` / `kind` null, never an extension.
ContractProjection toContractProjection(InterestProjection ip) {
  final today = ip.today;
  final rows = <ProjectedRow>[];
  var overdueCount = 0;
  var cyclesPaid = 0;
  ProjectedRow? next;
  for (final p in ip.periods) {
    // Waived / capitalised interest leaves the row's due (it reads as paid);
    // deferred interest stays in it until paid.
    final due = p._interest - p._waived - p._capitalised + p._part;
    final paid = p._paidInterest + p._paidDeferred + p._paidPart;
    final regularOpen = p._openPaise;
    final RowStatus status;
    var days = 0;
    if (paid >= due) {
      status = RowStatus.paid;
      cyclesPaid++;
    } else if (p.dueDate.isBefore(today)) {
      if (regularOpen > 0) {
        status = RowStatus.overdue;
        days = p.dueDate.daysBetween(today);
        overdueCount++;
      } else {
        // Only deferred interest is left: owed at closing, not overdue.
        status = RowStatus.upcoming;
      }
    } else {
      status = _futureRowStatus(p.dueDate, today);
    }
    final row = ProjectedRow(
      installmentId: null,
      seq: p.seq,
      kind: null,
      dueDate: p.dueDate,
      scheduledAmount: Money(due),
      rescheduledOut: Money.zero,
      due: Money(due),
      paid: Money(paid),
      status: status,
      isPartial: paid > 0 && paid < due,
      daysOverdue: days,
      isExtension: false,
      clearedOn: p.clearedOn,
    );
    rows.add(row);
    if (next == null &&
        row.isOpen &&
        (status == RowStatus.overdue || !p.dueDate.isBefore(today))) {
      next = row;
    }
  }

  final sanctioned = ip.contract.sanctioned.paise;
  final base = sanctioned + ip.interestCapitalised.paise;
  final repaid = (ip.principalCollected + ip.principalWaived).paise;
  final cleared = base <= 0
      ? 0
      : (repaid * bpsScale ~/ base).clamp(0, bpsScale);

  final CivilDate maturity;
  final last = ip.projectedLastDue;
  if (last != null) {
    maturity = last;
  } else {
    maturity =
        ip.nextDue?.date ??
        (ip.periods.isEmpty
            ? ip.contract.firstDueDate
            : ip.periods.last.dueDate);
  }

  return ContractProjection(
    contract: ip.contract,
    today: today,
    rows: List<ProjectedRow>.unmodifiable(rows),
    totalPaid: ip.cashCollected,
    totalWaived: ip.waiverTotal,
    outstanding: ip.principalOutstanding + ip.interestDueToDate,
    excess: ip.excess,
    overdueAmount: ip.overdueInterest + ip.overduePrincipalParts,
    overdueCount: overdueCount,
    maxDaysOverdue: ip.maxDaysOverdue,
    nextDue: next,
    maturityDate: maturity,
    cyclesTotal: rows.length,
    cyclesPaid: cyclesPaid,
    clearedBps: cleared,
    interest: ip,
  );
}

RowStatus _futureRowStatus(CivilDate dueDate, CivilDate today) {
  final ahead = today.daysBetween(dueDate);
  if (ahead == 0) return RowStatus.dueToday;
  if (ahead <= upcomingWindowDays) return RowStatus.upcoming;
  return RowStatus.planned;
}

// ---------------------------------------------------------------------------
// Replay internals.

/// One timeline entry: a payment / waiver tx or a period-action event.
final class _Item {
  _Item({
    required this.id,
    required this.date,
    required DateTime recorded,
    required this.rank,
    this.amount = 0,
    this.event,
  }) : dateKey = (date.year << 9) | (date.month << 5) | date.day,
       recordedUs = recorded.microsecondsSinceEpoch;

  final String id;
  final CivilDate date;

  /// [date] as one comparable int; [recorded] in microseconds (cheap
  /// sorting: a daily loan has ~365 items a year).
  final int dateKey;
  final int recordedUs;

  /// payment 0, waiver 1 (after the cash of the same closure batch),
  /// event 2.
  final int rank;
  final int amount;
  final ContractEvent? event;

  bool get isWaiver => rank == 1;
}

/// (date, clientRecordedAt, rank, id): total and device-independent.
int _compareItems(_Item a, _Item b) {
  final byDate = a.dateKey - b.dateKey;
  if (byDate != 0) return byDate;
  final byTime = a.recordedUs.compareTo(b.recordedUs);
  if (byTime != 0) return byTime;
  final byRank = a.rank - b.rank;
  if (byRank != 0) return byRank;
  return a.id.compareTo(b.id);
}

final class _Rate {
  const _Rate(this.from, this.bps);

  final CivilDate from;
  final int bps;
}

final class _Replay {
  _Replay(this.contract, this.rates)
    : principal = contract.sanctioned.paise,
      _rate = contract.interestRateBps ?? 0,
      _ppp = contract.repaymentStyle == RepaymentStyle.fixedPrincipal
          ? contract.principalPerPeriod?.paise
          : null,
      _prefs = interestSchedulePrefs(contract) {
    // P_1 is the sanctioned amount: period 1 exists before any item.
    if (principal > 0) {
      generate();
    } else {
      closedOn = contract.disbursedOn;
    }
  }

  final Contract contract;
  final List<_Rate> rates;
  final SchedulePrefs _prefs;
  final int? _ppp;
  int _rate;
  int _ratePtr = 0;

  final List<InterestPeriod> periods = <InterestPeriod>[];
  final List<InterestPeriod> _deferred = <InterestPeriod>[];

  int principal;
  int _regularUnpaid = 0;
  int _partsUnpaid = 0;
  int _deferredUnpaid = 0;

  /// Oldest period that may still owe regular interest / a principal part.
  int _interestPtr = 0;
  int _partPtr = 0;

  /// Index of the current period c (first with d_k ≥ t), or
  /// `periods.length` when none exists.
  int _c = 0;

  CivilDate? closedOn;

  int cash = 0;
  int waiverTotal = 0;
  int interestCollected = 0;
  int principalCollected = 0;
  int interestWaived = 0;
  int principalWaived = 0;
  int capitalised = 0;
  int excess = 0;
  final List<InterestAllocation> allocations = <InterestAllocation>[];
  InterestAllocation? probe;

  CivilDate get lastDue =>
      periods.isEmpty ? contract.disbursedOn : periods.last.dueDate;

  /// Appends period k+1 with the current principal as its opening.
  void generate() {
    final date = periods.isEmpty
        ? firstDueOnOrAfter(contract.firstDueDate, contract.frequency, _prefs)
        : nextDueDate(periods.last.dueDate, contract.frequency, _prefs);
    final before = _rate;
    while (_ratePtr < rates.length && !rates[_ratePtr].from.isAfter(date)) {
      _rate = rates[_ratePtr].bps;
      _ratePtr++;
    }
    final interest = interestForPeriodPaise(_rate, principal);
    final ppp = _ppp;
    var part = 0;
    if (ppp != null) {
      // Principal not yet assigned to an earlier, still unpaid part. The
      // last period takes the remainder.
      final unscheduled = principal - _partsUnpaid;
      part = ppp < unscheduled ? ppp : unscheduled;
    }
    periods.add(
      InterestPeriod._(
        seq: periods.length + 1,
        dueDate: date,
        opening: principal,
        rateBps: _rate,
        interest: interest,
        part: part,
        labels: _rate == before
            ? null
            : <String>[
                'Rate ${activityRatePercent(before)} → '
                    '${activityRatePercent(_rate)}',
              ],
      ),
    );
    _regularUnpaid += interest;
    _partsUnpaid += part;
  }

  /// Generates periods up to the current one for [t] and moves c.
  void _ensureThrough(CivilDate t) {
    while (principal > 0 && lastDue.isBefore(t)) {
      generate();
    }
    while (_c < periods.length && periods[_c].dueDate.isBefore(t)) {
      _c++;
    }
  }

  void run(List<_Item> items) {
    for (final item in items) {
      _ensureThrough(item.date);
      final e = item.event;
      if (e == null) {
        _allocate(item);
      } else {
        _apply(e, item.date);
      }
      if (closedOn == null &&
          principal == 0 &&
          _regularUnpaid == 0 &&
          _deferredUnpaid == 0) {
        closedOn = item.date;
      }
    }
  }

  void _allocate(_Item item) {
    var left = item.amount;
    var interest = 0;
    var toPrincipal = 0;
    var toDeferred = 0;

    // 1. Overdue regular interest (d_k < t), oldest first.
    while (_interestPtr < _c && periods[_interestPtr]._regularUnpaid == 0) {
      _interestPtr++;
    }
    for (var i = _interestPtr; i < _c && left > 0; i++) {
      final p = periods[i];
      final take = _min(left, p._regularUnpaid);
      p._paidInterest += take;
      interest += take;
      left -= take;
      if (take > 0) _markCleared(p, item.date);
    }
    final current = _c < periods.length ? periods[_c] : null;
    // 2. The current period's interest.
    if (current != null) {
      final take = _min(left, current._regularUnpaid);
      current._paidInterest += take;
      interest += take;
      left -= take;
      if (take > 0) _markCleared(current, item.date);
    }
    _regularUnpaid -= interest;

    // 3. Fixed style: overdue principal parts oldest first, then Q_c.
    if (_ppp != null) {
      while (_partPtr < _c && periods[_partPtr]._partUnpaid == 0) {
        _partPtr++;
      }
      for (var i = _partPtr; i <= _c && i < periods.length && left > 0; i++) {
        final p = periods[i];
        final take = _min(left, p._partUnpaid);
        p._paidPart += take;
        toPrincipal += take;
        left -= take;
        if (take > 0) _markCleared(p, item.date);
      }
      _partsUnpaid -= toPrincipal;
    }

    // 4. Remaining principal (all parts up to c are paid when money is
    // left, and no later period exists yet).
    final rest = _min(left, principal - toPrincipal - _partsUnpaid);
    toPrincipal += rest;
    left -= rest;
    principal -= toPrincipal;

    // 5. Deferred interest, only once principal is 0, oldest first.
    if (principal == 0) {
      for (final p in _deferred) {
        final take = _min(left, p._deferredUnpaid);
        p._action!.paid += take;
        toDeferred += take;
        left -= take;
      }
      _deferredUnpaid -= toDeferred;
    }

    if (item.isWaiver) {
      waiverTotal += item.amount;
      interestWaived += interest + toDeferred;
      principalWaived += toPrincipal;
    } else {
      cash += item.amount;
      interestCollected += interest + toDeferred;
      principalCollected += toPrincipal;
      excess += left;
    }
    final allocation = InterestAllocation._(
      txId: item.id,
      date: item.date,
      isWaiver: item.isWaiver,
      amount: item.amount,
      interest: interest,
      principal: toPrincipal,
      deferred: toDeferred,
      excess: item.isWaiver ? 0 : left,
      principalAfter: principal,
    );
    if (item.id == _probeId) {
      probe = allocation;
    } else {
      allocations.add(allocation);
    }
  }

  /// The generated period due on [date] (binary search; periods are in
  /// date order).
  InterestPeriod? _periodDue(CivilDate date) {
    var lo = 0;
    var hi = periods.length - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final cmp = periods[mid].dueDate.compareTo(date);
      if (cmp == 0) return periods[mid];
      if (cmp < 0) {
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return null;
  }

  /// A period action. The first applicable action on a period wins; an
  /// action on a period that does not exist yet (or never) is ignored.
  void _apply(ContractEvent e, CivilDate on) {
    final date = e.periodDueDate;
    final p = date == null ? null : _periodDue(date);
    if (p == null || p._action != null) return;
    final unpaid = p._regularUnpaid;
    p._action = _Action(e, unpaid);
    _regularUnpaid -= unpaid;
    // The action leaves no regular interest open: the event's date settles
    // the period when its principal part (if any) is already paid.
    _markCleared(p, on);
    // Only period actions reach here (rate changes and reversals are
    // filtered out when the timeline is built).
    if (e.type == ContractEventType.interestWaive) {
      interestWaived += unpaid;
      (p._labels ??= <String>[]).add('Interest waived');
    } else if (e.type == ContractEventType.interestCapitalise) {
      capitalised += unpaid;
      principal += unpaid;
      (p._labels ??= <String>[]).add('Added to principal');
      // The next due period was generated before the owner acted (it is
      // the current one on the event's date): re-price it on its opening
      // plus the capitalised interest, so the very next due uses the new
      // principal. Later periods are generated from `principal` anyway.
      if (_c < periods.length) {
        final next = periods[_c];
        if (next.dueDate.isAfter(p.dueDate) && next._action == null) {
          next._opening += unpaid;
          final repriced = interestForPeriodPaise(next.rateBps, next._opening);
          _regularUnpaid += repriced - next._interest;
          next._interest = repriced;
          // `next` can never be settled here (so its clearedOn needs no
          // reset): payments cover p's interest before any of `next`'s.
        }
      }
    } else {
      _deferredUnpaid += unpaid;
      _deferred
        ..add(p)
        ..sort((InterestPeriod a, InterestPeriod b) => a.seq - b.seq);
      (p._labels ??= <String>[]).add('Deferred to closing');
    }
  }

  /// Dates [p]'s settlement [on] when it is now fully covered and was not
  /// already settled.
  static void _markCleared(InterestPeriod p, CivilDate on) {
    if (p._clearedOn == null && p._openPaise == 0) p._clearedOn = on;
  }

  InterestProjection finish({
    required CivilDate today,
    required List<LedgerTransaction> transactions,
    required List<ContractEvent> events,
    required List<_Rate> rates,
    required List<InterestRateChange> rateHistory,
  }) {
    var overdueInterest = 0;
    var overdueParts = 0;
    var dueToDate = 0;
    var maxDays = 0;
    InterestNextDue? next;
    for (final p in periods) {
      final open = p._openPaise;
      final past = p.dueDate.isBefore(today);
      if (open > 0 && past) {
        p._status = InterestPeriodStatus.overdue;
        final days = p._daysOverdue = p.dueDate.daysBetween(today);
        if (days > maxDays) maxDays = days;
        overdueInterest += p._regularUnpaid;
        overdueParts += p._partUnpaid;
      } else if (p._deferredUnpaid > 0) {
        p._status = InterestPeriodStatus.deferred;
      } else if (p._waived > 0) {
        p._status = InterestPeriodStatus.waived;
      } else if (p._capitalised > 0) {
        p._status = InterestPeriodStatus.capitalised;
      } else if (open == 0) {
        p._status = InterestPeriodStatus.paid;
      } else if (p._paidInterest + p._paidPart > 0) {
        p._status = InterestPeriodStatus.partial;
      }
      // Otherwise the default: upcoming.
      if (!p.dueDate.isAfter(today)) dueToDate += p._regularUnpaid;
      if (next == null && open > 0 && !past) {
        next = InterestNextDue(date: p.dueDate, amount: Money(open));
      }
    }

    CivilDate? projectedLast;
    final ppp = _ppp;
    if (ppp != null) {
      // Every part paid on time from here: ⌈unscheduled / ppp⌉ more steps.
      var date = lastDue;
      final unscheduled = principal - _partsUnpaid;
      for (var n = (unscheduled + ppp - 1) ~/ ppp; n > 0; n--) {
        date = nextDueDate(date, contract.frequency, _prefs);
      }
      projectedLast = date;
    }

    return InterestProjection._(
      contract: contract,
      today: today,
      periods: List<InterestPeriod>.unmodifiable(periods),
      principalOutstanding: Money(principal),
      interestDueToDate: Money(dueToDate + _deferredUnpaid),
      overdueInterest: Money(overdueInterest),
      overduePrincipalParts: Money(overdueParts),
      deferredOutstanding: Money(_deferredUnpaid),
      interestCollected: Money(interestCollected),
      principalCollected: Money(principalCollected),
      interestWaived: Money(interestWaived),
      principalWaived: Money(principalWaived),
      interestCapitalised: Money(capitalised),
      cashCollected: Money(cash),
      waiverTotal: Money(waiverTotal),
      excess: Money(excess),
      nextDue: next,
      maxDaysOverdue: maxDays,
      closedOn: closedOn,
      projectedLastDue: projectedLast,
      rateHistory: List<InterestRateChange>.unmodifiable(rateHistory),
      allocations: List<InterestAllocation>.unmodifiable(allocations),
      transactions: transactions,
      events: events,
      rates: rates,
    );
  }
}

int _min(int a, int b) => a < b ? a : b;
