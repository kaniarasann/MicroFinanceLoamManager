import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/data/contract_event_repository.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart';

import 'interest_test_support.dart';

/// Tester, Sprint 11b: independent repository checks on the reference
/// interest loan (payoff ₹10,192 on Mon 28 Dec 2026).
void main() {
  late PathRecordingFirestore db;
  final today = day(2026, 12, 28);

  setUp(() async {
    db = PathRecordingFirestore();
    await seedInterest(db, interestLoan(), txs: referenceTxs());
  });

  PaymentRepository payments() =>
      PaymentRepository(firestore: db, clock: clockAt(today), uuid: SeqUuid());

  RecordPaymentCommand pay(ContractSnapshot s, Money amount) =>
      RecordPaymentCommand(
        cid: kCid,
        snapshot: s,
        amount: amount,
        paidOn: today,
        mode: PaymentMode.cash,
        actor: const LedgerActor(
          uid: 'col',
          name: 'Suresh',
          deviceId: 'dev-2',
          role: Role.collector,
        ),
      );

  test('₹1 paisa over the payoff is refused; nothing written', () async {
    await expectLater(
      payments().recordPayment(
        pay(await readInterestSnapshot(db, 'c1'), const Money(1019201)),
      ),
      throwsA(
        isA<ValidationFailure>().having(
          (ValidationFailure f) => f.message,
          'message',
          contains('₹10,192'),
        ),
      ),
    );
    expect(db.batches, isEmpty);
    expect(await rawAll(db, 'activity'), isEmpty);
    expect((await rawAll(db, 'transactions')).length, 3);
  });

  test('paying exactly the payoff closes the loan in one batch', () async {
    final res = await payments().recordPayment(
      pay(await readInterestSnapshot(db, 'c1'), r(10192)),
    );
    expect(res.closed, isTrue);
    expect(db.since(0), hasLength(1));
    final c = (await rawDoc(db, 'contracts/c1'))!;
    expect(c['status'], 'closed');
    expect(c['closedAt'], isA<Timestamp>());
    final snap = await readInterestSnapshot(db, 'c1');
    final ip = snap.interestOn(today)!;
    expect(ip.isClosed, isTrue);
    expect(ip.principalOutstanding, Money.zero);
    expect(ip.interestCollected, r(200 + 200 + 392));
    expect(ip.principalCollected, r(10000));
  });

  test(
    'a collector cannot call any ContractEventRepository operation',
    () async {
      final repo = ContractEventRepository(
        firestore: db,
        clock: clockAt(today),
        uuid: SeqUuid(),
      );
      final t = ContractEventTarget(
        cid: kCid,
        snapshot: await readInterestSnapshot(db, 'c1'),
        actor: kActor,
        role: Role.collector,
      );
      final missed = day(2026, 12, 21);
      final calls = <Future<Object?> Function()>[
        () =>
            repo.changeRate(t, effectiveFrom: day(2027, 1, 4), newRateBps: 150),
        () => repo.waiveInterest(t, periodDueDate: missed, reason: 'x'),
        () => repo.capitaliseInterest(t, periodDueDate: missed),
        () => repo.deferInterest(t, periodDueDate: missed),
        () => repo.reverseEvent(t, eventId: 'whatever', reason: 'x'),
      ];
      for (final call in calls) {
        await expectLater(call(), throwsA(isA<PermissionDeniedFailure>()));
      }
      expect(db.batches, isEmpty);
      expect(await rawAll(db, 'contractEvents'), isEmpty);
      expect(await rawAll(db, 'activity'), isEmpty);
    },
  );

  test('owner rate change effective today (not future) is refused', () async {
    final repo = ContractEventRepository(
      firestore: db,
      clock: clockAt(today),
      uuid: SeqUuid(),
    );
    final t = ContractEventTarget(
      cid: kCid,
      snapshot: await readInterestSnapshot(db, 'c1'),
      actor: kActor,
      role: Role.owner,
    );
    await expectLater(
      repo.changeRate(t, effectiveFrom: today, newRateBps: 150),
      throwsA(isA<ValidationFailure>()),
    );
    await expectLater(
      repo.changeRate(t, effectiveFrom: day(2027, 1, 5), newRateBps: 150),
      throwsA(isA<ValidationFailure>()),
    );
    expect(db.batches, isEmpty);
    final res = await repo.changeRate(
      t,
      effectiveFrom: day(2027, 1, 4),
      newRateBps: 150,
    );
    expect(res.id, isNotEmpty);
    expect(db.since(0), hasLength(1));
    final e = (await rawAll(db, 'contractEvents')).single;
    expect(e['rateBpsBefore'], 200);
    expect(e['rateBpsAfter'], 150);
  });
}
