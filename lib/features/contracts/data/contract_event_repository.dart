import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/firebase/activity_writer.dart';
import '../../../core/firebase/chunked_batch.dart';
import '../../../core/firebase/converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/time/ist_clock.dart';
import '../../../domain/activity/activity_builder.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../payments/data/payment_repository.dart' show ContractSnapshot;
import 'contract_repository.dart';

export '../../payments/data/payment_repository.dart' show ContractSnapshot;

/// Field names of the owner-action validation errors.
abstract final class ContractEventFields {
  static const String effectiveFrom = 'effectiveFrom';
  static const String interestRateBps = LedgerFields.interestRateBps;
  static const String periodDueDate = 'periodDueDate';
  static const String reason = 'reason';
  static const String note = 'note';
  static const String contract = 'contract';
}

/// Longest `reason` / `note` on an event (rules: 1–200, not blank).
const int maxEventText = 200;

/// The loan an owner action applies to, as this device knows it, and who
/// acts.
final class ContractEventTarget {
  const ContractEventTarget({
    required this.cid,
    required this.snapshot,
    required this.actor,
    required this.role,
  });

  final String cid;

  /// The contract with its transactions and events (from the live
  /// listeners); the engine validates against it.
  final ContractSnapshot snapshot;
  final LedgerActor actor;

  /// The caller's role in the company; only an owner may act.
  final Role? role;

  Contract get contract => snapshot.contract;
}

/// Owner actions on interest loans (Section 2 addendum 2026-12-03 (b),
/// §5): `contractEvents` docs, immutable, each written in ONE batch with
/// its activity entry (the event names it in `activityId`, which the rules
/// check). When the replay with the new event clears the loan (or a
/// reversal un-clears it), the same batch also closes (reopens) the
/// contract, and the `contractActive` flips follow (spilling only past
/// [batchLimit]). Client uuid v4 ids: a retried batch is idempotent.
class ContractEventRepository {
  ContractEventRepository({
    required FirebaseFirestore firestore,
    required Clock clock,
    Uuid uuid = const Uuid(),
    this.commitGrace = const Duration(seconds: 2),
    this.batchLimit = maxOpsPerBatch,
  }) : _db = firestore,
       _refs = TypedRefs(firestore),
       _activity = ActivityWriter(firestore),
       _clock = clock,
       _uuid = uuid;

  final FirebaseFirestore _db;
  final TypedRefs _refs;
  final ActivityWriter _activity;
  final Clock _clock;
  final Uuid _uuid;
  final Duration commitGrace;
  final int batchLimit;

  /// A new rate per period from the period due on [effectiveFrom] (a
  /// period due date after the current period's). [newRateBps] is 1–5000 and differs from the
  /// rate that period has now (stored as `rateBpsBefore`).
  Future<LedgerWriteResult> changeRate(
    ContractEventTarget t, {
    required CivilDate effectiveFrom,
    required int newRateBps,
    String? note,
  }) => _run(t, (CivilDate today, InterestProjection ip) {
    final rateErrors = validateInterestRateBps(newRateBps);
    if (rateErrors.isNotEmpty) {
      throw ValidationFailure(rateErrors.first.field, rateErrors.first.message);
    }
    if (!effectiveFrom.isAfter(today) ||
        !isInterestDueDate(t.contract, effectiveFrom)) {
      throw const ValidationFailure(
        ContractEventFields.effectiveFrom,
        'Choose a future period due date for the new rate.',
      );
    }
    // The period running today (first due on or after today) keeps its
    // rate: its interest may already be paid (Sprint 11b gate).
    if (!effectiveFrom.isAfter(ip.currentPeriodDue)) {
      throw const ValidationFailure(
        ContractEventFields.effectiveFrom,
        'The rate can change from the next period onwards.',
      );
    }
    final before = ip.rateBpsFor(effectiveFrom);
    if (before == newRateBps) {
      throw const ValidationFailure(
        ContractEventFields.interestRateBps,
        'The new rate is the same as the current rate.',
      );
    }
    return _Draft(
      type: ContractEventType.rateChange,
      effectiveFrom: effectiveFrom,
      rateBpsBefore: before,
      rateBpsAfter: newRateBps,
      note: _optionalText(note, ContractEventFields.note),
    );
  });

  /// Forgives the unpaid interest of the overdue period due on
  /// [periodDueDate] ([reason] required).
  Future<LedgerWriteResult> waiveInterest(
    ContractEventTarget t, {
    required CivilDate periodDueDate,
    required String reason,
  }) => _periodAction(
    t,
    ContractEventType.interestWaive,
    periodDueDate,
    reason: reason,
  );

  /// Adds the unpaid interest of the overdue period due on
  /// [periodDueDate] to the principal.
  Future<LedgerWriteResult> capitaliseInterest(
    ContractEventTarget t, {
    required CivilDate periodDueDate,
    String? note,
  }) => _periodAction(
    t,
    ContractEventType.interestCapitalise,
    periodDueDate,
    note: note,
  );

  /// Makes the unpaid interest of the overdue period due on
  /// [periodDueDate] payable only once the principal is repaid.
  Future<LedgerWriteResult> deferInterest(
    ContractEventTarget t, {
    required CivilDate periodDueDate,
    String? note,
  }) => _periodAction(
    t,
    ContractEventType.interestDefer,
    periodDueDate,
    note: note,
  );

  /// Cancels event [eventId] of this contract (not itself a reversal, not
  /// already reversed). [reason] required. Allowed on a closed loan too:
  /// when the replay no longer clears it, the loan reopens.
  Future<LedgerWriteResult> reverseEvent(
    ContractEventTarget t, {
    required String eventId,
    required String reason,
  }) => _run(t, allowClosed: true, (CivilDate today, InterestProjection ip) {
    final events = _ownEvents(t);
    final original = events.where((ContractEvent e) => e.id == eventId);
    if (original.isEmpty ||
        original.first.type == ContractEventType.eventReversal) {
      throw const NotFoundFailure();
    }
    if (_reversedIds(events).contains(eventId)) {
      throw const ValidationFailure(
        ContractEventFields.contract,
        'This action has already been reversed.',
      );
    }
    final o = original.first;
    return _Draft(
      type: ContractEventType.eventReversal,
      reversesEventId: o.id,
      reason: _requiredText(reason),
      original: o,
      amount: _actionAmount(ip, o),
    );
  });

  // ------------------------------------------------------------ internals

  Future<LedgerWriteResult> _periodAction(
    ContractEventTarget t,
    ContractEventType type,
    CivilDate periodDueDate, {
    String? reason,
    String? note,
  }) => _run(t, (CivilDate today, InterestProjection ip) {
    final period = ip.periods.where(
      (InterestPeriod p) => p.dueDate == periodDueDate,
    );
    if (period.isEmpty ||
        !periodDueDate.isBefore(today) ||
        !period.first.unpaidInterest.isPositive) {
      throw const ValidationFailure(
        ContractEventFields.periodDueDate,
        'Only an overdue period with unpaid interest can be waived, added '
        'to principal or deferred.',
      );
    }
    final events = _ownEvents(t);
    final reversed = _reversedIds(events);
    final taken = events.any(
      (ContractEvent e) =>
          e.type.isPeriodAction &&
          e.periodDueDate == periodDueDate &&
          !reversed.contains(e.id),
    );
    if (taken) {
      throw const ValidationFailure(
        ContractEventFields.periodDueDate,
        'This period already has an action. Reverse it first.',
      );
    }
    return _Draft(
      type: type,
      periodDueDate: periodDueDate,
      reason: reason == null ? null : _requiredText(reason),
      note: _optionalText(note, ContractEventFields.note),
      amount: period.first.unpaidInterest,
    );
  });

  /// Checks role, kind and status, builds the event with [build] (which
  /// throws [AppFailure]s), then writes it with its activity (and the
  /// close / reopen when the replay says so) in one batch. Nothing is
  /// written on a failure.
  Future<LedgerWriteResult> _run(
    ContractEventTarget t,
    _Draft Function(CivilDate today, InterestProjection ip) build, {
    bool allowClosed = false,
  }) {
    final c = t.contract;
    try {
      if (t.role != Role.owner) throw const PermissionDeniedFailure();
      if (!c.isInterest) {
        throw const ValidationFailure(
          ContractEventFields.contract,
          'Only interest-per-period loans have these actions.',
        );
      }
      final statusOk =
          c.status == ContractStatus.active ||
          (allowClosed && c.status == ContractStatus.closed);
      if (!statusOk) {
        throw const ValidationFailure(
          ContractEventFields.contract,
          'This loan is closed. Its interest can no longer be changed.',
        );
      }
      final today = CivilDate.todayIst(_clock);
      final ip = t.snapshot.interestOn(today)!;
      final draft = build(today, ip);
      return _write(t, today, draft);
    } on AppFailure catch (f) {
      return Future<LedgerWriteResult>.error(f);
    }
  }

  Future<LedgerWriteResult> _write(
    ContractEventTarget t,
    CivilDate today,
    _Draft d,
  ) async {
    final c = t.contract;
    final now = _clock.nowIst().toUtc();
    final event = ContractEvent(
      id: _uuid.v4(),
      contractId: c.id,
      borrowerId: c.borrowerId,
      type: d.type,
      periodDueDate: d.periodDueDate,
      effectiveFrom: d.effectiveFrom,
      rateBpsBefore: d.rateBpsBefore,
      rateBpsAfter: d.rateBpsAfter,
      reversesEventId: d.reversesEventId,
      reason: d.reason,
      note: d.note,
      activityId: _uuid.v4(),
      recordedBy: t.actor.uid,
      recordedByName: t.actor.name,
      clientRecordedAt: now,
      deviceId: t.actor.deviceId,
    );
    final actor = ActivityActor(
      uid: t.actor.uid,
      name: t.actor.name,
      role: Role.owner,
      deviceId: t.actor.deviceId,
    );
    final amount = d.amount != null && d.amount!.isPositive ? d.amount : null;
    final entry = switch (d.type) {
      ContractEventType.rateChange => ActivityBuilder.interestRateChanged(
        contract: c,
        event: event,
        actor: actor,
        now: now,
      ),
      ContractEventType.interestWaive => ActivityBuilder.interestWaived(
        contract: c,
        event: event,
        actor: actor,
        now: now,
        amount: amount,
      ),
      ContractEventType.interestCapitalise =>
        ActivityBuilder.interestCapitalised(
          contract: c,
          event: event,
          actor: actor,
          now: now,
          amount: amount,
        ),
      ContractEventType.interestDefer => ActivityBuilder.interestDeferred(
        contract: c,
        event: event,
        actor: actor,
        now: now,
        amount: amount,
      ),
      ContractEventType.eventReversal => ActivityBuilder.contractEventReversed(
        contract: c,
        original: d.original!,
        reversal: event,
        actor: actor,
        now: now,
        amount: amount,
      ),
    };

    // Does the replay with this event clear (or un-clear) the loan?
    final after = projectInterestLoan(
      contract: c,
      transactions: t.snapshot.transactions,
      events: <ContractEvent>[...t.snapshot.events, event],
      today: today,
    );
    final closes = c.status == ContractStatus.active && after.isClosed;
    final reopens = c.status == ContractStatus.closed && !after.isClosed;

    final out = ChunkedBatch(_db, limit: batchLimit)
      ..primary(
        (WriteBatch b) => b.set(_refs.contractEvent(t.cid, event.id), event),
      )
      ..primary(_activity.asOp(t.cid, entry));
    if (closes || reopens) {
      out.primary(
        (WriteBatch b) => b.update(
          _db.doc(FirestorePaths.contract(t.cid, c.id)),
          <String, Object?>{
            'status': closes
                ? ContractStatus.closed.name
                : ContractStatus.active.name,
            'closedAt': closes ? Timestamp.fromDate(now) : null,
            'updatedAt': Timestamp.fromDate(now),
          },
        ),
      );
      final value = <String, Object?>{'contractActive': reopens};
      for (final tx in t.snapshot.transactions) {
        if (tx.contractActive == reopens) continue;
        out.spill(
          (WriteBatch b) => b.update(
            _db.doc(FirestorePaths.transaction(t.cid, tx.id)),
            value,
          ),
        );
      }
    }
    final o = await awaitServerAck(out.commit(), commitGrace, 'contract event');
    return LedgerWriteResult(event.id, o);
  }

  static List<ContractEvent> _ownEvents(ContractEventTarget t) =>
      <ContractEvent>[
        for (final e in t.snapshot.events)
          if (e.contractId == t.contract.id) e,
      ];

  static Set<String> _reversedIds(List<ContractEvent> events) => <String>{
    for (final e in events)
      if (e.type == ContractEventType.eventReversal &&
          e.reversesEventId != null)
        e.reversesEventId!,
  };

  /// What the replay applied for period action [e] (null for a rate
  /// change or an action the replay ignored).
  static Money? _actionAmount(InterestProjection ip, ContractEvent e) {
    if (!e.type.isPeriodAction) return null;
    for (final p in ip.periods) {
      if (p.dueDate != e.periodDueDate) continue;
      return switch (e.type) {
        ContractEventType.interestWaive => p.interestWaived,
        ContractEventType.interestCapitalise => p.interestCapitalised,
        _ => p.interestDeferred,
      };
    }
    return null;
  }

  static String _requiredText(String value) {
    final v = value.trim();
    if (v.isEmpty) {
      throw const ValidationFailure(
        ContractEventFields.reason,
        'Enter a reason.',
      );
    }
    if (v.length > maxEventText) {
      throw const ValidationFailure(
        ContractEventFields.reason,
        'Keep the reason within $maxEventText characters.',
      );
    }
    return v;
  }

  static String? _optionalText(String? value, String field) {
    final v = optionalText(value);
    if (v != null && v.length > maxEventText) {
      throw ValidationFailure(
        field,
        'Keep the note within $maxEventText characters.',
      );
    }
    return v;
  }
}

/// The type-specific part of a new event, plus its activity amount.
final class _Draft {
  const _Draft({
    required this.type,
    this.periodDueDate,
    this.effectiveFrom,
    this.rateBpsBefore,
    this.rateBpsAfter,
    this.reversesEventId,
    this.reason,
    this.note,
    this.original,
    this.amount,
  });

  final ContractEventType type;
  final CivilDate? periodDueDate;
  final CivilDate? effectiveFrom;
  final int? rateBpsBefore;
  final int? rateBpsAfter;
  final String? reversesEventId;
  final String? reason;
  final String? note;

  /// The reversed event (reversals only).
  final ContractEvent? original;

  /// The engine's amount for the activity entry (period actions and their
  /// reversals).
  final Money? amount;
}
