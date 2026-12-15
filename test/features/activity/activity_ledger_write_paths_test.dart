// Sprint 9b Task 25: every ledger flow writes EXACTLY ONE activity doc, in
// the batch that carries the action's commit point; resume / finishing /
// flip-only chunks write none; the largest batches stay ≤ 450 ops.
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/chunked_batch.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/data/contract_repository.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart';
import 'package:nordic_ledger/features/rollover/data/rollover_repository.dart';

import '../../helpers/activity_recording.dart';
import '../payments/payment_test_support.dart';

const LedgerActor _collector = LedgerActor(
  uid: 'uid-col',
  name: 'Suresh',
  deviceId: 'dev-2',
  role: Role.collector,
);

/// The single activity doc written since batch [from]; asserts it is the
/// only one and that its batch also writes [commitPoint].
Future<Map<String, dynamic>> expectOneActivity(
  PathRecordingFirestore db,
  int from,
  String commitPoint,
) async {
  final sent = db.since(from);
  final withActivity = <PathRecordingBatch>[
    for (final b in sent)
      if (b.activity.isNotEmpty) b,
  ];
  expect(withActivity, hasLength(1), reason: 'exactly one batch with activity');
  final b = withActivity.single;
  expect(b.activity, hasLength(1), reason: 'exactly one activity doc');
  expect(b.writes(commitPoint), isTrue, reason: 'same batch as $commitPoint');
  for (final x in sent) {
    expect(x.ops, lessThanOrEqualTo(maxOpsPerBatch));
  }
  final id = b.activity.single.split('/').last;
  final all = await activityDocs(db, kCid);
  return all.singleWhere((Map<String, dynamic> m) => m['id'] == id);
}

void main() {
  late PathRecordingFirestore db;

  setUp(() => db = PathRecordingFirestore());

  ContractRepository contracts(CivilDate today, {int batchLimit = 450}) =>
      ContractRepository(
        firestore: db,
        clock: clockAt(today),
        commitGrace: const Duration(milliseconds: 50),
        batchLimit: batchLimit,
        resumeGrace: const Duration(milliseconds: 200),
      );
  PaymentRepository payments(CivilDate today, {int batchLimit = 450}) =>
      PaymentRepository(
        firestore: db,
        clock: clockAt(today),
        commitGrace: const Duration(milliseconds: 50),
        batchLimit: batchLimit,
      );

  group('loans', () {
    test('create: one loanCreated in the create batch; a 366-row daily '
        'loan is 370 ops', () async {
      await seedCompany(db);
      final from = db.batches.length;
      final r = await contracts(d(2026, 11, 30)).createContract(
        CreateContractCommand(
          cid: kCid,
          borrower: anita(),
          sanctioned: rs(36600),
          upfrontMode: UpfrontMode.flat,
          upfrontInput: 0,
          installmentAmount: rs(100),
          frequency: Frequency.daily,
          firstDueDate: d(2026, 12, 1),
          disbursedOn: d(2026, 11, 30),
          cachedNextLoanNo: 3,
          actor: kActor,
        ),
      );
      final a = await expectOneActivity(db, from, 'contracts/${r.id}');
      expect(db.since(from).single.ops, 370);
      expect(a['type'], 'loanCreated');
      expect(a['categories'], <String>['loans']);
      expect(a['actorUid'], kOwnerUid);
      expect(a['actorRole'], 'owner');
      expect(a['contractId'], r.id);
      expect(a['loanNo'], 4);
      expect(a['amountPaise'], 3660000);
      expect(a['subjectLabel'], 'Loan #04 · Anita Sharma');
    });

    test('onboard: one loanOnboarded in batch 1 (450 ops at the cap); the '
        'resumed batches write none', () async {
      await seedCompany(db);
      final today = d(2026, 11, 24);
      final repo = contracts(today);
      final schedule = generateSchedule(
        sanctioned: rs(36600),
        installmentAmount: rs(100),
        frequency: Frequency.daily,
        firstDueDate: today.addDays(-399),
      );
      final past = <PastPaymentInput>[
        for (final row in schedule.take(300))
          PastPaymentInput(
            paidOn: row.dueDate,
            amount: rs(100),
            mode: PaymentMode.cash,
          ),
      ];
      final from = db.batches.length;
      final r = await repo.onboardContract(
        OnboardContractCommand(
          cid: kCid,
          borrower: anita(),
          sanctioned: rs(36600),
          upfrontMode: UpfrontMode.flat,
          upfrontInput: 0,
          installmentAmount: rs(100),
          frequency: Frequency.daily,
          firstDueDate: today.addDays(-399),
          disbursedOn: today.addDays(-400),
          cachedNextLoanNo: 3,
          actor: kActor,
          role: Role.owner,
          today: today,
          pastPayments: past,
        ),
      );
      final a = await expectOneActivity(db, from, 'contracts/${r.id}');
      expect(db.since(from).single.ops, 450);
      expect(a['type'], 'loanOnboarded');
      expect(a['meta'], <String, dynamic>{
        'paymentCount': 300,
        'onboardedTotalPaise': 3000000,
        'disbursedOn': today.addDays(-400).toString(),
      });

      final resumeFrom = db.batches.length;
      final out = await repo.resumeOnboarding(
        ResumeOnboardingCommand(
          cid: kCid,
          contractId: r.id,
          actor: kActor,
          role: Role.owner,
        ),
      );
      expect(out, ResumeOutcome.complete);
      expect(db.since(resumeFrom), isNotEmpty);
      expect(
        db.since(resumeFrom).expand((PathRecordingBatch b) => b.activity),
        isEmpty,
      );
      expect(await activityDocs(db, kCid), hasLength(1));
    });

    test('rollover: one loanRolledOver (loans + money) next to the old '
        'contract status', () async {
      final old = makeContract().copyWith(totalPaid: rs(82000));
      await seedLoan(
        db,
        old,
        txs: <LedgerTransaction>[
          tx(
            'c1',
            rs(93000),
            d(2023, 10, 24),
            type: TxType.disbursement,
            id: 'tx-d',
          ),
          tx('c1', rs(82000), d(2023, 11, 28), id: 'tx-p1'),
        ],
      );
      final snap = await readSnapshot(db, 'c1');
      final from = db.batches.length;
      final r =
          await RolloverRepository(
            firestore: db,
            clock: clockAt(d(2023, 12, 5)),
            commitGrace: const Duration(milliseconds: 50),
          ).rollover(
            RolloverCommand(
              cid: kCid,
              old: snap,
              sanctioned: rs(100000),
              upfrontMode: UpfrontMode.flat,
              upfrontInput: rs(7000).paise,
              installmentAmount: rs(10000),
              frequency: Frequency.weekly,
              preferredWeekday: 2,
              firstDueDate: d(2023, 12, 12),
              disbursedOn: d(2023, 12, 5),
              cachedNextLoanNo: 3,
              actor: kActor,
            ),
          );
      final a = await expectOneActivity(db, from, 'contracts/c1');
      expect(db.since(from).first.writes('contracts/${r.id}'), isTrue);
      expect(a['type'], 'loanRolledOver');
      expect(a['categories'], <String>['loans', 'money']);
      expect(a['amountPaise'], 7500000);
      expect(a['meta'], <String, dynamic>{
        'newContractId': r.id,
        'newLoanNo': 4,
        'netCashPaise': 7500000,
        'settledPaise': 1800000,
      });
    });

    test('cancel loan: one loanCancelled with the reason, in batch 1 even '
        'when flips spill', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final from = db.batches.length;
      await payments(d(2023, 11, 7), batchLimit: 3).cancelLoan(
        CancelLoanCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, 'c1'),
          reason: ' Entered by mistake ',
          actor: kActor,
          role: Role.owner,
        ),
      );
      expect(db.since(from), hasLength(2));
      final a = await expectOneActivity(db, from, 'contracts/c1');
      expect(db.since(from).first.activity, hasLength(1));
      expect(a['type'], 'loanCancelled');
      expect(a['reason'], 'Entered by mistake');
      expect(a['meta'], <String, dynamic>{'origin': 'standard'});
    });
  });

  group('money', () {
    test('payment by a collector: one paymentRecorded; a closing payment '
        'adds the loans category', () async {
      final l = smallLoan(paidRs: 20000);
      await seedLoan(db, l.contract, txs: l.txs);
      final repo = payments(d(2023, 11, 7));
      var from = db.batches.length;
      final r = await repo.recordPayment(
        RecordPaymentCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, 'c1'),
          amount: rs(4000),
          paidOn: d(2023, 11, 7),
          mode: PaymentMode.upi,
          actor: _collector,
        ),
      );
      var a = await expectOneActivity(db, from, 'transactions/${r.id}');
      expect(a['type'], 'paymentRecorded');
      expect(a['categories'], <String>['money']);
      expect(a['actorRole'], 'collector');
      expect(a['actorUid'], 'uid-col');
      expect(a['amountPaise'], 400000);
      expect(a['mode'], 'upi');
      expect((a['meta'] as Map<String, dynamic>)['txId'], r.id);

      from = db.batches.length;
      final close = await repo.recordPayment(
        RecordPaymentCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, 'c1'),
          amount: rs(6000),
          paidOn: d(2023, 11, 7),
          mode: PaymentMode.cash,
          actor: _collector,
        ),
      );
      expect(close.closed, isTrue);
      a = await expectOneActivity(db, from, 'transactions/${close.id}');
      expect(a['categories'], <String>['money', 'loans']);
      expect((a['meta'] as Map<String, dynamic>)['closesLoan'], true);
    });

    test(
      'an offline payment queues its activity doc in the same batch',
      () async {
        final l = smallLoan();
        await seedLoan(db, l.contract, txs: l.txs);
        db.offline = true;
        final from = db.batches.length;
        final r = await payments(d(2023, 11, 7)).recordPayment(
          RecordPaymentCommand(
            cid: kCid,
            snapshot: await readSnapshot(db, 'c1'),
            amount: rs(1000),
            paidOn: d(2023, 11, 7),
            mode: PaymentMode.cash,
            actor: kActor,
          ),
        );
        expect(r.outcome, WriteOutcome.queued);
        final a = await expectOneActivity(db, from, 'transactions/${r.id}');
        expect(a['type'], 'paymentRecorded');
      },
    );

    test('reversal: one paymentReversed with the reason and mode', () async {
      final l = smallLoan(paidRs: 10000);
      await seedLoan(db, l.contract, txs: l.txs);
      final from = db.batches.length;
      final r = await payments(d(2023, 11, 7)).reversePayment(
        ReversePaymentCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, 'c1'),
          transactionId: 'tx-p1',
          reason: 'Wrong loan',
          today: d(2023, 11, 7),
          actor: kActor,
        ),
      );
      final a = await expectOneActivity(db, from, 'transactions/${r.id}');
      expect(a['type'], 'paymentReversed');
      expect(a['reason'], 'Wrong loan');
      expect(a['mode'], 'upi');
      expect(a['amountPaise'], 1000000);
      expect((a['meta'] as Map<String, dynamic>)['reversesTxId'], 'tx-p1');
    });

    test(
      'waiver: one waiverRecorded (money + loans) with the reason',
      () async {
        final l = smallLoan(paidRs: 20000);
        await seedLoan(db, l.contract, txs: l.txs);
        final from = db.batches.length;
        final r = await payments(d(2023, 11, 7)).closeWithWaiver(
          CloseWithWaiverCommand(
            cid: kCid,
            snapshot: await readSnapshot(db, 'c1'),
            cashAmount: rs(8000),
            waiverAmount: rs(2000),
            reason: 'Hardship',
            paidOn: d(2023, 11, 7),
            mode: PaymentMode.cash,
            actor: kActor,
            role: Role.owner,
          ),
        );
        final a = await expectOneActivity(
          db,
          from,
          'transactions/${r.waiverId}',
        );
        expect(a['type'], 'waiverRecorded');
        expect(a['categories'], <String>['money', 'loans']);
        expect(a['amountPaise'], 200000);
        expect(a['reason'], 'Hardship');
        expect((a['meta'] as Map<String, dynamic>)['cashPaise'], 800000);
      },
    );
  });

  group('onboarded money and cancel', () {
    final today = d(2026, 11, 24);
    List<PastPaymentInput> opening(int rupees) => spreadOpeningTotal(
      schedule: generateSchedule(
        sanctioned: rs(100000),
        installmentAmount: rs(10000),
        frequency: Frequency.weekly,
        firstDueDate: d(2026, 9, 1),
        preferredWeekday: 2,
      ),
      total: rs(rupees),
      mode: PaymentMode.cash,
      disbursedOn: d(2026, 8, 25),
      today: today,
    );
    Future<String> onboard(List<PastPaymentInput> past) async {
      await seedCompany(db);
      return (await contracts(today).onboardContract(
        OnboardContractCommand(
          cid: kCid,
          borrower: anita(),
          sanctioned: rs(100000),
          upfrontMode: UpfrontMode.flat,
          upfrontInput: 0,
          installmentAmount: rs(10000),
          frequency: Frequency.weekly,
          preferredWeekday: 2,
          firstDueDate: d(2026, 9, 1),
          disbursedOn: d(2026, 8, 25),
          cachedNextLoanNo: 3,
          actor: kActor,
          role: Role.owner,
          today: today,
          pastPayments: past,
        ),
      )).id;
    }

    test('opening-balance reversal: one entry in batch 1 across several '
        'batches', () async {
      final id = await onboard(opening(30000));
      final snap = await readSnapshot(db, id);
      final from = db.batches.length;
      await PaymentRepository(
        firestore: db,
        clock: clockAt(today),
        commitGrace: const Duration(milliseconds: 50),
        batchLimit: 3,
      ).reverseOpeningBalance(
        ReverseOpeningCommand(
          cid: kCid,
          snapshot: snap,
          reason: 'Wrong total',
          actor: kActor,
          role: Role.owner,
        ),
      );
      expect(db.since(from).length, greaterThan(1));
      final a = await expectOneActivity(db, from, 'contracts/$id');
      expect(db.since(from).first.activity, hasLength(1));
      expect(a['type'], 'openingBalanceReversed');
      expect(a['amountPaise'], 3000000);
      expect(a['reason'], 'Wrong total');
      expect(
        (a['meta'] as Map<String, dynamic>)['reversedCount'],
        unreversedOpeningBalance(snap).length,
      );
    });

    test('onboarding repair: one onboardingRepaired', () async {
      final id = await onboard(opening(30000));
      // Drop one landed onboarding payment, as if its batch never synced.
      final snap = await readSnapshot(db, id);
      final pays = onboardingPayments(snap);
      final missing = pays.last;
      await db.doc('companies/$kCid/transactions/${missing.id}').delete();
      final from = db.batches.length;
      final r = await payments(today).addOnboardingPayment(
        AddOnboardingPaymentCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, id),
          amount: missing.amount,
          paidOn: missing.paidOn,
          mode: PaymentMode.cash,
          actor: kActor,
          role: Role.owner,
          openingBalance: true,
        ),
      );
      final a = await expectOneActivity(db, from, 'transactions/${r.id}');
      expect(a['type'], 'onboardingRepaired');
      expect(a['amountPaise'], missing.amount.paise);
    });

    test('cancel onboarded: one loanCancelled in the same batch as the '
        'status; finishing writes none', () async {
      final id = await onboard(opening(30000));
      final from = db.batches.length;
      await payments(today, batchLimit: 3).cancelOnboardedLoan(
        CancelOnboardedCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, id),
          reason: 'Wrong borrower',
          actor: kActor,
          role: Role.owner,
        ),
      );
      final a = await expectOneActivity(db, from, 'contracts/$id');
      final statusBatch = db
          .since(from)
          .singleWhere((PathRecordingBatch b) => b.activity.isNotEmpty);
      // The status op is first in its batch, the activity right after.
      expect(statusBatch.paths.first, 'companies/$kCid/contracts/$id');
      expect(statusBatch.paths[1], statusBatch.activity.single);
      expect(a['type'], 'loanCancelled');
      expect(a['reason'], 'Wrong borrower');
      expect((a['meta'] as Map<String, dynamic>)['origin'], 'onboarded');

      // "Finish cancelling" (contract already cancelled, a payment left
      // unreversed): reversals only, no second entry.
      final snap = await readSnapshot(db, id);
      final p = onboardingPayments(snap).first;
      final rev = snap.transactions.firstWhere(
        (LedgerTransaction t) => t.reversesTxId == p.id,
      );
      await db.doc('companies/$kCid/transactions/${rev.id}').delete();
      final again = db.batches.length;
      await payments(today).cancelOnboardedLoan(
        CancelOnboardedCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, id),
          reason: 'Finish',
          actor: kActor,
          role: Role.owner,
        ),
      );
      expect(db.since(again), isNotEmpty);
      expect(
        db.since(again).expand((PathRecordingBatch b) => b.activity),
        isEmpty,
      );
      expect(await activityDocs(db, kCid), hasLength(2)); // onboard + cancel
    });
  });

  test('reschedule (collector): one installmentRescheduled with the due '
      'date before → after and the amount', () async {
    final seed = stitchSeed();
    await seedCompany(db);
    final c = seed.contracts.single;
    await seedLoan(db, c, txs: seed.transactions);
    final src = scheduleFor(c)[4];
    final from = db.batches.length;
    final r = await contracts(kStitchToday).reschedule(
      RescheduleCommand(
        cid: kCid,
        source: src,
        amount: rs(4000),
        newDueDate: d(2023, 12, 8),
        remaining: rs(10000),
        maxSeq: 10,
        today: kStitchToday,
        actor: _collector,
      ),
    );
    final a = await expectOneActivity(db, from, 'installments/${r.id}');
    expect(a['type'], 'installmentRescheduled');
    expect(a['categories'], <String>['borrowers']);
    expect(a['actorRole'], 'collector');
    expect(a['amountPaise'], 400000);
    expect(a['changes'], <Map<String, dynamic>>[
      <String, dynamic>{
        'field': 'Due date',
        'before': formatCivilDate(src.dueDate),
        'after': '8 Dec 2023',
      },
    ]);
  });
}
