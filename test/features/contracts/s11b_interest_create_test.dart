import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/data/contract_repository.dart';
import 'package:nordic_ledger/features/rollover/data/rollover_repository.dart';

import 'interest_test_support.dart';

/// Timestamps are checked for type, then dropped from exact-map checks.
Map<String, dynamic> withoutTimes(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    expect(m[k], isA<Timestamp>(), reason: k);
  }
  return <String, dynamic>{...m}
    ..removeWhere((String k, _) => keys.contains(k));
}

void main() {
  late PathRecordingFirestore db;
  late ContractRepository repo;

  setUp(() async {
    db = PathRecordingFirestore();
    repo = ContractRepository(
      firestore: db,
      clock: clockAt(day(2026, 11, 30)),
      uuid: SeqUuid(),
    );
    await seedCompany(db);
  });

  CreateInterestLoanCommand cmd({
    RepaymentStyle style = RepaymentStyle.openEnded,
    int? pppRs,
    int rateBps = 200,
    int sanctionedRs = 10000,
    int feeInput = 20000,
    Frequency frequency = Frequency.weekly,
    int? weekday = 1,
    List<int>? monthDays,
    int? everyNWeeks,
    LedgerActor actor = kActor,
    CivilDate? firstDue,
  }) => CreateInterestLoanCommand(
    cid: kCid,
    borrower: anita(),
    sanctioned: r(sanctionedRs),
    feeInput: feeInput,
    interestRateBps: rateBps,
    repaymentStyle: style,
    principalPerPeriod: pppRs == null ? null : r(pppRs),
    frequency: frequency,
    preferredWeekday: weekday,
    preferredMonthDay: 15, // ignored unless monthly
    scheduleMonthDays: monthDays,
    everyNWeeks: everyNWeeks,
    firstDueDate: firstDue ?? day(2026, 12, 7),
    disbursedOn: day(2026, 11, 30),
    cachedNextLoanNo: 3,
    actor: actor,
    notes: '  ',
    purpose: 'Shop stock',
  );

  group('createInterestLoan', () {
    test('open-ended: one batch with contract, disbursement, counter and '
        'activity; exact maps', () async {
      final r0 = await repo.createInterestLoan(cmd());
      expect(r0.outcome, WriteOutcome.synced);
      expect(r0.id, 'id-0');

      final batches = db.since(0);
      expect(batches, hasLength(1));
      expect(batches.single.paths, <String>[
        'companies/$kCid/contracts/id-0',
        'companies/$kCid/transactions/id-1',
        'companies/$kCid',
        'companies/$kCid/activity/id-2',
      ]);

      final c = withoutTimes((await rawDoc(db, 'contracts/id-0'))!, <String>[
        'createdAt',
        'updatedAt',
      ]);
      expect(c, <String, dynamic>{
        'borrowerId': 'b1',
        'borrowerName': 'Anita Sharma',
        'borrowerPhoneE164': '+919845012890',
        'loanNo': 4,
        'purpose': 'Shop stock',
        'status': 'active',
        'kind': 'interest',
        'interestRateBps': 200,
        'repaymentStyle': 'openEnded',
        'origin': 'standard',
        'onboardedOn': null,
        'previousRef': null,
        'onboardedPaymentCount': null,
        'onboardedTotalPaise': null,
        'sanctionedPaise': 1000000,
        'upfrontMode': 'flat',
        'upfrontInput': 20000,
        'upfrontPaise': 20000,
        'netDisbursedPaise': 980000,
        'frequency': 'weekly',
        'preferredWeekday': 1,
        'preferredMonthDay': null,
        'installmentPaise': 20000,
        'baseInstallmentCount': 0,
        'firstDueDate': '2026-12-07',
        'disbursedOn': '2026-11-30',
        'guarantor': null,
        'notes': null,
        'totalPaidPaise': 0,
        'totalWaivedPaise': 0,
        'lastPaymentOn': null,
        'closedAt': null,
        'rolledOverFromContractId': null,
        'rolledOverToContractId': null,
        'rolloverSettledPaise': null,
        'cancelledBy': null,
        'cancelledByName': null,
        'cancelledReason': null,
        'createdBy': kOwnerUid,
        'schemaVersion': 1,
      });
      // No installment docs for an interest loan.
      expect(await rawAll(db, 'installments'), isEmpty);

      final t = withoutTimes((await rawDoc(db, 'transactions/id-1'))!, <String>[
        'recordedAt',
        'clientRecordedAt',
      ]);
      expect(t['type'], 'disbursement');
      expect(t['amountPaise'], 980000);
      expect(t['paidOn'], '2026-11-30');
      expect(t['contractId'], 'id-0');
      expect(t['contractActive'], isTrue);
      expect(t['recordedBy'], kOwnerUid);
      expect(t['recordedByName'], 'Ravi');
      expect(t['deviceId'], 'dev-1');

      final a = (await rawDoc(db, 'activity/id-2'))!;
      expect(a['type'], 'loanCreated');
      expect(a['amountPaise'], 980000);
      expect(a['meta'], <String, dynamic>{
        'sanctionedPaise': 1000000,
        'disbursedOn': '2026-11-30',
        'kind': 'interest',
        'rateBps': 200,
        'style': 'openEnded',
      });
      final company = (await db.doc('companies/$kCid').get()).data()!;
      expect(company['nextLoanNo'], 4);
    });

    test('fixed principal: first due I₁ + Q₁, period count, '
        'principalPerPeriodPaise', () async {
      await repo.createInterestLoan(
        cmd(style: RepaymentStyle.fixedPrincipal, pppRs: 3000),
      );
      final c = (await rawDoc(db, 'contracts/id-0'))!;
      expect(c['repaymentStyle'], 'fixedPrincipal');
      expect(c['principalPerPeriodPaise'], 300000);
      // ₹200 interest + ₹3,000 principal; ⌈10,000 ÷ 3,000⌉ = 4 periods.
      expect(c['installmentPaise'], 320000);
      expect(c['baseInstallmentCount'], 4);
      final a = (await rawDoc(db, 'activity/id-2'))!;
      expect((a['meta'] as Map<String, dynamic>)['style'], 'fixedPrincipal');
    });

    test(
      'first due date is anchored to the period (Wed → next Monday)',
      () async {
        await repo.createInterestLoan(cmd(firstDue: day(2026, 12, 2)));
        expect(
          (await rawDoc(db, 'contracts/id-0'))!['firstDueDate'],
          '2026-12-07',
        );
      },
    );

    test('semi-monthly and custom store only their anchors', () async {
      await repo.createInterestLoan(
        cmd(frequency: Frequency.semiMonthly, monthDays: <int>[1, 16]),
      );
      final s = (await rawDoc(db, 'contracts/id-0'))!;
      expect(s['frequency'], 'semimonthly');
      expect(s['scheduleMonthDays'], <int>[1, 16]);
      expect(s['preferredWeekday'], isNull);
      expect(s.containsKey('everyNWeeks'), isFalse);
      expect(s['firstDueDate'], '2026-12-16');

      await repo.createInterestLoan(
        cmd(frequency: Frequency.custom, everyNWeeks: 2, weekday: 5),
      );
      final c = (await rawDoc(db, 'contracts/id-3'))!;
      expect(c['frequency'], 'custom');
      expect(c['everyNWeeks'], 2);
      expect(c['preferredWeekday'], 5);
      expect(c.containsKey('scheduleMonthDays'), isFalse);
      expect(c['firstDueDate'], '2026-12-11');
    });

    Future<void> refused(CreateInterestLoanCommand c, String field) async {
      await expectLater(
        repo.createInterestLoan(c),
        throwsA(
          isA<ValidationFailure>().having(
            (ValidationFailure f) => f.field,
            'field',
            field,
          ),
        ),
      );
      expect(db.batches, isEmpty);
      expect(await rawAll(db, 'contracts'), isEmpty);
    }

    test('invalid terms are refused and nothing is written', () async {
      await refused(cmd(rateBps: 0), LedgerFields.interestRateBps);
      await refused(cmd(rateBps: 5001), LedgerFields.interestRateBps);
      await refused(
        cmd(style: RepaymentStyle.fixedPrincipal),
        LedgerFields.principalPerPeriod,
      );
      await refused(
        cmd(style: RepaymentStyle.fixedPrincipal, pppRs: 10),
        LedgerFields.principalPerPeriod,
      );
      await refused(cmd(feeInput: 1000000), LedgerFields.upfrontInput);
      await refused(
        cmd(frequency: Frequency.semiMonthly),
        LedgerFields.scheduleMonthDays,
      );
      await refused(cmd(frequency: Frequency.custom), LedgerFields.everyNWeeks);
      // 1 bp of ₹100 rounds to ₹0 a period: an open-ended loan would
      // never accrue (and the rules need installmentPaise > 0).
      await refused(
        cmd(rateBps: 1, sanctionedRs: 100, feeInput: 0),
        LedgerFields.interestRateBps,
      );
      await refused(
        cmd(firstDue: day(2026, 11, 29)),
        LedgerFields.firstDueDate,
      );
    });

    test('a collector cannot create one', () async {
      await expectLater(
        repo.createInterestLoan(
          cmd(
            actor: const LedgerActor(
              uid: 'col',
              name: 'Suresh',
              deviceId: 'dev-2',
              role: Role.collector,
            ),
          ),
        ),
        throwsA(isA<PermissionDeniedFailure>()),
      );
      expect(db.batches, isEmpty);
    });
  });

  group('upfront create with the new frequencies', () {
    CreateContractCommand upfront(
      Frequency f, {
      List<int>? monthDays,
      int? everyNWeeks,
      int? weekday,
    }) => CreateContractCommand(
      cid: kCid,
      borrower: anita(),
      sanctioned: r(100000),
      upfrontMode: UpfrontMode.flat,
      upfrontInput: 0,
      installmentAmount: r(30000),
      frequency: f,
      preferredWeekday: weekday,
      preferredMonthDay: 9,
      scheduleMonthDays: monthDays,
      everyNWeeks: everyNWeeks,
      firstDueDate: day(2027, 1, 5),
      disbursedOn: day(2026, 12, 30),
      cachedNextLoanNo: 3,
      actor: kActor,
    );

    test('semi-monthly: anchors stored, schedule on the 1st / 16th, no '
        'interest keys', () async {
      await repo.createContract(
        upfront(Frequency.semiMonthly, monthDays: <int>[1, 16], weekday: 2),
      );
      final c = (await rawDoc(db, 'contracts/id-0'))!;
      expect(c['frequency'], 'semimonthly');
      expect(c['scheduleMonthDays'], <int>[1, 16]);
      expect(c['preferredWeekday'], isNull);
      expect(c['preferredMonthDay'], isNull);
      expect(c.containsKey('kind'), isFalse);
      expect(c.containsKey('interestRateBps'), isFalse);
      final dues = <String>[
        for (final i in await rawAll(db, 'installments'))
          i['dueDate'] as String,
      ]..sort();
      expect(dues, <String>[
        '2027-01-16',
        '2027-02-01',
        '2027-02-16',
        '2027-03-01',
      ]);
    });

    test('custom: every 2 weeks on Monday', () async {
      await repo.createContract(
        upfront(Frequency.custom, everyNWeeks: 2, weekday: 1),
      );
      final c = (await rawDoc(db, 'contracts/id-0'))!;
      expect(c['everyNWeeks'], 2);
      expect(c['preferredWeekday'], 1);
      final dues = <String>[
        for (final i in await rawAll(db, 'installments'))
          i['dueDate'] as String,
      ]..sort();
      expect(dues, <String>[
        '2027-01-11',
        '2027-01-25',
        '2027-02-08',
        '2027-02-22',
      ]);
    });

    test('semi-monthly without the day pair is refused', () async {
      await expectLater(
        repo.createContract(upfront(Frequency.semiMonthly)),
        throwsA(isA<ValidationFailure>()),
      );
      expect(db.batches, isEmpty);
    });
  });

  test(
    'rollover of an interest loan is refused with a clear message',
    () async {
      final c = interestLoan();
      final rollover = RolloverRepository(
        firestore: db,
        clock: clockAt(day(2026, 12, 28)),
      );
      await expectLater(
        rollover.rollover(
          RolloverCommand(
            cid: kCid,
            old: ContractSnapshot(
              contract: c,
              installments: const <Installment>[],
              transactions: referenceTxs(),
            ),
            sanctioned: r(10000),
            upfrontMode: UpfrontMode.flat,
            upfrontInput: 0,
            installmentAmount: r(1000),
            frequency: Frequency.weekly,
            preferredWeekday: 1,
            firstDueDate: day(2027, 1, 4),
            disbursedOn: day(2026, 12, 28),
            cachedNextLoanNo: 3,
            actor: kActor,
          ),
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (ValidationFailure f) => f.message,
            'message',
            interestRolloverMessage,
          ),
        ),
      );
      expect(db.batches, isEmpty);
    },
  );

  test('interestLoanFigures: fee in percent, net, first due', () {
    final f = interestLoanFigures(
      sanctioned: r(10000),
      feeMode: UpfrontMode.percent,
      feeInput: 150,
      interestRateBps: 250,
      repaymentStyle: RepaymentStyle.fixedPrincipal,
      principalPerPeriod: r(20000),
    );
    expect(f.fee, r(150));
    expect(f.netDisbursed, r(9850));
    // ₹250 interest + the whole ₹10,000 (part capped at the principal).
    expect(f.firstDue, r(10250));
    expect(f.periodCount, 1);
    expect(f.firstDue, isA<Money>());
  });
}
