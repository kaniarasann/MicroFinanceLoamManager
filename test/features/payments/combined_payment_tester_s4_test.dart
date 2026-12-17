// Sprint 4 Tester: edge cases of the combined payment write the team's own
// tests do not cover (pay off everything, mixed interest + upfront closing,
// paise, promises judged per loan, reversing a closing part).
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart';

import '../contracts/interest_test_support.dart';
import 'payment_test_support.dart';

final CivilDate _today = d(2023, 11, 7);

Future<void> _seedUpfront(
  PathRecordingFirestore db,
  String id,
  int loanNo,
  int sanctionedRs,
) async {
  final c = makeContract(
    id: id,
    loanNo: loanNo,
    sanctioned: rs(sanctionedRs),
    upfrontInput: 0,
  ).copyWith(borrowerId: 'b1');
  await seedLoan(
    db,
    c,
    txs: <LedgerTransaction>[
      tx(
        id,
        rs(sanctionedRs),
        d(2023, 10, 24),
        type: TxType.disbursement,
        id: 'tx-d-$id',
      ).copyWith(borrowerId: 'b1', loanNo: loanNo),
    ],
  );
}

Promise _promise(String id, String contractId, int loanNo, Money amount) =>
    Promise(
      id: id,
      type: PromiseType.promise,
      contractId: contractId,
      borrowerId: 'b1',
      loanNo: loanNo,
      promisedOn: d(2023, 11, 9),
      amount: amount,
      recordedOnDate: d(2023, 11, 6),
      activityId: 'a-$id',
      recordedBy: 'u',
      recordedByName: 'Ravi',
      clientRecordedAt: DateTime.utc(2023, 11, 6),
    );

void main() {
  late PathRecordingFirestore db;
  setUp(() => db = PathRecordingFirestore());

  PaymentRepository repo({CivilDate? today}) => PaymentRepository(
    firestore: db,
    clock: clockAt(today ?? _today),
    commitGrace: const Duration(milliseconds: 50),
  );

  Future<RecordCombinedPaymentCommand> cmd(
    Map<String, Money> shares, {
    CivilDate? paidOn,
  }) async => RecordCombinedPaymentCommand(
    cid: kCid,
    borrower: anita(),
    parts: <(ContractSnapshot, Money)>[
      for (final e in shares.entries) (await readSnapshot(db, e.key), e.value),
    ],
    paidOn: paidOn ?? _today,
    mode: PaymentMode.cash,
    actor: kActor,
  );

  test('T1 amount = Σ caps pays off and closes every loan, one activity '
      'with categories money+loans', () async {
    await _seedUpfront(db, 'c1', 1, 30000);
    await _seedUpfront(db, 'c2', 2, 20000);
    await _seedUpfront(db, 'c3', 3, 10000);
    final dues = <CombinedLoanDue>[];
    for (final id in <String>['c1', 'c2', 'c3']) {
      final s = await readSnapshot(db, id);
      dues.add(
        combinedLoanDueFor(
          contract: s.contract,
          installments: s.installments,
          transactions: s.transactions,
          events: const <ContractEvent>[],
          paidOn: _today,
        ),
      );
    }
    final caps = <String, Money>{for (final l in dues) l.contractId: l.cap};
    expect(caps.values, <Money>[rs(30000), rs(20000), rs(10000)]);
    // Σ caps is accepted by the sheet's validation.
    expect(validateCombinedSplit(dues, rs(60000), caps), isEmpty);
    final r = await repo().recordCombinedPayment(await cmd(caps));
    expect(r.parts.every((PaymentWriteResult p) => p.closed), isTrue);
    expect(
      r.parts.every((PaymentWriteResult p) => p.balanceAfter.isZero),
      isTrue,
    );
    for (final id in <String>['c1', 'c2', 'c3']) {
      expect((await rawContract(db, id))['status'], 'closed');
      for (final t in await rawDocs(db, 'transactions', id)) {
        expect(t['contractActive'], isFalse, reason: id);
      }
      for (final i in await rawDocs(db, 'installments', id)) {
        expect(i['contractActive'], isFalse, reason: id);
      }
    }
    final acts = await activityDocs(db, kCid);
    expect(acts, hasLength(1));
    expect(acts.single['categories'], <String>['money', 'loans']);
    expect(acts.single['amountPaise'], 6000000);
    // One paisa over Σ caps is blocked in validation.
    expect(
      validateCombinedSplit(
        dues,
        rs(60000) + const Money(1),
        caps,
      ).map((ValidationError e) => e.field),
      contains(LedgerFields.amount),
    );
  });

  test('T2 paise shares: exact paise on each tx, increment and activity '
      'total; one closes while another stays partial', () async {
    await _seedUpfront(db, 'c1', 1, 30000);
    await _seedUpfront(db, 'c2', 2, 20000);
    final r = await repo().recordCombinedPayment(
      await cmd(<String, Money>{
        'c1': const Money(1234567), // ₹12,345.67 partial
        'c2': rs(20000), // closes
      }),
    );
    expect(r.parts[0].closed, isFalse);
    expect(r.parts[0].balanceAfter, const Money(3000000 - 1234567));
    expect(r.parts[1].closed, isTrue);
    expect((await rawContract(db, 'c1'))['totalPaidPaise'], 1234567);
    expect((await rawContract(db, 'c1'))['status'], 'active');
    expect((await rawContract(db, 'c2'))['status'], 'closed');
    final a = (await activityDocs(db, kCid)).single;
    expect(a['amountPaise'], 1234567 + 2000000);
    final c1Txs = await rawDocs(db, 'transactions', 'c1');
    expect(
      c1Txs.every((Map<String, dynamic> t) => t['contractActive'] == true),
      isTrue,
      reason: 'the partial loan is not flipped',
    );
  });

  test('T3 interest payoff + upfront payoff in one payment closes both, '
      'interest split on its part only', () async {
    final iToday = day(2026, 12, 28);
    await seedInterest(
      db,
      interestLoan().copyWith(borrowerId: 'b1'),
      txs: referenceTxs(),
    );
    final up = makeContract(
      id: 'c2',
      loanNo: 2,
      sanctioned: rs(20000),
      upfrontInput: 0,
      firstDue: day(2026, 12, 8),
      disbursedOn: day(2026, 12, 1),
    ).copyWith(borrowerId: 'b1');
    await TypedRefs(db).contract(kCid, 'c2').set(up);
    for (final i in scheduleFor(up)) {
      await TypedRefs(db).installment(kCid, i.id).set(i);
    }
    final si = await readInterestSnapshot(db, 'c1');
    final due = combinedLoanDueFor(
      contract: si.contract,
      installments: const <Installment>[],
      transactions: si.transactions,
      events: si.events,
      paidOn: iToday,
    );
    expect(due.cap, r(10192), reason: 'cap = payoff on paidOn');
    expect(due.isInterest, isTrue);
    final res = await repo(today: iToday).recordCombinedPayment(
      RecordCombinedPaymentCommand(
        cid: kCid,
        borrower: anita(),
        parts: <(ContractSnapshot, Money)>[
          (si, r(10192)),
          (await readSnapshot(db, 'c2'), rs(20000)),
        ],
        paidOn: iToday,
        mode: PaymentMode.cash,
        actor: kActor,
      ),
    );
    expect(res.parts.map((PaymentWriteResult p) => p.closed), <bool>[
      true,
      true,
    ]);
    expect((await rawContract(db, 'c1'))['status'], 'closed');
    expect((await rawContract(db, 'c2'))['status'], 'closed');
    final parts =
        ((await activityDocs(db, kCid)).single['meta']
                as Map<String, dynamic>)['parts']
            as List<dynamic>;
    final ip = parts[0] as Map<String, dynamic>;
    expect(
      (ip['interestPaise'] as int) + (ip['principalPaise'] as int),
      1019200,
    );
    expect(ip['closes'], isTrue);
    expect(
      (parts[1] as Map<String, dynamic>).containsKey('interestPaise'),
      isFalse,
    );
  });

  test('T4 promises judged per loan: the share on the promised loan keeps '
      'it, a short share on another leaves its promise open', () async {
    await _seedUpfront(db, 'c1', 1, 30000);
    await _seedUpfront(db, 'c2', 2, 20000);
    await repo().recordCombinedPayment(
      await cmd(<String, Money>{'c1': rs(4000), 'c2': rs(5000)}),
    );
    final s1 = await readSnapshot(db, 'c1');
    final s2 = await readSnapshot(db, 'c2');
    final all = <LedgerTransaction>[...s1.transactions, ...s2.transactions];
    final p1 = _promise('p1', 'c1', 1, rs(5000));
    final p2 = _promise('p2', 'c2', 2, rs(5000));
    final o2 = promiseOutcomesFor('c2', <Promise>[p1, p2], all, _today);
    expect(o2.outcomes['p2'], PromiseOutcome.kept);
    expect(o2.collectedAgainst['p2'], rs(5000));
    final o1 = promiseOutcomesFor('c1', <Promise>[p1, p2], all, _today);
    expect(o1.outcomes['p1'], PromiseOutcome.open);
    expect(
      o1.collectedAgainst['p1'],
      rs(4000),
      reason: "c2's share never counts for c1's promise",
    );
  });

  test('T5 reversing the part that closed its loan reopens only that loan; '
      'the other part and the combined activity stay', () async {
    await _seedUpfront(db, 'c1', 1, 30000);
    await _seedUpfront(db, 'c2', 2, 20000);
    final res = await repo().recordCombinedPayment(
      await cmd(<String, Money>{'c1': rs(10000), 'c2': rs(20000)}),
    );
    expect(res.parts[1].closed, isTrue);
    await repo().reversePayment(
      ReversePaymentCommand(
        cid: kCid,
        snapshot: await readSnapshot(db, 'c2'),
        transactionId: res.parts[1].id,
        reason: 'Wrong loan',
        today: _today,
        actor: kActor,
      ),
    );
    final c2 = await rawContract(db, 'c2');
    expect(c2['totalPaidPaise'], 0);
    expect(c2['status'], 'active', reason: 'reversal reopens the loan');
    expect((await rawContract(db, 'c1'))['totalPaidPaise'], 1000000);
    final c1Pay = (await rawDocs(
      db,
      'transactions',
      'c1',
    )).where((Map<String, dynamic> t) => t['type'] == 'payment').single;
    expect(c1Pay['groupId'], res.groupId);
    final acts = await activityDocs(db, kCid);
    expect(
      acts.where(
        (Map<String, dynamic> a) => a['type'] == 'combinedPaymentRecorded',
      ),
      hasLength(1),
      reason: 'the combined entry is immutable and stays',
    );
    expect(acts, hasLength(2), reason: 'plus exactly one reversal entry');
    // Projection of the reopened loan is back to fully due.
    final s2 = await readSnapshot(db, 'c2');
    expect(s2.outstanding, rs(20000));
    final p = projectAny(
      contract: s2.contract,
      installments: s2.installments,
      transactions: s2.transactions,
      events: const <ContractEvent>[],
      today: _today,
    );
    expect(promisableAmount(p), rs(20000));
  });

  test('T6 failure: a share over one loan\'s cap refuses the whole payment '
      '(no part of the other loan is written)', () async {
    await _seedUpfront(db, 'c1', 1, 30000);
    await _seedUpfront(db, 'c2', 2, 20000);
    final from = db.batches.length;
    await expectLater(
      repo().recordCombinedPayment(
        await cmd(<String, Money>{
          'c1': rs(1000),
          'c2': rs(20000) + const Money(1),
        }),
      ),
      throwsA(
        isA<ValidationFailure>().having(
          (ValidationFailure f) => f.field,
          'field',
          LedgerFields.combinedShare('c2'),
        ),
      ),
    );
    expect(db.since(from), isEmpty);
    expect(await activityDocs(db, kCid), isEmpty);
  });

  test('T7 suggested split on a back date: dues recompute for that date', () {
    // Pure: two loans with weekly rows; on 31 Oct only the first row is due,
    // on 7 Nov two rows are due.
    final c = makeContract(
      id: 'c1',
      loanNo: 1,
      sanctioned: rs(30000),
      upfrontInput: 0,
    );
    final inst = scheduleFor(c);
    final on31 = combinedLoanDueFor(
      contract: c,
      installments: inst,
      transactions: const <LedgerTransaction>[],
      events: const <ContractEvent>[],
      paidOn: d(2023, 10, 31),
    );
    final on7 = combinedLoanDueFor(
      contract: c,
      installments: inst,
      transactions: const <LedgerTransaction>[],
      events: const <ContractEvent>[],
      paidOn: d(2023, 11, 7),
    );
    expect(on31.dueNow, rs(10000));
    expect(on7.dueNow, rs(20000));
    expect(on31.oldestDueDate, d(2023, 10, 31));
  });
}
