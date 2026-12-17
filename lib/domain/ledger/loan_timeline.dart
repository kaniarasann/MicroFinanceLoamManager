/// Loan timeline (Section 1 C-1 to C-3) and its balance series (G-1).
///
/// Pure Dart. [buildLoanTimeline] merges one loan's own ledger records
/// (contract, installments, transactions, contract events, promises and
/// attachments; never `activity`, which collectors cannot read) into one
/// list of [TimelineEntry]s, newest first. Effects come from the replays:
/// interest loans from [projectInterestLoan] (allocation split,
/// `principalAfter`, period actions), upfront loans from the paid-pool walk
/// of `rowSettlements` and the installments' reschedule links. The same
/// walk emits the [BalanceSeries], so the chart and the list never
/// disagree.
library;

import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/attachment.dart';
import '../models/contract.dart';
import '../models/contract_event.dart';
import '../models/enums.dart';
import '../models/installment.dart';
import '../models/ledger_transaction.dart';
import '../models/promise.dart';
import '../reports/report_range.dart' show istCivilDateOf, istStartOfDayUtc;
import 'contract_projection.dart';
import 'interest_projection.dart';
import 'loan_name.dart';
import 'promise_overlay.dart';

/// Above this many points the balance series is down-sampled.
const int balanceSeriesMaxPoints = 120;

/// What one timeline entry records (C-1).
enum TimelineEntryKind {
  /// A loan created in the app (with its terms).
  loanCreated,

  /// An existing loan entered through onboarding (with its terms).
  loanOnboarded,

  /// This loan settled an older loan's outstanding (from loan #).
  rolloverIn,

  /// This loan was rolled over into a newer loan (to loan #).
  rolloverOut,

  /// Derived: the date the loan's balance reached zero.
  closed,
  cancelled,
  payment,
  reversal,

  /// An owner early-closure waiver transaction.
  waiver,

  /// Upfront: part of an installment moved to a new date.
  reschedule,
  promiseRecorded,

  /// Derived: dated on the day the window cash reached the amount.
  promiseKept,

  /// Derived: dated on the day after the promised date.
  promiseBroken,
  promiseWithdrawn,
  rateChange,
  interestWaived,
  interestCapitalised,
  interestDeferred,

  /// An `eventReversal` ("Undone").
  eventUndone,
  attachmentAdded,
  attachmentRemoved,

  /// The owner's latest rename (`Contract.renamedAt`); the note is the
  /// name it now shows.
  renamed,
}

/// Which marker the balance chart draws for an entry (G-1).
enum BalanceMarkerKind {
  payment,
  reversal,
  waiver,
  capitalise,
  rateChange,
  promiseRecorded,
  promiseKept,
  promiseBroken,
  rollover,
}

/// What the balance series measures.
enum BalanceMeasure {
  /// Upfront loans: the receivable (sanctioned − net paid pool).
  receivable,

  /// Interest loans: principal outstanding.
  principal,
}

/// The chart marker for an entry of [kind], or `null` for none.
BalanceMarkerKind? markerKindFor(TimelineEntryKind kind) => switch (kind) {
  TimelineEntryKind.payment => BalanceMarkerKind.payment,
  TimelineEntryKind.reversal => BalanceMarkerKind.reversal,
  TimelineEntryKind.waiver => BalanceMarkerKind.waiver,
  TimelineEntryKind.interestCapitalised => BalanceMarkerKind.capitalise,
  TimelineEntryKind.rateChange => BalanceMarkerKind.rateChange,
  TimelineEntryKind.promiseRecorded => BalanceMarkerKind.promiseRecorded,
  TimelineEntryKind.promiseKept => BalanceMarkerKind.promiseKept,
  TimelineEntryKind.promiseBroken => BalanceMarkerKind.promiseBroken,
  TimelineEntryKind.rolloverIn ||
  TimelineEntryKind.rolloverOut => BalanceMarkerKind.rollover,
  _ => null,
};

// ---------------------------------------------------------------------------
// Effects (structured; the UI formats them).
// ---------------------------------------------------------------------------

/// The effect line of an entry (C-2), as typed amounts and dates.
sealed class TimelineEffect {
  const TimelineEffect();
}

/// Created / onboarded: the loan's terms.
final class LoanTermsEffect extends TimelineEffect {
  const LoanTermsEffect({
    required this.kind,
    required this.sanctioned,
    required this.upfront,
    required this.netDisbursed,
    required this.frequency,
    required this.installmentAmount,
    required this.installmentCount,
    required this.firstDueDate,
    this.rateBps,
    this.repaymentStyle,
    this.principalPerPeriod,
    this.onboardedOn,
    this.previousRef,
  });

  factory LoanTermsEffect.of(Contract c) => LoanTermsEffect(
    kind: c.kind,
    sanctioned: c.sanctioned,
    upfront: c.upfront,
    netDisbursed: c.netDisbursed,
    frequency: c.frequency,
    installmentAmount: c.installmentAmount,
    installmentCount: c.baseInstallmentCount,
    firstDueDate: c.firstDueDate,
    rateBps: c.interestRateBps,
    repaymentStyle: c.repaymentStyle,
    principalPerPeriod: c.principalPerPeriod,
    onboardedOn: c.onboardedOn,
    previousRef: c.previousRef,
  );

  final ContractKind kind;
  final Money sanctioned;
  final Money upfront;
  final Money netDisbursed;
  final Frequency frequency;
  final Money installmentAmount;
  final int installmentCount;
  final CivilDate firstDueDate;
  final int? rateBps;
  final RepaymentStyle? repaymentStyle;
  final Money? principalPerPeriod;
  final CivilDate? onboardedOn;
  final String? previousRef;
}

/// Upfront payment / waiver / reversal: the receivable before and after,
/// and the installments this entry cleared (seq, oldest first).
final class BalanceChangeEffect extends TimelineEffect {
  const BalanceChangeEffect({
    required this.before,
    required this.after,
    this.clearedSeqs = const <int>[],
  });

  final Money before;
  final Money after;
  final List<int> clearedSeqs;
}

/// Interest loan payment / waiver: the replay's split ("Payment ₹500 ·
/// interest ₹200 · principal ₹300").
final class InterestSplitEffect extends TimelineEffect {
  const InterestSplitEffect({
    required this.isWaiver,
    required this.interest,
    required this.principal,
    required this.deferred,
    required this.excess,
    required this.principalBefore,
    required this.principalAfter,
  });

  final bool isWaiver;
  final Money interest;
  final Money principal;
  final Money deferred;
  final Money excess;
  final Money principalBefore;
  final Money principalAfter;
}

/// "Rescheduled ₹1,000 from 10 Dec to 17 Dec".
final class RescheduleEffect extends TimelineEffect {
  const RescheduleEffect({
    required this.amount,
    required this.fromDueDate,
    required this.toDueDate,
  });

  final Money amount;
  final CivilDate fromDueDate;
  final CivilDate toDueDate;
}

/// A promise and its derived outcome ("Promised ₹3,500 for 16 Dec · Not
/// at home"). Shared by the recorded / kept / broken / withdrawn entries.
final class PromiseEffect extends TimelineEffect {
  const PromiseEffect({
    required this.promiseId,
    required this.amount,
    required this.promisedOn,
    required this.reason,
    required this.reasonText,
    required this.outcome,
    required this.collected,
  });

  final String promiseId;
  final Money? amount;
  final CivilDate? promisedOn;
  final PromiseReason? reason;
  final String? reasonText;
  final PromiseOutcome? outcome;

  /// Net cash in the promise window.
  final Money? collected;
}

/// "Rate 2% → 1.5% from 4 Jan".
final class RateChangeEffect extends TimelineEffect {
  const RateChangeEffect({
    required this.rateBpsBefore,
    required this.rateBpsAfter,
    required this.effectiveFrom,
  });

  final int? rateBpsBefore;
  final int rateBpsAfter;
  final CivilDate effectiveFrom;
}

/// Waive / capitalise / defer of one period's interest. Capitalise also
/// carries the principal before and after ("Added ₹196 to principal ·
/// principal ₹9,800 → ₹9,996").
final class PeriodActionEffect extends TimelineEffect {
  const PeriodActionEffect({
    required this.periodDueDate,
    required this.amount,
    this.principalBefore,
    this.principalAfter,
  });

  final CivilDate periodDueDate;
  final Money amount;
  final Money? principalBefore;
  final Money? principalAfter;
}

/// An undo: which kind of event it cancelled.
final class UndoEffect extends TimelineEffect {
  const UndoEffect(this.undoneType);

  final ContractEventType undoneType;
}

/// Rollover in / out: the other loan and the settled outstanding.
final class RolloverEffect extends TimelineEffect {
  const RolloverEffect({
    required this.relatedContractId,
    required this.relatedLoanNo,
    required this.settled,
  });

  final String relatedContractId;
  final int relatedLoanNo;
  final Money? settled;
}

/// Attachment added / removed.
final class AttachmentEffect extends TimelineEffect {
  const AttachmentEffect({
    required this.fileName,
    required this.kind,
    this.caption,
    this.txId,
    this.removeReason,
  });

  final String fileName;
  final AttachmentKind kind;
  final String? caption;

  /// Set when the file hangs off one of the loan's transactions.
  final String? txId;
  final String? removeReason;
}

// ---------------------------------------------------------------------------
// Entries, days, series.
// ---------------------------------------------------------------------------

/// One timeline entry (C-2).
final class TimelineEntry {
  const TimelineEntry({
    required this.id,
    required this.kind,
    required this.date,
    required this.balanceAfter,
    this.recordedAt,
    this.actorName,
    this.amount,
    this.effect,
    this.linkedId,
    this.reversed = false,
    this.undone = false,
    this.affectsBalance = false,
    this.note,
    this.mode,
    this.reference,
    this.onboarding = false,
    this.openingBalance = false,
  });

  /// The source doc id (tx, event, promise, attachment), or a derived id
  /// such as `kept:{promiseId}` / `closed:{contractId}`.
  final String id;
  final TimelineEntryKind kind;

  /// The civil date the entry is grouped under (IST).
  final CivilDate date;

  /// When it was recorded (an instant; display in IST). `null` for derived
  /// entries with no recording.
  final DateTime? recordedAt;
  final String? actorName;
  final Money? amount;

  /// `null` when there is none, or a referenced doc has not synced yet.
  final TimelineEffect? effect;

  /// Reversal / undo / withdrawal / kept / broken: the original entry's
  /// id. A reversed or undone original: its correction's id. An added
  /// attachment that was removed: the removal entry's id.
  final String? linkedId;

  /// A payment / waiver / settlement that a reversal cancelled.
  final bool reversed;

  /// An owner event that an `eventReversal` cancelled.
  final bool undone;

  /// True when this entry moved the series balance.
  final bool affectsBalance;

  /// The series balance right after this entry (receivable or principal).
  final Money balanceAfter;

  /// Tx note / waiver reason, event reason or note, promise note,
  /// cancellation reason.
  final String? note;
  final PaymentMode? mode;
  final String? reference;

  /// Written by loan onboarding.
  final bool onboarding;

  /// An onboarding opening-balance payment.
  final bool openingBalance;

  BalanceMarkerKind? get marker => markerKindFor(kind);

  @override
  String toString() => 'TimelineEntry(${kind.name} $id $date)';
}

/// Entries of one civil date, newest first.
final class TimelineDay {
  const TimelineDay(this.date, this.entries);

  final CivilDate date;
  final List<TimelineEntry> entries;
}

/// Groups newest-first [entries] by date (dates descending).
List<TimelineDay> groupTimelineByDate(List<TimelineEntry> entries) {
  final days = <TimelineDay>[];
  for (final e in entries) {
    if (days.isEmpty || days.last.date != e.date) {
      days.add(TimelineDay(e.date, <TimelineEntry>[]));
    }
    days.last.entries.add(e);
  }
  return days;
}

/// One point of the balance line.
final class BalancePoint {
  const BalancePoint(this.date, this.balance, [this.entryId]);

  final CivilDate date;
  final Money balance;

  /// The entry that produced it; `null` for the closing "today" point.
  final String? entryId;

  @override
  String toString() => 'BalancePoint($date ${balance.paise} $entryId)';
}

/// A labelled chart marker, keyed by its timeline entry.
final class BalanceMarker {
  const BalanceMarker({
    required this.entryId,
    required this.kind,
    required this.date,
    required this.balance,
  });

  final String entryId;
  final BalanceMarkerKind kind;
  final CivilDate date;
  final Money balance;
}

/// The loan's balance over time (G-1), from disbursal to today or closure.
final class BalanceSeries {
  const BalanceSeries({
    required this.measure,
    required this.points,
    required this.markers,
    required this.downSampled,
  });

  final BalanceMeasure measure;

  /// Chronological. Several points may share a date.
  final List<BalancePoint> points;
  final List<BalanceMarker> markers;

  /// True when [points] were thinned (more than [balanceSeriesMaxPoints]).
  final bool downSampled;

  /// The last value: equals the loan detail's outstanding (upfront) or
  /// principal outstanding (interest).
  Money get end => points.last.balance;
}

/// A loan's timeline and balance series.
final class LoanTimeline {
  LoanTimeline({required this.entries, required this.balanceSeries})
    : _byId = <String, TimelineEntry>{for (final e in entries) e.id: e};

  /// Newest first.
  final List<TimelineEntry> entries;
  final BalanceSeries balanceSeries;
  final Map<String, TimelineEntry> _byId;

  /// [entries] grouped by date, newest date first.
  List<TimelineDay> get days => groupTimelineByDate(entries);

  /// The entry with [id] (marker tap, "See reversal →").
  TimelineEntry? entryById(String id) => _byId[id];
}

// ---------------------------------------------------------------------------
// Builder.
// ---------------------------------------------------------------------------

/// Builds [contract]'s timeline and balance series.
///
/// [projection] is the loan detail's projection (`projectAny`); for an
/// interest loan its `interest` replay is reused. [relatedContracts] (any
/// known contracts) resolve rollover loan numbers. Docs of other contracts
/// are ignored. A doc that references one not yet synced gives an entry
/// without an effect; it never throws.
LoanTimeline buildLoanTimeline({
  required Contract contract,
  required List<Installment> installments,
  required List<LedgerTransaction> transactions,
  List<ContractEvent> events = const <ContractEvent>[],
  List<Promise> promises = const <Promise>[],
  List<Attachment> attachments = const <Attachment>[],
  required ContractProjection projection,
  required CivilDate today,
  List<Contract> relatedContracts = const <Contract>[],
}) {
  final cid = contract.id;
  final isInterest = contract.isInterest;
  final txs = <String, LedgerTransaction>{
    for (final t in transactions)
      if (t.contractId == cid) t.id: t,
  }.values.toList(growable: false);
  final txById = <String, LedgerTransaction>{for (final t in txs) t.id: t};
  final ownEvents = events
      .where((ContractEvent e) => e.contractId == cid)
      .toList(growable: false);
  final eventById = <String, ContractEvent>{for (final e in ownEvents) e.id: e};
  final instById = <String, Installment>{
    for (final i in installments)
      if (i.contractId == cid) i.id: i,
  };
  final loanNoById = <String, int>{
    for (final c in relatedContracts) c.id: c.loanNo,
  };

  final drafts = <_Draft>[];

  // --- Lifecycle start ---------------------------------------------------
  LedgerTransaction? disbursement;
  for (final t in txs) {
    if (t.type == TxType.disbursement) disbursement = t;
  }
  final createdAt = disbursement?.effectiveRecordedAt ?? contract.createdAt;
  final created = _Draft(
    id: 'created:$cid',
    kind: contract.isOnboarded
        ? TimelineEntryKind.loanOnboarded
        : TimelineEntryKind.loanCreated,
    date: contract.disbursedOn,
    phase: 0,
    orderAt: createdAt,
    recordedAt: createdAt,
    actorName: disbursement?.recordedByName,
    amount: contract.sanctioned,
    note: contract.notes,
  )..effect = LoanTermsEffect.of(contract);
  drafts.add(created);

  final fromId = contract.rolledOverFromContractId;
  if (fromId != null) {
    final fromNo = loanNoById[fromId];
    drafts.add(
      _Draft(
          id: 'rolloverIn:$cid',
          kind: TimelineEntryKind.rolloverIn,
          date: contract.disbursedOn,
          phase: 0,
          rank: 1,
          orderAt: createdAt,
          recordedAt: createdAt,
          actorName: disbursement?.recordedByName,
          amount: contract.rolloverSettled,
          linkedId: fromId,
        )
        ..effect = fromNo == null
            ? null
            : RolloverEffect(
                relatedContractId: fromId,
                relatedLoanNo: fromNo,
                settled: contract.rolloverSettled,
              ),
    );
  }

  // --- Transactions ------------------------------------------------------
  final rescheduledTo = <String>{};
  for (final t in txs) {
    final kind = switch (t.type) {
      TxType.payment => TimelineEntryKind.payment,
      TxType.waiver => TimelineEntryKind.waiver,
      TxType.reversal => TimelineEntryKind.reversal,
      TxType.rolloverSettlement => TimelineEntryKind.rolloverOut,
      TxType.reschedule => TimelineEntryKind.reschedule,
      TxType.disbursement => null,
    };
    if (kind == null) continue;
    final d = _Draft(
      id: t.id,
      kind: kind,
      date: t.paidOn,
      phase: 1,
      rank: t.type == TxType.waiver ? 1 : 0,
      // The order of each engine: upfront `compareTxChronological`
      // (effective recorded time), interest replay (client time).
      orderAt: isInterest ? t.clientRecordedAt : t.effectiveRecordedAt,
      recordedAt: t.effectiveRecordedAt,
      actorName: t.recordedByName,
      amount: t.amount,
      note: t.note,
      mode: t.mode,
      reference: t.reference,
      onboarding: t.isOnboarding,
      openingBalance: t.openingBalance,
      linkedId: t.type == TxType.reversal ? t.reversesTxId : null,
    )..tx = t;
    if (t.type == TxType.rolloverSettlement) {
      final toId = t.relatedContractId;
      d.linkedId = toId;
      final toNo = toId == null ? null : loanNoById[toId];
      d.effect = toNo == null
          ? null
          : RolloverEffect(
              relatedContractId: toId!,
              relatedLoanNo: toNo,
              settled: t.amount,
            );
    } else if (t.type == TxType.reschedule) {
      final info = _RescheduleInfo.of(t.rescheduleInfo);
      if (info != null) {
        rescheduledTo.add(info.toId);
        d.amount = info.amount;
        final from = instById[info.fromId];
        d.effect = from == null
            ? null
            : RescheduleEffect(
                amount: info.amount,
                fromDueDate: from.dueDate,
                toDueDate: info.newDueDate,
              );
      } else {
        d.amount = null;
      }
    }
    drafts.add(d);
  }

  // Rescheduled installments whose audit tx has not synced (or predates
  // it): one entry from the installment itself.
  for (final inst in instById.values) {
    final fromInst = inst.rescheduledFromId;
    if (fromInst == null || rescheduledTo.contains(inst.id)) continue;
    final from = instById[fromInst];
    drafts.add(
      _Draft(
          id: 'reschedule:${inst.id}',
          kind: TimelineEntryKind.reschedule,
          date: istCivilDateOf(inst.createdAt),
          phase: 1,
          orderAt: inst.createdAt,
          recordedAt: inst.createdAt,
          amount: inst.amountDue,
        )
        ..effect = from == null
            ? null
            : RescheduleEffect(
                amount: inst.amountDue,
                fromDueDate: from.dueDate,
                toDueDate: inst.dueDate,
              ),
    );
  }

  // --- Contract events ---------------------------------------------------
  for (final e in ownEvents) {
    final kind = switch (e.type) {
      ContractEventType.rateChange => TimelineEntryKind.rateChange,
      ContractEventType.interestWaive => TimelineEntryKind.interestWaived,
      ContractEventType.interestCapitalise =>
        TimelineEntryKind.interestCapitalised,
      ContractEventType.interestDefer => TimelineEntryKind.interestDeferred,
      ContractEventType.eventReversal => TimelineEntryKind.eventUndone,
    };
    final d = _Draft(
      id: e.id,
      kind: kind,
      date: istCivilDateOf(e.clientRecordedAt),
      phase: 1,
      rank: 2,
      orderAt: e.clientRecordedAt,
      recordedAt: e.effectiveRecordedAt,
      actorName: e.recordedByName,
      note: e.reason ?? e.note,
      linkedId: e.type == ContractEventType.eventReversal
          ? e.reversesEventId
          : null,
    );
    if (e.type == ContractEventType.rateChange) {
      final after = e.rateBpsAfter;
      final from = e.effectiveFrom;
      d.effect = after == null || from == null
          ? null
          : RateChangeEffect(
              rateBpsBefore: e.rateBpsBefore,
              rateBpsAfter: after,
              effectiveFrom: from,
            );
    } else if (e.type == ContractEventType.eventReversal) {
      final original = eventById[e.reversesEventId];
      d.effect = original == null ? null : UndoEffect(original.type);
    }
    drafts.add(d);
  }

  // --- Promises ----------------------------------------------------------
  final ownPromises = promises
      .where((Promise p) => p.contractId == cid)
      .toList(growable: false);
  if (ownPromises.isNotEmpty) {
    final view = promiseViewFor(projection, ownPromises, txs, today);
    final promiseById = <String, Promise>{
      for (final p in ownPromises)
        if (!p.isWithdrawal) p.id: p,
    };
    PromiseEffect effectOf(Promise p) => PromiseEffect(
      promiseId: p.id,
      amount: p.amount,
      promisedOn: p.promisedOn,
      reason: p.reasonCode,
      reasonText: p.reasonText,
      outcome: view.outcomes[p.id],
      collected: view.collectedAgainst[p.id],
    );
    for (final p in ownPromises) {
      if (p.isWithdrawal) {
        final original = promiseById[p.withdrawsId];
        drafts.add(
          _Draft(
            id: p.id,
            kind: TimelineEntryKind.promiseWithdrawn,
            date: p.recordedOnDate,
            phase: 1,
            orderAt: p.clientRecordedAt,
            recordedAt: p.effectiveRecordedAt,
            actorName: p.recordedByName,
            amount: original?.amount,
            note: p.note,
            linkedId: p.withdrawsId,
          )..effect = original == null ? null : effectOf(original),
        );
        continue;
      }
      final effect = effectOf(p);
      drafts.add(
        _Draft(
          id: p.id,
          kind: TimelineEntryKind.promiseRecorded,
          date: p.recordedOnDate,
          phase: 1,
          orderAt: p.clientRecordedAt,
          recordedAt: p.effectiveRecordedAt,
          actorName: p.recordedByName,
          amount: p.amount,
          note: p.reasonText,
        )..effect = effect,
      );
      final outcome = view.outcomes[p.id];
      if (outcome == PromiseOutcome.kept) {
        final (on, at) = _keptOn(p, txs, txById);
        drafts.add(
          _Draft(
            id: 'kept:${p.id}',
            kind: TimelineEntryKind.promiseKept,
            date: on,
            phase: 1,
            rank: 5,
            orderAt: at,
            amount: p.amount,
            linkedId: p.id,
          )..effect = effect,
        );
      } else if (outcome == PromiseOutcome.broken) {
        final on = (p.promisedOn ?? p.recordedOnDate).addDays(1);
        drafts.add(
          _Draft(
            id: 'broken:${p.id}',
            kind: TimelineEntryKind.promiseBroken,
            date: on,
            phase: 1,
            orderAt: istStartOfDayUtc(on),
            amount: p.amount,
            linkedId: p.id,
          )..effect = effect,
        );
      }
    }
  }

  // --- Attachments -------------------------------------------------------
  for (final a in attachments) {
    final ofLoan = switch (a.parentKind) {
      AttachmentParentKind.contract => a.parentId == cid,
      AttachmentParentKind.transaction =>
        a.contractId == cid || txById.containsKey(a.parentId),
      AttachmentParentKind.borrower => false,
    };
    if (!ofLoan) continue;
    final txId = a.parentKind == AttachmentParentKind.transaction
        ? a.parentId
        : null;
    AttachmentEffect fx([String? reason]) => AttachmentEffect(
      fileName: a.fileName,
      kind: a.kind,
      caption: a.caption,
      txId: txId,
      removeReason: reason,
    );
    final added = _Draft(
      id: a.id,
      kind: TimelineEntryKind.attachmentAdded,
      date: istCivilDateOf(a.clientCreatedAt),
      phase: 1,
      orderAt: a.clientCreatedAt,
      recordedAt: a.createdAt ?? a.clientCreatedAt,
      actorName: a.createdByName,
      note: a.caption,
    )..effect = fx();
    drafts.add(added);
    if (a.removed) {
      final at = a.removedAt;
      final removedId = 'removed:${a.id}';
      added.linkedId = removedId;
      drafts.add(
        _Draft(
          id: removedId,
          kind: TimelineEntryKind.attachmentRemoved,
          date: at == null ? today : istCivilDateOf(at),
          phase: 1,
          orderAt: at ?? istStartOfDayUtc(today),
          recordedAt: at,
          actorName: a.removedByName,
          note: a.removeReason,
          linkedId: a.id,
        )..effect = fx(a.removeReason),
      );
    }
  }

  // --- Latest rename (the full history is in the activity feed) --------
  final renamedAt = contract.renamedAt;
  if (renamedAt != null) {
    drafts.add(
      _Draft(
        id: 'renamed:$cid',
        kind: TimelineEntryKind.renamed,
        date: istCivilDateOf(renamedAt),
        phase: 1,
        orderAt: renamedAt,
        recordedAt: renamedAt,
        actorName: contract.renamedByName,
        note: hasLoanName(contract)
            ? 'Now "${loanName(contract)}"'
            : 'Back to "${loanName(contract)}"',
      ),
    );
  }

  // --- Reversed / undone links ------------------------------------------
  final byId = <String, _Draft>{for (final d in drafts) d.id: d};
  for (final d in drafts) {
    final target = d.linkedId;
    if (target == null) continue;
    final original = byId[target];
    if (original == null) continue;
    if (d.kind == TimelineEntryKind.reversal) {
      original
        ..reversed = true
        ..linkedId = d.id;
    } else if (d.kind == TimelineEntryKind.eventUndone) {
      original
        ..undone = true
        ..linkedId = d.id;
    } else if (d.kind == TimelineEntryKind.promiseWithdrawn) {
      original.linkedId = d.id;
    }
  }

  drafts.sort(_compareDrafts);

  // --- Balance walk (the engines' own order) ----------------------------
  final sanctioned = contract.sanctioned.paise;
  var running = sanctioned;
  CivilDate? closedOn;
  DateTime? closedAt;
  if (isInterest) {
    final ip =
        projection.interest ??
        projectInterestLoan(
          contract: contract,
          transactions: txs,
          events: ownEvents,
          today: today,
        );
    final fx = _InterestEffects(ip, txById);
    for (final d in drafts) {
      final step = fx.steps[d.id];
      if (step != null) {
        d
          ..affectsBalance = true
          ..balanceAfter = step.$2;
      }
      d.effect ??= fx.effectFor(d.id);
    }
    // Reversed payments / undone period actions: the split they had,
    // from a replay without their correction.
    for (final d in drafts) {
      final fix = d.linkedId;
      if (d.effect != null || fix == null) continue;
      if (d.reversed && d.tx != null) {
        final alt = projectInterestLoan(
          contract: contract,
          transactions: <LedgerTransaction>[
            for (final t in txs)
              if (t.reversesTxId != d.id) t,
          ],
          events: ownEvents,
          today: today,
        );
        d.effect = _InterestEffects(alt, txById).effectFor(d.id);
      } else if (d.undone) {
        final alt = projectInterestLoan(
          contract: contract,
          transactions: txs,
          events: <ContractEvent>[
            for (final e in ownEvents)
              if (e.reversesEventId != d.id) e,
          ],
          today: today,
        );
        d.effect = _InterestEffects(alt, txById).effectFor(d.id);
      }
    }
    closedOn = ip.closedOn;
  } else {
    // The `rowSettlements` walk, keyed by the clearing entry.
    final targets = <(int, int)>[];
    var cumulative = 0;
    for (final row in projection.rows) {
      if (row.isExtension || row.isRescheduledAway) continue;
      cumulative += row.due.paise;
      if (row.status == RowStatus.paid) targets.add((row.seq, cumulative));
    }
    final clearedBy = <int, _Draft>{};
    var pool = 0;
    _Draft? closing;
    for (final d in drafts) {
      final t = d.tx;
      final delta = switch (t?.type) {
        TxType.payment ||
        TxType.waiver ||
        TxType.rolloverSettlement => t!.amount.paise,
        TxType.reversal => -t!.amount.paise,
        _ => null,
      };
      if (delta != null) {
        final before = running;
        pool += delta;
        running = sanctioned - pool > 0 ? sanctioned - pool : 0;
        d
          ..affectsBalance = true
          ..balanceBefore = before
          ..balanceAfter = Money(running);
        for (final (seq, target) in targets) {
          if (pool >= target) {
            clearedBy.putIfAbsent(seq, () => d);
          } else {
            clearedBy.remove(seq);
          }
        }
        if (running == 0 && before > 0) closing = d;
        if (running > 0) closing = null;
      }
    }
    for (final MapEntry(key: seq, value: d) in clearedBy.entries) {
      d.clearedSeqs.add(seq);
    }
    for (final d in drafts) {
      if (!d.affectsBalance || d.kind == TimelineEntryKind.rolloverOut) {
        continue;
      }
      if (d.kind == TimelineEntryKind.reversal &&
          !byId.containsKey(d.linkedId)) {
        continue;
      }
      d.effect = BalanceChangeEffect(
        before: Money(d.balanceBefore),
        after: d.balanceAfter,
        clearedSeqs: List<int>.unmodifiable(d.clearedSeqs..sort()),
      );
    }
    closedOn = closing?.date;
    closedAt = closing?.recordedAt;
  }

  // --- Lifecycle end -----------------------------------------------------
  _Draft? end;
  final endAt = contract.closedAt ?? contract.updatedAt;
  switch (contract.status) {
    case ContractStatus.cancelled:
      end = _Draft(
        id: 'cancelled:$cid',
        kind: TimelineEntryKind.cancelled,
        date: istCivilDateOf(endAt),
        phase: 2,
        orderAt: endAt,
        recordedAt: endAt,
        actorName: contract.cancelledByName,
        note: contract.cancelledReason,
      );
    case ContractStatus.rolledOver:
      for (final d in drafts) {
        if (d.kind == TimelineEntryKind.rolloverOut) end = d;
      }
      if (end == null) {
        final toId = contract.rolledOverToContractId;
        final toNo = toId == null ? null : loanNoById[toId];
        end =
            _Draft(
                id: 'rolloverOut:$cid',
                kind: TimelineEntryKind.rolloverOut,
                date: istCivilDateOf(endAt),
                phase: 2,
                orderAt: endAt,
                recordedAt: endAt,
                amount: contract.rolloverSettled,
                linkedId: toId,
              )
              ..effect = toNo == null
                  ? null
                  : RolloverEffect(
                      relatedContractId: toId!,
                      relatedLoanNo: toNo,
                      settled: contract.rolloverSettled,
                    );
      }
    case ContractStatus.active:
    case ContractStatus.closed:
      final on =
          closedOn ??
          (contract.status == ContractStatus.closed && contract.closedAt != null
              ? istCivilDateOf(contract.closedAt!)
              : null);
      if (on != null) {
        final at = contract.closedAt ?? closedAt ?? istStartOfDayUtc(on);
        end = _Draft(
          id: 'closed:$cid',
          kind: TimelineEntryKind.closed,
          date: on,
          phase: 2,
          orderAt: at,
          recordedAt: contract.closedAt,
        );
      }
  }
  if (end != null && !identical(byId[end.id], end)) {
    drafts
      ..add(end)
      ..sort(_compareDrafts);
  }

  // Every entry carries the balance right after it.
  running = sanctioned;
  for (final d in drafts) {
    if (d.affectsBalance) running = d.balanceAfter.paise;
    d.balanceAfter = Money(running);
  }

  // --- Series ------------------------------------------------------------
  final points = <BalancePoint>[
    BalancePoint(contract.disbursedOn, contract.sanctioned, created.id),
  ];
  final markers = <BalanceMarker>[];
  for (final d in drafts) {
    if (identical(d, created)) continue;
    final mk = markerKindFor(d.kind);
    if (!d.affectsBalance && mk == null) continue;
    points.add(BalancePoint(d.date, d.balanceAfter, d.id));
    if (mk != null) {
      markers.add(
        BalanceMarker(
          entryId: d.id,
          kind: mk,
          date: d.date,
          balance: d.balanceAfter,
        ),
      );
    }
  }
  final endDate = end?.date ?? today;
  if (endDate.isAfter(points.last.date)) {
    points.add(BalancePoint(endDate, Money(running)));
  }
  final sampled = _downSample(points, markers);

  final entries = <TimelineEntry>[for (final d in drafts.reversed) d.toEntry()];
  return LoanTimeline(
    entries: List<TimelineEntry>.unmodifiable(entries),
    balanceSeries: BalanceSeries(
      measure: isInterest
          ? BalanceMeasure.principal
          : BalanceMeasure.receivable,
      points: List<BalancePoint>.unmodifiable(sampled),
      markers: List<BalanceMarker>.unmodifiable(markers),
      downSampled: sampled.length < points.length,
    ),
  );
}

/// Above [balanceSeriesMaxPoints]: keeps the first and last point of each
/// day and every point of a non-payment marker. Payments are the routine
/// bulk of a long daily loan; their markers stay in the marker list.
List<BalancePoint> _downSample(
  List<BalancePoint> points,
  List<BalanceMarker> markers,
) {
  if (points.length <= balanceSeriesMaxPoints) return points;
  final pinned = <String>{
    for (final m in markers)
      if (m.kind != BalanceMarkerKind.payment) m.entryId,
  };
  final n = points.length;
  return <BalancePoint>[
    for (var i = 0; i < n; i++)
      if (i == 0 ||
          i == n - 1 ||
          points[i - 1].date != points[i].date ||
          points[i + 1].date != points[i].date ||
          pinned.contains(points[i].entryId))
        points[i],
  ];
}

/// The day (and the latest instant that day) from which [p]'s window cash
/// stays at or above its amount, counting reversals on their original's
/// date as `promiseViewFor` does. Falls back to the recorded day.
(CivilDate, DateTime) _keptOn(
  Promise p,
  List<LedgerTransaction> txs,
  Map<String, LedgerTransaction> txById,
) {
  final until = p.promisedOn ?? p.recordedOnDate;
  final byDay = <CivilDate, int>{};
  final lastAt = <CivilDate, DateTime>{};
  for (final t in txs) {
    final on = txById[t.reversesTxId]?.paidOn ?? t.paidOn;
    if (on.isBefore(p.recordedOnDate) || on.isAfter(until)) continue;
    final delta = _cashDelta(t, txById);
    if (delta == 0) continue;
    byDay[on] = (byDay[on] ?? 0) + delta;
    final at = t.clientRecordedAt;
    final prev = lastAt[on];
    if (prev == null || at.isAfter(prev)) lastAt[on] = at;
  }
  final amount = (p.amount ?? Money.zero).paise;
  final days = byDay.keys.toList()..sort();
  var cash = 0;
  CivilDate? kept;
  for (final day in days) {
    cash += byDay[day]!;
    if (cash < amount) {
      kept = null;
    } else {
      kept ??= day;
    }
  }
  return kept == null
      ? (p.recordedOnDate, p.clientRecordedAt)
      : (kept, lastAt[kept]!);
}

/// Mirrors `promise_overlay` `_cashDelta`: payments count, reversals of
/// payments subtract (an unknown original with no mode is a waiver
/// reversal), everything else is not cash.
int _cashDelta(LedgerTransaction t, Map<String, LedgerTransaction> txById) {
  if (t.type == TxType.payment) return t.amount.paise;
  if (t.type != TxType.reversal) return 0;
  final original = txById[t.reversesTxId]?.type;
  if (original != null && original != TxType.payment) return 0;
  if (original == null && t.mode == null) return 0;
  return -t.amount.paise;
}

/// `rescheduleInfo` of a reschedule audit tx, or `null` when malformed.
final class _RescheduleInfo {
  const _RescheduleInfo(this.fromId, this.toId, this.amount, this.newDueDate);

  static _RescheduleInfo? of(Map<String, dynamic>? info) {
    final from = info?['fromInstallmentId'];
    final to = info?['toInstallmentId'];
    final paise = info?['amountPaise'];
    final due = info?['newDueDate'];
    final date = due is String ? CivilDate.tryParse(due) : null;
    if (from is! String || to is! String || paise is! int || date == null) {
      return null;
    }
    return _RescheduleInfo(from, to, Money(paise), date);
  }

  final String fromId;
  final String toId;
  final Money amount;
  final CivilDate newDueDate;
}

/// An interest replay's effects by entry id, and its principal steps
/// (before, after) in replay order.
final class _InterestEffects {
  _InterestEffects(InterestProjection ip, Map<String, LedgerTransaction> txs) {
    final items = <(CivilDate, DateTime, int, String, int?)>[];
    for (final a in ip.allocations) {
      allocations[a.txId] = a;
      final t = txs[a.txId]!;
      items.add((a.date, t.clientRecordedAt, a.isWaiver ? 1 : 0, a.txId, null));
    }
    for (final p in ip.periods) {
      final e = p.actionEvent;
      if (e == null) continue;
      actions[e.id] = p;
      if (e.type == ContractEventType.interestCapitalise) {
        items.add((
          istCivilDateOf(e.clientRecordedAt),
          e.clientRecordedAt,
          2,
          e.id,
          p.interestCapitalised.paise,
        ));
      }
    }
    items.sort((a, b) {
      final byDate = a.$1.compareTo(b.$1);
      if (byDate != 0) return byDate;
      final byTime = a.$2.compareTo(b.$2);
      if (byTime != 0) return byTime;
      final byRank = a.$3 - b.$3;
      return byRank != 0 ? byRank : a.$4.compareTo(b.$4);
    });
    var principal = ip.contract.sanctioned.paise;
    for (final (_, _, _, id, added) in items) {
      final before = principal;
      principal = added == null
          ? allocations[id]!.principalAfter.paise
          : principal + added;
      steps[id] = (Money(before), Money(principal));
    }
  }

  final Map<String, InterestAllocation> allocations =
      <String, InterestAllocation>{};
  final Map<String, InterestPeriod> actions = <String, InterestPeriod>{};
  final Map<String, (Money, Money)> steps = <String, (Money, Money)>{};

  TimelineEffect? effectFor(String id) {
    final a = allocations[id];
    if (a != null) {
      final (before, after) = steps[id]!;
      return InterestSplitEffect(
        isWaiver: a.isWaiver,
        interest: a.interest,
        principal: a.principal,
        deferred: a.deferred,
        excess: a.excess,
        principalBefore: before,
        principalAfter: after,
      );
    }
    final p = actions[id];
    if (p == null) return null;
    final step = steps[id];
    return PeriodActionEffect(
      periodDueDate: p.dueDate,
      amount: switch (p.actionEvent!.type) {
        ContractEventType.interestWaive => p.interestWaived,
        ContractEventType.interestCapitalise => p.interestCapitalised,
        _ => p.interestDeferred,
      },
      principalBefore: step?.$1,
      principalAfter: step?.$2,
    );
  }
}

/// A mutable entry while the builder links and walks it.
final class _Draft {
  _Draft({
    required this.id,
    required this.kind,
    required this.date,
    required this.phase,
    required this.orderAt,
    this.rank = 0,
    this.recordedAt,
    this.actorName,
    this.amount,
    this.note,
    this.linkedId,
    this.mode,
    this.reference,
    this.onboarding = false,
    this.openingBalance = false,
  });

  final String id;
  final TimelineEntryKind kind;
  final CivilDate date;

  /// 0 = loan start, 1 = in the life of the loan, 2 = loan end (same day).
  final int phase;
  final DateTime orderAt;

  /// payment 0, waiver 1, event 2, derived kept 5 (the engines' ranks).
  final int rank;
  final DateTime? recordedAt;
  final String? actorName;
  Money? amount;
  final String? note;
  String? linkedId;
  final PaymentMode? mode;
  final String? reference;
  final bool onboarding;
  final bool openingBalance;

  LedgerTransaction? tx;
  TimelineEffect? effect;
  bool reversed = false;
  bool undone = false;
  bool affectsBalance = false;
  int balanceBefore = 0;
  Money balanceAfter = Money.zero;
  final List<int> clearedSeqs = <int>[];

  TimelineEntry toEntry() => TimelineEntry(
    id: id,
    kind: kind,
    date: date,
    recordedAt: recordedAt,
    actorName: actorName,
    amount: amount,
    effect: effect,
    linkedId: linkedId,
    reversed: reversed,
    undone: undone,
    affectsBalance: affectsBalance,
    balanceAfter: balanceAfter,
    note: note,
    mode: mode,
    reference: reference,
    onboarding: onboarding,
    openingBalance: openingBalance,
  );
}

/// Oldest first by (date, phase, instant, rank, id): for transactions
/// exactly `compareTxChronological` (upfront) or the replay's item order
/// (interest).
int _compareDrafts(_Draft a, _Draft b) {
  final byDate = a.date.compareTo(b.date);
  if (byDate != 0) return byDate;
  final byPhase = a.phase - b.phase;
  if (byPhase != 0) return byPhase;
  final byTime = a.orderAt.compareTo(b.orderAt);
  if (byTime != 0) return byTime;
  final byRank = a.rank - b.rank;
  if (byRank != 0) return byRank;
  return a.id.compareTo(b.id);
}
