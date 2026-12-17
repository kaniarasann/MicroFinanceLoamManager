import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/firebase/activity_writer.dart';
import '../../../core/firebase/converters.dart';
import '../../../core/firebase/write_outcome.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/time/ist_clock.dart';
import '../../../domain/activity/activity_builder.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../contracts/data/contract_repository.dart'
    show LedgerActor, LedgerWriteResult, optionalText;

export '../../contracts/data/contract_repository.dart'
    show LedgerActor, LedgerWriteResult;
export '../../../core/firebase/write_outcome.dart' show WriteOutcome;

/// Field of the loan-level promise errors (not a form field).
const String promiseContractField = 'contract';

/// Records a borrower's promise to pay on a loan (B-1).
final class RecordPromiseCommand {
  const RecordPromiseCommand({
    required this.cid,
    required this.contract,
    required this.projection,
    required this.promisedOn,
    required this.amount,
    required this.reasonCode,
    required this.openPromise,
    required this.actor,
    this.reasonText,
    this.cap,
  });

  final String cid;
  final Contract contract;

  /// The most this promise may cover: everything unpaid by [promisedOn]
  /// (`promisableThrough`, which adds the dues falling due before that
  /// date). Null = overdue + due today of [projection].
  final Money? cap;

  /// The loan's projection today (from `projectAny`): the amount is capped
  /// by its overdue + due today (`promisableAmount`), never by a promise
  /// overlay.
  final ContractProjection projection;
  final CivilDate promisedOn;
  final Money amount;
  final PromiseReason reasonCode;

  /// Free text: required for [PromiseReason.other], optional otherwise.
  final String? reasonText;

  /// The loan's open promise (`PromiseView.open`); must be null (B-3).
  final Promise? openPromise;
  final LedgerActor actor;
}

/// Withdraws an open promise (B-2): owner, or the member who recorded it.
final class WithdrawPromiseCommand {
  const WithdrawPromiseCommand({
    required this.cid,
    required this.contract,
    required this.promise,
    required this.outcome,
    required this.actor,
    this.note,
  });

  final String cid;

  /// The promise's loan (for the activity entry's label).
  final Contract contract;
  final Promise promise;

  /// [promise]'s derived outcome (`PromiseView.outcomes`); must be open.
  final PromiseOutcome outcome;
  final LedgerActor actor;

  /// Optional, ≤ 200 characters.
  final String? note;
}

/// `companies/{cid}/promises` writes (Section 2, Architecture Decision 1).
///
/// Each write is ONE [WriteBatch]: the immutable promise (or withdrawal)
/// doc plus exactly one activity entry, which the doc names in
/// `activityId` (the rules check it exists after the batch). Batches queue
/// offline. Client uuid v4 ids: a retried batch rewrites the same docs.
/// Nothing is written when a guard fails ([AppFailure]).
class PromiseRepository {
  PromiseRepository({
    required FirebaseFirestore firestore,
    required Clock clock,
    Uuid uuid = const Uuid(),
    this.commitGrace = const Duration(seconds: 2),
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

  /// The promise doc of [cmd] (any member). Guards, in order: the loan is
  /// active, no promise is open, then [validatePromise] (date within 7
  /// days, 0 < amount ≤ overdue + due today, a reason, text ≤ 200).
  Future<LedgerWriteResult> record(RecordPromiseCommand cmd) {
    final c = cmd.contract;
    try {
      if (c.status != ContractStatus.active) {
        throw const ValidationFailure(
          promiseContractField,
          'This loan is not active. A promise can only be recorded on an '
          'active loan.',
        );
      }
      if (cmd.openPromise != null) {
        throw const ValidationFailure(
          promiseContractField,
          'A promise is already open for this loan.',
        );
      }
      final today = CivilDate.todayIst(_clock);
      _throwFirst(
        validatePromise(
          promisedOn: cmd.promisedOn,
          amount: cmd.amount,
          due: cmd.cap ?? promisableAmount(cmd.projection),
          reasonCode: cmd.reasonCode,
          reasonText: cmd.reasonText,
          today: today,
        ),
      );
      final now = _clock.nowIst().toUtc();
      final promise = Promise(
        id: _uuid.v4(),
        type: PromiseType.promise,
        contractId: c.id,
        borrowerId: c.borrowerId,
        loanNo: c.loanNo,
        promisedOn: cmd.promisedOn,
        amount: cmd.amount,
        reasonCode: cmd.reasonCode,
        reasonText: optionalText(cmd.reasonText),
        recordedOnDate: today,
        activityId: _uuid.v4(),
        recordedBy: cmd.actor.uid,
        recordedByName: cmd.actor.name,
        clientRecordedAt: now,
      );
      final entry = ActivityBuilder.promiseRecorded(
        contract: c,
        promise: promise,
        actor: cmd.actor.activity,
        now: now,
      );
      return _write(cmd.cid, promise, entry, 'promise');
    } on AppFailure catch (f) {
      return Future<LedgerWriteResult>.error(f);
    }
  }

  /// A `withdrawal` doc naming `cmd.promise`. Guards: it is a promise of
  /// this loan, it is open, the actor is an owner or its recorder, and the
  /// note is ≤ 200 characters. The loan's status is not checked (the rules
  /// allow withdrawing on a since-closed loan).
  Future<LedgerWriteResult> withdraw(WithdrawPromiseCommand cmd) {
    final p = cmd.promise;
    try {
      if (p.type != PromiseType.promise || p.contractId != cmd.contract.id) {
        throw const NotFoundFailure();
      }
      if (cmd.outcome != PromiseOutcome.open) {
        throw const ValidationFailure(
          promiseContractField,
          'Only an open promise can be withdrawn.',
        );
      }
      if (cmd.actor.role != Role.owner && cmd.actor.uid != p.recordedBy) {
        throw const PermissionDeniedFailure();
      }
      _throwFirst(validatePromiseNote(cmd.note));
      final now = _clock.nowIst().toUtc();
      final withdrawal = Promise(
        id: _uuid.v4(),
        type: PromiseType.withdrawal,
        contractId: p.contractId,
        borrowerId: p.borrowerId,
        loanNo: p.loanNo,
        withdrawsId: p.id,
        note: optionalText(cmd.note),
        recordedOnDate: CivilDate.todayIst(_clock),
        activityId: _uuid.v4(),
        recordedBy: cmd.actor.uid,
        recordedByName: cmd.actor.name,
        clientRecordedAt: now,
      );
      final entry = ActivityBuilder.promiseWithdrawn(
        contract: cmd.contract,
        original: p,
        withdrawal: withdrawal,
        actor: cmd.actor.activity,
        now: now,
      );
      return _write(cmd.cid, withdrawal, entry, 'promise withdrawal');
    } on AppFailure catch (f) {
      return Future<LedgerWriteResult>.error(f);
    }
  }

  /// Days of promises the company listener keeps (12-month score window
  /// plus the 7-day promise window, with margin).
  static const int listenDays = 400;

  /// The company's promise and withdrawal docs recorded on or after
  /// [since] (live). Single-field range on `recordedOnDate` (automatic
  /// index, no composite).
  Stream<List<Promise>> watchCompanyPromises(String cid, CivilDate since) =>
      _refs
          .promises(cid)
          .where('recordedOnDate', isGreaterThanOrEqualTo: since.toString())
          .snapshots()
          .map(
            (QuerySnapshot<Promise> s) => <Promise>[
              for (final d in s.docs) d.data(),
            ],
          );

  /// One loan's promise and withdrawal docs, any age (live). The loan
  /// timeline needs them for loans older than [listenDays]. Single-field
  /// equality on `contractId` (automatic index, no composite).
  Stream<List<Promise>> watchPromisesOf(String cid, String contractId) => _refs
      .promises(cid)
      .where('contractId', isEqualTo: contractId)
      .snapshots()
      .map(
        (QuerySnapshot<Promise> s) => <Promise>[
          for (final d in s.docs) d.data(),
        ],
      );

  Future<LedgerWriteResult> _write(
    String cid,
    Promise doc,
    ActivityEvent entry,
    String what,
  ) async {
    final batch = _db.batch()..set(_refs.promise(cid, doc.id), doc);
    _activity.addTo(batch, cid, entry);
    final o = await awaitServerAck(batch.commit(), commitGrace, what);
    return LedgerWriteResult(doc.id, o);
  }

  static void _throwFirst(List<ValidationError> errors) {
    if (errors.isNotEmpty) {
      throw ValidationFailure(errors.first.field, errors.first.message);
    }
  }
}
