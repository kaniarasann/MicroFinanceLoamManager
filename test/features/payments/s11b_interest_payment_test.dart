import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart';

import '../contracts/interest_test_support.dart';

/// Sprint 11b (Task 47): payments, the settle-for-less waiver and
/// reversals on an interest loan. The reference loan (₹10,000 at 2% a
/// week, Mondays from 7 Dec 2026) has paid 7 Dec ₹200 and 14 Dec ₹400 and
/// missed 21 Dec; on 28 Dec its payoff is ₹10,192.
void main() {
  late PathRecordingFirestore db;
  late PaymentRepository repo;
  final today = day(2026, 12, 28);

  setUp(() async {
    db = PathRecordingFirestore();
    repo = PaymentRepository(
      firestore: db,
      clock: clockAt(today),
      uuid: SeqUuid(),
    );
    await seedInterest(db, interestLoan(), txs: referenceTxs());
  });

  RecordPaymentCommand pay(
    ContractSnapshot snap,
    int rupees, {
    CivilDate? on,
  }) => RecordPaymentCommand(
    cid: kCid,
    snapshot: snap,
    amount: r(rupees),
    paidOn: on ?? today,
    mode: PaymentMode.cash,
    actor: const LedgerActor(
      uid: 'col',
      name: 'Suresh',
      deviceId: 'dev-2',
      role: Role.collector,
    ),
  );

  test('₹500 on 28 Dec: one batch; split ₹392 interest / ₹108 principal on '
      'the activity; loan stays open', () async {
    final res = await repo.recordPayment(
      pay(await readInterestSnapshot(db, 'c1'), 500),
    );
    expect(res.closed, isFalse);
    expect(res.balanceAfter, r(10192 - 500));

    final batches = db.since(0);
    expect(batches, hasLength(1));
    expect(batches.single.paths, <String>[
      'companies/$kCid/transactions/id-0',
      'companies/$kCid/activity/id-1',
      'companies/$kCid/contracts/c1',
    ]);
    final t = (await rawDoc(db, 'transactions/id-0'))!;
    expect(t['type'], 'payment');
    expect(t['amountPaise'], 50000);
    expect(t['contractActive'], isTrue);
    final a = (await rawDoc(db, 'activity/id-1'))!;
    expect(a['type'], 'paymentRecorded');
    expect(a['categories'], <String>['money']);
    expect(a['meta'], <String, dynamic>{
      'txId': 'id-0',
      'paidOn': '2026-12-28',
      'interestPaise': 39200,
      'principalPaise': 10800,
    });
    final c = (await rawDoc(db, 'contracts/c1'))!;
    expect(c['totalPaidPaise'], 50000);
    expect(c['lastPaymentOn'], '2026-12-28');
    expect(c['status'], 'active');
    expect(c['closedAt'], isNull);
  });

  test('overpayment is refused with the payoff in the message; nothing '
      'written', () async {
    await expectLater(
      repo.recordPayment(pay(await readInterestSnapshot(db, 'c1'), 10193)),
      throwsA(
        isA<ValidationFailure>()
            .having((ValidationFailure f) => f.field, 'field', 'amount')
            .having(
              (ValidationFailure f) => f.message,
              'message',
              'The most this loan can take on this date is ₹10,192 '
                  '(payoff).',
            ),
      ),
    );
    await expectLater(
      repo.recordPayment(pay(await readInterestSnapshot(db, 'c1'), 0)),
      throwsA(isA<ValidationFailure>()),
    );
    expect(db.batches, isEmpty);
    expect(await rawAll(db, 'activity'), isEmpty);
    expect((await rawDoc(db, 'contracts/c1'))!['totalPaidPaise'], 0);
  });

  test(
    'a back-dated payment is checked against the payoff on its date',
    () async {
      // On 20 Dec (before 21 Dec is due) the payoff is ₹9,800 + ₹196.
      await expectLater(
        repo.recordPayment(
          pay(
            await readInterestSnapshot(db, 'c1'),
            9997,
            on: day(2026, 12, 20),
          ),
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (ValidationFailure f) => f.message,
            'message',
            contains('₹9,996'),
          ),
        ),
      );
    },
  );

  test(
    'paying the payoff closes the loan: status, closedAt, inactive docs',
    () async {
      final res = await repo.recordPayment(
        pay(await readInterestSnapshot(db, 'c1'), 10192),
      );
      expect(res.closed, isTrue);
      expect(res.balanceAfter, r(0));
      final c = (await rawDoc(db, 'contracts/c1'))!;
      expect(c['status'], 'closed');
      expect(c['closedAt'], isA<Timestamp>());
      final a = (await rawDoc(db, 'activity/id-1'))!;
      expect(a['categories'], <String>['money', 'loans']);
      expect(a['meta'], <String, dynamic>{
        'txId': 'id-0',
        'paidOn': '2026-12-28',
        'closesLoan': true,
        'interestPaise': 39200,
        'principalPaise': 980000,
      });
      for (final t in await rawAll(db, 'transactions')) {
        expect(t['contractActive'], isFalse, reason: '${t['id']}');
      }
      // A closed interest loan takes nothing more.
      await expectLater(
        repo.recordPayment(pay(await readInterestSnapshot(db, 'c1'), 1)),
        throwsA(isA<ValidationFailure>()),
      );
    },
  );

  group('settle for less (waiver)', () {
    CloseWithWaiverCommand settle(
      ContractSnapshot snap,
      int cashRs,
      int waiverRs, {
      Role role = Role.owner,
    }) => CloseWithWaiverCommand(
      cid: kCid,
      snapshot: snap,
      cashAmount: r(cashRs),
      waiverAmount: r(waiverRs),
      reason: 'Hardship',
      paidOn: today,
      mode: PaymentMode.cash,
      actor: kActor,
      role: role,
    );

    test(
      'cash + waiver = payoff closes; the waiver split is on the entry',
      () async {
        final res = await repo.closeWithWaiver(
          settle(await readInterestSnapshot(db, 'c1'), 10000, 192),
        );
        expect(res.paymentId, 'id-0');
        expect(res.waiverId, 'id-1');
        expect(db.batches, hasLength(1));
        final a = (await rawDoc(db, 'activity/id-2'))!;
        expect(a['type'], 'waiverRecorded');
        // Cash ₹10,000 pays ₹392 interest + ₹9,608 principal; the ₹192
        // waiver is principal.
        expect(a['meta'], <String, dynamic>{
          'cashPaise': 1000000,
          'closesLoan': true,
          'interestPaise': 0,
          'principalPaise': 19200,
        });
        final c = (await rawDoc(db, 'contracts/c1'))!;
        expect(c['status'], 'closed');
        expect(c['totalPaidPaise'], 1000000);
        expect(c['totalWaivedPaise'], 19200);
      },
    );

    test('cash short of the interest: the waiver covers interest and '
        'principal', () async {
      // Cash goes to interest first (₹300 of ₹392); the waiver takes the
      // remaining ₹92 interest and the ₹9,800 principal.
      await repo.closeWithWaiver(
        settle(await readInterestSnapshot(db, 'c1'), 300, 9892),
      );
      final a = (await rawDoc(db, 'activity/id-2'))!;
      final meta = a['meta'] as Map<String, dynamic>;
      expect(meta['interestPaise'], 9200);
      expect(meta['principalPaise'], 980000);
    });

    test(
      'cash + waiver must equal the payoff (not sanctioned − paid)',
      () async {
        // ₹10,000 − ₹600 paid would be ₹9,400 under the upfront rule.
        await expectLater(
          repo.closeWithWaiver(
            settle(await readInterestSnapshot(db, 'c1'), 9000, 400),
          ),
          throwsA(isA<ValidationFailure>()),
        );
        expect(db.batches, isEmpty);
      },
    );
  });

  test('reversing the closing payment reopens the loan; balance is the '
      'payoff again', () async {
    final paid = await repo.recordPayment(
      pay(await readInterestSnapshot(db, 'c1'), 10192),
    );
    final res = await repo.reversePayment(
      ReversePaymentCommand(
        cid: kCid,
        snapshot: await readInterestSnapshot(db, 'c1'),
        transactionId: paid.id,
        reason: 'Cheque bounced',
        today: today,
        actor: kActor,
      ),
    );
    expect(res.balanceAfter, r(10192));
    final c = (await rawDoc(db, 'contracts/c1'))!;
    expect(c['status'], 'active');
    expect(c['closedAt'], isNull);
    expect(c['totalPaidPaise'], 0);
    for (final t in await rawAll(db, 'transactions')) {
      expect(t['contractActive'], isTrue, reason: '${t['id']}');
    }
  });

  test('reversing a payment on an open interest loan keeps it open', () async {
    final res = await repo.reversePayment(
      ReversePaymentCommand(
        cid: kCid,
        snapshot: await readInterestSnapshot(db, 'c1'),
        transactionId: 'p2',
        reason: 'Wrong loan',
        today: today,
        actor: kActor,
      ),
    );
    // Without the ₹400: principal ₹10,000, 14 Dec ₹200 + 21 Dec ₹200 +
    // 28 Dec ₹200 interest due.
    expect(res.balanceAfter, r(10600));
    expect((await rawDoc(db, 'contracts/c1'))!['status'], 'active');
  });

  test('a payment back-dated before recorded payments cannot push them into '
      'excess (combined-review defect)', () async {
    // On 10 Dec alone the payoff would be ₹10,200, but the 14 Dec ₹400
    // payment is already recorded: accepting ₹10,200 would overpay.
    await expectLater(
      repo.recordPayment(
        pay(
          await readInterestSnapshot(db, 'c1'),
          10200,
          on: day(2026, 12, 10),
        ),
      ),
      throwsA(isA<ValidationFailure>()),
    );
    expect(db.batches, isEmpty);
    expect(await rawAll(db, 'activity'), isEmpty);
  });
}
