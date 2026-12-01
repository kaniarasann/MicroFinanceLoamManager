import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/firebase/chunked_batch.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart';

import 'payment_test_support.dart';

/// Counts batches and their ops; [offline] batches apply to the local
/// store but never get a server ack (queued).
final class RecordingFirestore extends FakeFirebaseFirestore {
  bool offline = false;
  final List<RecordingBatch> batches = <RecordingBatch>[];

  @override
  WriteBatch batch() {
    final b = RecordingBatch(super.batch(), this);
    batches.add(b);
    return b;
  }
}

final class RecordingBatch implements WriteBatch {
  RecordingBatch(this._inner, this._db);
  final WriteBatch _inner;
  final RecordingFirestore _db;
  int ops = 0;

  @override
  Future<void> commit() {
    final applied = _inner.commit();
    return _db.offline ? Completer<void>().future : applied;
  }

  @override
  void delete(DocumentReference<Object?> document) {
    ops++;
    _inner.delete(document);
  }

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {
    ops++;
    _inner.set(document, data, options);
  }

  @override
  void update<T>(DocumentReference<T> document, T data) {
    ops++;
    _inner.update(document, data);
  }
}

void main() {
  late RecordingFirestore db;
  late PaymentRepository repo;

  setUp(() {
    db = RecordingFirestore();
    repo = PaymentRepository(
      firestore: db,
      clock: clockAt(d(2023, 11, 7)),
      commitGrace: const Duration(milliseconds: 20),
    );
  });

  CancelLoanCommand cancel(
    ContractSnapshot snap, {
    String reason = '  Entered by mistake ',
    Role? role = Role.owner,
  }) => CancelLoanCommand(
    cid: kCid,
    snapshot: snap,
    reason: reason,
    actor: kActor,
    role: role,
  );

  Future<String> blockedMessage(ContractSnapshot snap) async {
    try {
      await repo.cancelLoan(cancel(snap));
    } on ValidationFailure catch (f) {
      return f.message;
    }
    fail('cancelLoan was not refused');
  }

  group('cancel allowed', () {
    test('no payments: ONE batch sets cancelled with the audit fields and '
        'flips every doc inactive; nothing is deleted', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final before = db.batches.length;
      final r = await repo.cancelLoan(cancel(await readSnapshot(db, 'c1')));
      expect(r.outcome, WriteOutcome.synced);
      expect(r.closed, isTrue);
      expect(db.batches.length - before, 1);
      // status + activity (Sprint 9b) + 3 installments + 1 disbursement.
      expect(db.batches.last.ops, 6);

      final c = await rawContract(db, 'c1');
      expect(c['status'], 'cancelled');
      expect(c['closedAt'], isA<Timestamp>());
      expect(c['updatedAt'], isA<Timestamp>());
      expect(c['cancelledBy'], kOwnerUid);
      expect(c['cancelledByName'], 'Ravi');
      expect(c['cancelledReason'], 'Entered by mistake');
      expect(c['totalPaidPaise'], 0);
      final inst = await rawDocs(db, 'installments', 'c1');
      expect(inst, hasLength(3));
      expect(
        inst.every((Map<String, dynamic> i) => i['contractActive'] == false),
        isTrue,
      );
      final txs = await rawDocs(db, 'transactions', 'c1');
      // No reversal of the disbursement is written (the disbursement is
      // not cash in any metric; net disbursed skips cancelled loans).
      expect(txs.map((Map<String, dynamic> t) => t['type']), <String>[
        'disbursement',
      ]);
      expect(txs.single['contractActive'], isFalse);
    });

    test('once every payment is reversed the loan can be cancelled', () async {
      final l = smallLoan(paidRs: 10000);
      await seedLoan(db, l.contract, txs: l.txs);
      expect(
        await blockedMessage(await readSnapshot(db, 'c1')),
        cancelLoanPaymentsMessage,
      );
      await repo.reversePayment(
        ReversePaymentCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, 'c1'),
          transactionId: 'tx-p1',
          reason: 'Wrong loan',
          today: d(2023, 11, 7),
          actor: kActor,
        ),
      );
      final snap = await readSnapshot(db, 'c1');
      expect(snap.contract.totalPaid, Money.zero);
      expect(cancelLoanBlocker(snap), isNull);
      await repo.cancelLoan(cancel(snap));
      expect((await rawContract(db, 'c1'))['status'], 'cancelled');
      final txs = await rawDocs(db, 'transactions', 'c1');
      expect(txs, hasLength(3));
      expect(
        txs.every((Map<String, dynamic> t) => t['contractActive'] == false),
        isTrue,
      );
    });

    test('a max-size daily loan (366 installments + disbursement) fits in '
        'one batch', () async {
      final c = makeContract(
        sanctioned: rs(36600),
        installment: rs(100),
        frequency: Frequency.daily,
        weekday: null,
        upfrontInput: 0,
      );
      expect(c.baseInstallmentCount, 366);
      await seedLoan(
        db,
        c,
        txs: <LedgerTransaction>[
          tx('c1', rs(36600), d(2023, 10, 24), type: TxType.disbursement),
        ],
      );
      final before = db.batches.length;
      await repo.cancelLoan(cancel(await readSnapshot(db, 'c1')));
      expect(db.batches.length - before, 1);
      // status + activity (Sprint 9b) + 366 installments + 1 disbursement.
      expect(db.batches.last.ops, 369);
      expect(369, lessThanOrEqualTo(maxOpsPerBatch));
    });

    test('over the batch limit: the status stays in the first batch and '
        'the remaining flips follow', () async {
      final small = PaymentRepository(
        firestore: db,
        clock: clockAt(d(2023, 11, 7)),
        batchLimit: 3,
      );
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final before = db.batches.length;
      await small.cancelLoan(cancel(await readSnapshot(db, 'c1')));
      final sent = db.batches.skip(before).toList();
      // Batch 1: status + activity (Sprint 9b) + 1 flip; then 3 flips.
      expect(sent.map((RecordingBatch b) => b.ops), <int>[3, 3]);
      expect((await rawContract(db, 'c1'))['status'], 'cancelled');
      final inst = await rawDocs(db, 'installments', 'c1');
      expect(
        inst.every((Map<String, dynamic> i) => i['contractActive'] == false),
        isTrue,
      );
    });

    test('offline: the batch is applied locally and queued', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      db.offline = true;
      final r = await repo.cancelLoan(cancel(await readSnapshot(db, 'c1')));
      expect(r.outcome, WriteOutcome.queued);
      expect((await rawContract(db, 'c1'))['status'], 'cancelled');
    });
  });

  group('cancel blocked', () {
    test('an unreversed payment', () async {
      final l = smallLoan(paidRs: 10000);
      await seedLoan(db, l.contract, txs: l.txs);
      expect(
        await blockedMessage(await readSnapshot(db, 'c1')),
        'Reverse the recorded payments first, then cancel.',
      );
      expect((await rawContract(db, 'c1'))['status'], 'active');
    });

    test('an unreversed waiver or rollover settlement', () async {
      final l = smallLoan();
      final waiver = tx(
        'c1',
        rs(1000),
        d(2023, 11, 1),
        type: TxType.waiver,
        id: 'w1',
      );
      await seedLoan(
        db,
        l.contract.copyWith(totalWaived: rs(1000)),
        txs: <LedgerTransaction>[...l.txs, waiver],
      );
      expect(
        await blockedMessage(await readSnapshot(db, 'c1')),
        cancelLoanPaymentsMessage,
      );
      final settle = ContractSnapshot(
        contract: l.contract,
        installments: const <Installment>[],
        transactions: <LedgerTransaction>[
          tx(
            'c1',
            rs(1000),
            d(2023, 11, 1),
            type: TxType.rolloverSettlement,
            id: 's1',
          ),
        ],
      );
      expect(entriesBlockingCancelLoan(settle), hasLength(1));
      expect(cancelLoanBlocker(settle), cancelLoanPaymentsMessage);
    });

    test('a rolled-over loan (old) and a rolled-into loan (new)', () async {
      final l = smallLoan(status: ContractStatus.rolledOver);
      await seedLoan(db, l.contract, txs: l.txs);
      expect(
        await blockedMessage(await readSnapshot(db, 'c1')),
        'A rolled-over loan cannot be cancelled.',
      );
      final into = ContractSnapshot(
        contract: smallLoan().contract.copyWith(rolledOverFromContractId: 'c0'),
        installments: const <Installment>[],
        transactions: const <LedgerTransaction>[],
      );
      expect(
        cancelLoanBlocker(into),
        'A rolled-over loan cannot be cancelled.',
      );
    });

    test('closed, already cancelled, and onboarded loans', () {
      ContractSnapshot of(Contract c) => ContractSnapshot(
        contract: c,
        installments: const <Installment>[],
        transactions: const <LedgerTransaction>[],
      );
      final base = smallLoan().contract;
      expect(
        cancelLoanBlocker(of(base.copyWith(status: ContractStatus.closed))),
        'Only an active loan can be cancelled.',
      );
      expect(
        cancelLoanBlocker(of(base.copyWith(status: ContractStatus.cancelled))),
        'This loan is already cancelled.',
      );
      expect(
        cancelLoanBlocker(of(base.copyWith(origin: ContractOrigin.onboarded))),
        contains('Cancel onboarded loan'),
      );
      // A cached total with no visible payment still blocks (the rules
      // check the totals too).
      expect(
        cancelLoanBlocker(of(base.copyWith(totalPaid: rs(10)))),
        cancelLoanPaymentsMessage,
      );
    });

    test('collectors (and no role) are refused before any write', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final snap = await readSnapshot(db, 'c1');
      final before = db.batches.length;
      for (final role in <Role?>[Role.collector, null]) {
        await expectLater(
          repo.cancelLoan(cancel(snap, role: role)),
          throwsA(isA<PermissionDeniedFailure>()),
        );
      }
      expect(db.batches.length, before);
      expect((await rawContract(db, 'c1'))['status'], 'active');
    });

    test('a reason is required', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      await expectLater(
        repo.cancelLoan(cancel(await readSnapshot(db, 'c1'), reason: '   ')),
        throwsA(
          isA<ValidationFailure>().having(
            (ValidationFailure f) => f.field,
            'field',
            reversalReasonField,
          ),
        ),
      );
    });

    test('attempt 2: the reason is limited to 200 CODE POINTS (as the '
        'rules count), for both cancel flows', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final snap = await readSnapshot(db, 'c1');
      final before = db.batches.length;
      // 101 × "கி": 101 graphemes but 202 code points.
      final tamil = 'கி' * 101;
      expect(tamil.runes.length, 202);
      for (final r in <String>[tamil, 'x' * 201]) {
        await expectLater(
          repo.cancelLoan(cancel(snap, reason: r)),
          throwsA(
            isA<ValidationFailure>().having(
              (ValidationFailure f) => f.message,
              'message',
              'Keep the reason to 200 characters.',
            ),
          ),
        );
      }
      final onboarded = ContractSnapshot(
        contract: l.contract.copyWith(origin: ContractOrigin.onboarded),
        installments: const <Installment>[],
        transactions: const <LedgerTransaction>[],
      );
      expect(cancelOnboardedBlocker(onboarded), isNull);
      await expectLater(
        repo.cancelOnboardedLoan(
          CancelOnboardedCommand(
            cid: kCid,
            snapshot: onboarded,
            reason: tamil,
            actor: kActor,
            role: Role.owner,
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(db.batches.length, before);
      // Exactly 200 code points (100 × "கி") is accepted.
      await repo.cancelLoan(cancel(snap, reason: 'கி' * 100));
      expect((await rawContract(db, 'c1'))['cancelledReason'], 'கி' * 100);
    });
  });
}
