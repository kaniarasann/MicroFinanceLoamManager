// Sprint 4 Task 8: one amount split across several of a borrower's loans.
// One atomic batch: a payment + contract increment per share (shared
// groupId), ONE combinedPaymentRecorded activity, attachments on the
// largest share; closing flips spill into later batches.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
import 'package:nordic_ledger/domain/attachments/prepared_attachment.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart';

import '../activity/activity_ledger_write_paths_test.dart'
    show expectOneActivity;
import '../contracts/interest_test_support.dart';
import 'payment_test_support.dart';

const LedgerActor _collector = LedgerActor(
  uid: 'uid-col',
  name: 'Suresh',
  deviceId: 'dev-2',
  role: Role.collector,
);

final CivilDate _today = d(2023, 11, 7);

/// Loan [id] of Anita (`b1`): [sanctionedRs] in weekly ₹10,000 rows from
/// Tue 31 Oct 2023, no upfront, with its disbursement.
Future<void> _seedUpfront(
  PathRecordingFirestore db,
  String id,
  int loanNo,
  int sanctionedRs, {
  String borrowerId = 'b1',
  ContractStatus status = ContractStatus.active,
}) async {
  final c = makeContract(
    id: id,
    loanNo: loanNo,
    sanctioned: rs(sanctionedRs),
    upfrontInput: 0,
    status: status,
  ).copyWith(borrowerId: borrowerId);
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
      ).copyWith(borrowerId: borrowerId, loanNo: loanNo),
    ],
  );
}

/// Loans #01 ₹30,000, #02 ₹20,000 and #03 ₹10,000 of Anita.
Future<void> _seedThree(PathRecordingFirestore db) async {
  await _seedUpfront(db, 'c1', 1, 30000);
  await _seedUpfront(db, 'c2', 2, 20000);
  await _seedUpfront(db, 'c3', 3, 10000);
}

PreparedAttachment _file(String id) => PreparedAttachment(
  id: id,
  localPath: '/x',
  kind: AttachmentKind.image,
  fileName: 'Photo 2023-11-07 10:00.jpg',
  sizeBytes: 1000,
);

Matcher _refused(String field, Object message) => throwsA(
  isA<ValidationFailure>()
      .having((ValidationFailure f) => f.field, 'field', field)
      .having((ValidationFailure f) => f.message, 'message', message),
);

void main() {
  late PathRecordingFirestore db;

  setUp(() => db = PathRecordingFirestore());

  PaymentRepository repo({int batchLimit = 450, CivilDate? today}) =>
      PaymentRepository(
        firestore: db,
        clock: clockAt(today ?? _today),
        commitGrace: const Duration(milliseconds: 50),
        batchLimit: batchLimit,
      );

  Future<RecordCombinedPaymentCommand> cmdFor(
    Map<String, int> sharesRs, {
    List<PreparedAttachment> attachments = const <PreparedAttachment>[],
  }) async => RecordCombinedPaymentCommand(
    cid: kCid,
    borrower: anita(),
    parts: <(ContractSnapshot, Money)>[
      for (final e in sharesRs.entries)
        (await readSnapshot(db, e.key), rs(e.value)),
    ],
    paidOn: _today,
    mode: PaymentMode.upi,
    actor: _collector,
    reference: ' UPI-77 ',
    note: 'Paid at the shop',
    attachments: attachments,
  );

  Future<List<Map<String, dynamic>>> payments(String contractId) async =>
      <Map<String, dynamic>>[
        for (final t in await rawDocs(db, 'transactions', contractId))
          if (t['type'] == 'payment') t,
      ];

  group('three loans, exact shares', () {
    test('3 payments with one groupId, 3 increments and ONE activity, all '
        'in one batch', () async {
      await _seedThree(db);
      final from = db.batches.length;
      final r = await repo().recordCombinedPayment(
        await cmdFor(<String, int>{'c1': 10000, 'c2': 5000, 'c3': 4000}),
      );

      expect(r.outcome, WriteOutcome.synced);
      expect(r.parts, hasLength(3));
      expect(r.parts.map((PaymentWriteResult p) => p.closed), <bool>[
        false,
        false,
        false,
      ]);
      expect(r.parts.map((PaymentWriteResult p) => p.balanceAfter), <Money>[
        rs(20000),
        rs(15000),
        rs(6000),
      ]);

      final sent = db.since(from);
      expect(sent, hasLength(1));
      final paths = sent.single.paths;
      expect(paths, hasLength(7));
      for (final p in r.parts) {
        expect(paths, contains('companies/$kCid/transactions/${p.id}'));
      }
      for (final c in <String>['c1', 'c2', 'c3']) {
        expect(paths, contains('companies/$kCid/contracts/$c'));
      }

      final a = await expectOneActivity(
        db,
        from,
        'transactions/${r.parts.first.id}',
      );
      expect(a['type'], 'combinedPaymentRecorded');
      expect(a['categories'], <String>['money']);

      // Exact tx shape: an ordinary payment plus the shared groupId.
      final t1 = (await payments('c1')).single;
      expect(t1.keys.toSet(), <String>{
        'id',
        'contractId',
        'borrowerId',
        'borrowerName',
        'loanNo',
        'contractActive',
        'type',
        'amountPaise',
        'paidOn',
        'mode',
        'reference',
        'note',
        'reversesTxId',
        'relatedContractId',
        'rescheduleInfo',
        'origin',
        'openingBalance',
        'groupId',
        'recordedBy',
        'recordedByName',
        'recordedAt',
        'clientRecordedAt',
        'deviceId',
        'schemaVersion',
      });
      expect(t1['groupId'], r.groupId);
      expect(t1['amountPaise'], 1000000);
      expect(t1['mode'], 'upi');
      expect(t1['reference'], 'UPI-77');
      expect(t1['note'], 'Paid at the shop');
      expect(t1['paidOn'], '2023-11-07');
      expect(t1['origin'], 'live');
      expect(t1['contractActive'], isTrue);
      expect(t1['recordedBy'], 'uid-col');
      expect(t1['recordedByName'], 'Suresh');
      expect(t1['recordedAt'], isA<Timestamp>());
      expect(t1['clientRecordedAt'], isA<Timestamp>());
      for (final c in <String>['c2', 'c3']) {
        expect((await payments(c)).single['groupId'], r.groupId);
      }

      expect((await rawContract(db, 'c1'))['totalPaidPaise'], 1000000);
      expect((await rawContract(db, 'c2'))['totalPaidPaise'], 500000);
      expect((await rawContract(db, 'c3'))['totalPaidPaise'], 400000);
      expect((await rawContract(db, 'c3'))['lastPaymentOn'], '2023-11-07');
      expect((await rawContract(db, 'c3'))['status'], 'active');
    });

    test('a zero share is ignored', () async {
      await _seedThree(db);
      final r = await repo().recordCombinedPayment(
        await cmdFor(<String, int>{'c1': 1000, 'c2': 0, 'c3': 2000}),
      );
      expect(r.parts, hasLength(2));
      expect(await payments('c2'), isEmpty);
    });

    test('a single-loan payment written alone has no groupId', () async {
      await _seedThree(db);
      await repo().recordPayment(
        RecordPaymentCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, 'c1'),
          amount: rs(1000),
          paidOn: _today,
          mode: PaymentMode.cash,
          actor: kActor,
        ),
      );
      expect((await payments('c1')).single.containsKey('groupId'), isFalse);
    });
  });

  test('a share that closes its loan: close fields in batch 1, its '
      'contractActive flips in a later batch', () async {
    await _seedThree(db);
    final from = db.batches.length;
    // 7 atomic ops fill batch 1, so the flips must spill.
    final r = await repo(batchLimit: 7).recordCombinedPayment(
      await cmdFor(<String, int>{'c1': 10000, 'c2': 5000, 'c3': 10000}),
    );
    expect(r.parts[2].closed, isTrue);
    expect(r.parts[2].balanceAfter, Money.zero);
    expect(r.parts[0].closed, isFalse);

    final sent = db.since(from);
    expect(sent.length, greaterThan(1));
    final first = sent.first;
    expect(first.writes('contracts/c3'), isTrue);
    expect(first.activity, hasLength(1));
    final c3 = await rawContract(db, 'c3');
    expect(c3['status'], 'closed');
    expect(c3['closedAt'], isA<Timestamp>());

    final later = sent.skip(1).expand((PathRecordingBatch b) => b.paths);
    expect(later, contains('companies/$kCid/installments/c3-i1'));
    expect(later, contains('companies/$kCid/transactions/tx-d-c3'));
    expect(
      later.where((String p) => p.contains('/activity/')),
      isEmpty,
      reason: 'flip batches write no activity',
    );
    expect(
      later.any((String p) => p.contains('c1') || p.contains('c2')),
      isFalse,
      reason: 'open loans are not flipped',
    );
    for (final t in await rawDocs(db, 'transactions', 'c3')) {
      expect(t['contractActive'], isFalse);
    }
    for (final i in await rawDocs(db, 'installments', 'c3')) {
      expect(i['contractActive'], isFalse);
    }

    final a = (await activityDocs(db, kCid)).single;
    expect(a['categories'], <String>['money', 'loans']);
    final parts = (a['meta'] as Map<String, dynamic>)['parts'] as List<dynamic>;
    expect((parts[2] as Map<String, dynamic>)['closes'], isTrue);
  });

  group('refusals: nothing is written', () {
    Future<void> expectNothingWritten(int from) async {
      expect(db.since(from), isEmpty);
      expect(await activityDocs(db, kCid), isEmpty);
    }

    test('a stale share above the live outstanding names the loan', () async {
      await _seedThree(db);
      // Another phone took ₹6,000 on Loan #03 since the split was made.
      await repo().recordPayment(
        RecordPaymentCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, 'c3'),
          amount: rs(6000),
          paidOn: _today,
          mode: PaymentMode.cash,
          actor: kActor,
        ),
      );
      final before = (await activityDocs(db, kCid)).length;
      final from = db.batches.length;
      await expectLater(
        repo().recordCombinedPayment(
          await cmdFor(<String, int>{'c1': 1000, 'c3': 10000}),
        ),
        _refused(
          LedgerFields.combinedShare('c3'),
          allOf(startsWith('Loan #03'), contains('outstanding')),
        ),
      );
      expect(db.since(from), isEmpty);
      expect(await activityDocs(db, kCid), hasLength(before));
      expect(await payments('c1'), isEmpty);
    });

    test('a rolled-over loan is refused', () async {
      await _seedUpfront(db, 'c1', 1, 30000);
      await _seedUpfront(db, 'c2', 2, 20000, status: ContractStatus.rolledOver);
      final from = db.batches.length;
      await expectLater(
        repo().recordCombinedPayment(
          await cmdFor(<String, int>{'c1': 1000, 'c2': 1000}),
        ),
        _refused(
          LedgerFields.combinedShare('c2'),
          allOf(startsWith('Loan #02'), contains(' was rolled over')),
        ),
      );
      await expectNothingWritten(from);
    });

    test('a cancelled loan is refused', () async {
      await _seedUpfront(db, 'c1', 1, 30000);
      await _seedUpfront(db, 'c2', 2, 20000, status: ContractStatus.cancelled);
      final from = db.batches.length;
      await expectLater(
        repo().recordCombinedPayment(
          await cmdFor(<String, int>{'c1': 1000, 'c2': 1000}),
        ),
        _refused(
          LedgerFields.combinedShare('c2'),
          allOf(
            startsWith('Loan #02'),
            endsWith(
              ': This loan is closed. Payments can no longer be recorded.',
            ),
          ),
        ),
      );
      await expectNothingWritten(from);
    });

    test("another borrower's loan is refused", () async {
      await _seedUpfront(db, 'c1', 1, 30000);
      await _seedUpfront(db, 'c2', 2, 20000, borrowerId: 'b2');
      final from = db.batches.length;
      await expectLater(
        repo().recordCombinedPayment(
          await cmdFor(<String, int>{'c1': 1000, 'c2': 1000}),
        ),
        _refused(
          LedgerFields.combinedShare('c2'),
          allOf(
            startsWith('Loan #02'),
            endsWith(" is not Anita Sharma's loan"),
          ),
        ),
      );
      await expectNothingWritten(from);
    });

    test('a single positive share is refused', () async {
      await _seedThree(db);
      final from = db.batches.length;
      await expectLater(
        repo().recordCombinedPayment(
          await cmdFor(<String, int>{'c1': 1000, 'c2': 0}),
        ),
        _refused(
          LedgerFields.combinedSplit,
          'Use Record Payment for a single loan',
        ),
      );
      await expectNothingWritten(from);
    });

    test('the same loan twice is refused', () async {
      await _seedThree(db);
      final snap = await readSnapshot(db, 'c1');
      final from = db.batches.length;
      await expectLater(
        repo().recordCombinedPayment(
          RecordCombinedPaymentCommand(
            cid: kCid,
            borrower: anita(),
            parts: <(ContractSnapshot, Money)>[
              (snap, rs(1000)),
              (snap, rs(2000)),
            ],
            paidOn: _today,
            mode: PaymentMode.cash,
            actor: kActor,
          ),
        ),
        _refused(
          LedgerFields.combinedSplit,
          allOf(startsWith('Loan #01'), endsWith(' is listed twice')),
        ),
      );
      await expectNothingWritten(from);
    });

    test('more than 50 loans is refused', () async {
      await _seedThree(db);
      final snap = await readSnapshot(db, 'c1');
      final from = db.batches.length;
      await expectLater(
        repo().recordCombinedPayment(
          RecordCombinedPaymentCommand(
            cid: kCid,
            borrower: anita(),
            parts: <(ContractSnapshot, Money)>[
              for (var i = 0; i < maxCombinedParts + 1; i++)
                (
                  ContractSnapshot(
                    contract: snap.contract.copyWith(id: 'x$i', loanNo: i),
                    installments: const <Installment>[],
                    transactions: const <LedgerTransaction>[],
                  ),
                  rs(1),
                ),
            ],
            paidOn: _today,
            mode: PaymentMode.cash,
            actor: kActor,
          ),
        ),
        _refused(LedgerFields.combinedSplit, contains('at most 50')),
      );
      await expectNothingWritten(from);
    });
  });

  test('attachments are parented on the largest share (tie: lower loan '
      'number), with the count on the activity', () async {
    await _seedThree(db);
    final from = db.batches.length;
    final r = await repo().recordCombinedPayment(
      await cmdFor(
        <String, int>{'c1': 4000, 'c3': 9000, 'c2': 9000},
        attachments: <PreparedAttachment>[_file('f1'), _file('f2')],
      ),
    );
    final sent = db.since(from);
    expect(sent, hasLength(1));
    expect(
      sent.single.paths.where((String p) => p.contains('/attachments/')),
      hasLength(2),
    );
    final c2Tx = r.parts[2].id;
    expect((await payments('c2')).single['id'], c2Tx);
    for (final id in <String>['f1', 'f2']) {
      final doc = (await db.doc('companies/$kCid/attachments/$id').get())
          .data()!;
      expect(doc['parentId'], c2Tx);
      expect(doc['contractId'], 'c2');
    }
    final a = (await activityDocs(db, kCid)).single;
    expect((a['meta'] as Map<String, dynamic>)['attachments'], 2);
  });

  test('each part reverses on its own and moves only its loan', () async {
    await _seedThree(db);
    final r = await repo().recordCombinedPayment(
      await cmdFor(<String, int>{'c1': 10000, 'c2': 5000, 'c3': 4000}),
    );
    await repo().reversePayment(
      ReversePaymentCommand(
        cid: kCid,
        snapshot: await readSnapshot(db, 'c2'),
        transactionId: r.parts[1].id,
        reason: 'Wrong loan',
        today: _today,
        actor: kActor,
      ),
    );
    expect((await rawContract(db, 'c1'))['totalPaidPaise'], 1000000);
    expect((await rawContract(db, 'c2'))['totalPaidPaise'], 0);
    expect((await rawContract(db, 'c3'))['totalPaidPaise'], 400000);
    final reversals = <Map<String, dynamic>>[
      for (final c in <String>['c1', 'c2', 'c3'])
        for (final t in await rawDocs(db, 'transactions', c))
          if (t['type'] == 'reversal') t,
    ];
    expect(reversals, hasLength(1));
    expect(reversals.single['contractId'], 'c2');
    expect(reversals.single['reversesTxId'], r.parts[1].id);
    expect((await readSnapshot(db, 'c1')).outstanding, rs(20000));
    expect((await readSnapshot(db, 'c2')).outstanding, rs(20000));
    expect((await readSnapshot(db, 'c3')).outstanding, rs(6000));
  });

  test('the loan timeline shows each part as an ordinary payment on its '
      'loan', () async {
    await _seedThree(db);
    final r = await repo().recordCombinedPayment(
      await cmdFor(<String, int>{'c1': 10000, 'c2': 5000, 'c3': 4000}),
    );
    for (final (i, c) in <String>['c1', 'c2', 'c3'].indexed) {
      final snap = await readSnapshot(db, c);
      final timeline = buildLoanTimeline(
        contract: snap.contract,
        installments: snap.installments,
        transactions: snap.transactions,
        projection: projectAny(
          contract: snap.contract,
          installments: snap.installments,
          transactions: snap.transactions,
          events: const <ContractEvent>[],
          today: _today,
        ),
        today: _today,
      );
      final pays = timeline.entries
          .where((TimelineEntry e) => e.kind == TimelineEntryKind.payment)
          .toList();
      expect(pays, hasLength(1), reason: c);
      expect(pays.single.id, r.parts[i].id);
      expect(pays.single.amount, <Money>[rs(10000), rs(5000), rs(4000)][i]);
    }
  });

  group('activity entry', () {
    test('meta shape and the raw doc keys', () async {
      await _seedThree(db);
      final r = await repo().recordCombinedPayment(
        await cmdFor(
          <String, int>{'c1': 20000, 'c2': 15000, 'c3': 10000},
          attachments: <PreparedAttachment>[_file('f1')],
        ),
      );
      final a = (await activityDocs(db, kCid)).single;
      expect(a.keys.toSet(), <String>{
        'id',
        'type',
        'categories',
        'actorUid',
        'actorName',
        'actorRole',
        'occurredAt',
        'recordedAt',
        'deviceId',
        'subjectKind',
        'subjectId',
        'subjectLabel',
        'borrowerId',
        'amountPaise',
        'mode',
        'meta',
        'schemaVersion',
      });
      expect(a['type'], 'combinedPaymentRecorded');
      expect(a['categories'], <String>['money', 'loans']);
      expect(a['actorRole'], 'collector');
      expect(a['subjectKind'], 'borrower');
      expect(a['subjectId'], 'b1');
      expect(a['borrowerId'], 'b1');
      expect(a['subjectLabel'], 'Anita Sharma');
      expect(a['amountPaise'], 4500000);
      expect(a['mode'], 'upi');
      expect(a['meta'], <String, dynamic>{
        'parts': <Map<String, dynamic>>[
          <String, dynamic>{
            'contractId': 'c1',
            'loanNo': 1,
            'amountPaise': 2000000,
            'closes': false,
          },
          <String, dynamic>{
            'contractId': 'c2',
            'loanNo': 2,
            'amountPaise': 1500000,
            'closes': false,
          },
          <String, dynamic>{
            'contractId': 'c3',
            'loanNo': 3,
            'amountPaise': 1000000,
            'closes': true,
          },
        ],
        'groupId': r.groupId,
        'paidOn': '2023-11-07',
        'attachments': 1,
      });

      final e = (await TypedRefs(
        db,
      ).activity(kCid).doc(a['id'] as String).get()).data()!;
      expect(e.type, ActivityType.combinedPaymentRecorded);
      expect(
        activitySummary(e),
        '₹45,000 across 3 loans · Anita Sharma · 1 loan closed',
      );
    });

    test('builder: summary without a closed loan; types, tone, label', () {
      final e = ActivityBuilder.combinedPaymentRecorded(
        id: 'a1',
        borrowerId: 'b1',
        borrowerName: 'Anita Sharma',
        parts: <CombinedActivityPart>[
          CombinedActivityPart(
            contractId: 'c1',
            loanNo: 1,
            amount: rs(20000),
            closes: false,
          ),
          CombinedActivityPart(
            contractId: 'c2',
            loanNo: 2,
            amount: rs(25000),
            closes: false,
          ),
        ],
        mode: PaymentMode.cash,
        paidOn: _today,
        groupId: 'g1',
        actor: const ActivityActor(
          uid: 'u',
          name: 'Ravi',
          role: Role.owner,
          deviceId: 'd',
        ),
        now: DateTime.utc(2023, 11, 7),
      );
      expect(e.categories, <ActivityCategory>[ActivityCategory.money]);
      expect(e.amount, rs(45000));
      expect(e.meta!.containsKey('attachments'), isFalse);
      expect(activitySummary(e), '₹45,000 across 2 loans · Anita Sharma');
      expect(
        ActivityType.combinedPaymentRecorded.primaryCategory,
        ActivityCategory.money,
      );
      expect(ActivityType.combinedPaymentRecorded.anyMember, isTrue);
    });
  });

  group('interest-loan share', () {
    final iToday = day(2026, 12, 28);

    Future<void> seedMixed(PathRecordingFirestore into) async {
      // Loan #01: the reference interest loan (payoff ₹10,192 on 28 Dec);
      // Loan #02: a ₹20,000 upfront loan. Both Anita's.
      await seedInterest(
        into,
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
      await TypedRefs(into).contract(kCid, 'c2').set(up);
      for (final i in scheduleFor(up)) {
        await TypedRefs(into).installment(kCid, i.id).set(i);
      }
    }

    test('the split matches Record Payment for the same amount', () async {
      // Single Record Payment on a separate store.
      final single = PathRecordingFirestore();
      await seedMixed(single);
      final one =
          await PaymentRepository(
            firestore: single,
            clock: clockAt(iToday),
            commitGrace: const Duration(milliseconds: 50),
          ).recordPayment(
            RecordPaymentCommand(
              cid: kCid,
              snapshot: await readInterestSnapshot(single, 'c1'),
              amount: r(500),
              paidOn: iToday,
              mode: PaymentMode.cash,
              actor: _collector,
            ),
          );
      final singleMeta =
          (await activityDocs(single, kCid)).single['meta']
              as Map<String, dynamic>;

      await seedMixed(db);
      final combined = await repo(today: iToday).recordCombinedPayment(
        RecordCombinedPaymentCommand(
          cid: kCid,
          borrower: anita(),
          parts: <(ContractSnapshot, Money)>[
            (await readInterestSnapshot(db, 'c1'), r(500)),
            (await readSnapshot(db, 'c2'), r(1000)),
          ],
          paidOn: iToday,
          mode: PaymentMode.cash,
          actor: _collector,
        ),
      );
      expect(combined.parts.first.balanceAfter, one.balanceAfter);
      expect(combined.parts.first.balanceAfter, r(10192 - 500));
      expect(combined.parts.first.closed, isFalse);

      final parts =
          ((await activityDocs(db, kCid)).single['meta']
                  as Map<String, dynamic>)['parts']
              as List<dynamic>;
      final interestPart = parts.first as Map<String, dynamic>;
      expect(interestPart['interestPaise'], singleMeta['interestPaise']);
      expect(interestPart['principalPaise'], singleMeta['principalPaise']);
      expect(interestPart['interestPaise'], 39200);
      expect(interestPart['principalPaise'], 10800);
      expect(
        (parts[1] as Map<String, dynamic>).containsKey('interestPaise'),
        isFalse,
      );

      // The replay after either write agrees.
      final a = (await readInterestSnapshot(single, 'c1')).interestOn(iToday)!;
      final b = (await readInterestSnapshot(db, 'c1')).interestOn(iToday)!;
      expect(b.payoff(iToday), a.payoff(iToday));
    });

    test('a share above the payoff is refused with the payoff', () async {
      await seedMixed(db);
      final from = db.batches.length;
      await expectLater(
        repo(today: iToday).recordCombinedPayment(
          RecordCombinedPaymentCommand(
            cid: kCid,
            borrower: anita(),
            parts: <(ContractSnapshot, Money)>[
              (await readInterestSnapshot(db, 'c1'), r(10193)),
              (await readSnapshot(db, 'c2'), r(1000)),
            ],
            paidOn: iToday,
            mode: PaymentMode.cash,
            actor: _collector,
          ),
        ),
        _refused(
          LedgerFields.combinedShare('c1'),
          allOf(startsWith('Loan #01'), contains('₹10,192')),
        ),
      );
      expect(db.since(from), isEmpty);
    });
  });
}
