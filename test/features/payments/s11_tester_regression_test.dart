import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_builder.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/domain/reports/report_range.dart';
import 'package:nordic_ledger/features/contracts/data/contract_event_repository.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart';

import '../../domain/reports/report_fixtures.dart' as rf;
import '../contracts/interest_test_support.dart';

/// Tester, full-feature regression of "Interest loans, Phase 1"
/// (Sprints 11–11d): cross-sprint integration (payment → split → activity
/// meta → report → dashboard; rate change → engine; owner gates) and the
/// back-dated payoff and borrower-ledger balance fixes.
void main() {
  final today = day(2026, 12, 28);
  final c = interestLoan();
  final disb = itx('tx-d', 10000, day(2026, 11, 30), type: TxType.disbursement);
  final full = <LedgerTransaction>[disb, ...referencePayments()];

  const collector = LedgerActor(
    uid: 'col',
    name: 'Suresh',
    deviceId: 'dev-2',
    role: Role.collector,
  );
  const owner = LedgerActor(
    uid: 'own',
    name: 'Kani',
    deviceId: 'dev-1',
    role: Role.owner,
  );

  group('engine', () {
    test('reference table reproduces exactly', () {
      final ip = replay(c, full, today);
      final ps = ip.periods.take(4).toList();
      expect(ps.map((InterestPeriod p) => p.dueDate), <CivilDate>[
        day(2026, 12, 7),
        day(2026, 12, 14),
        day(2026, 12, 21),
        day(2026, 12, 28),
      ]);
      expect(ps.map((InterestPeriod p) => p.openingPrincipal.rupeesPart), <int>[
        10000,
        10000,
        9800,
        9800,
      ]);
      expect(ps.map((InterestPeriod p) => p.interest.rupeesPart), <int>[
        200,
        200,
        196,
        196,
      ]);
      expect(ip.principalOutstanding, r(9692));
      expect(ip.interestCollected, r(792));
      expect(ip.principalCollected, r(308));
      expect(ip.excess, Money.zero);
    });

    test('interest rounds half up to the rupee (1.5% of ₹9,700 = ₹146)', () {
      expect(interestForPeriodPaise(150, r(9700).paise), r(146).paise);
      expect(interestForPeriodPaise(150, r(9699).paise), r(145).paise);
    });

    test('back-dated payoff before two later payments: exactly the most '
        'that adds no excess (scan ±5 paise)', () {
      final ip = replay(c, full, today);
      final back = day(2026, 12, 10);
      final max = ip.payoff(back);
      for (var d = -5; d <= 5; d++) {
        final pv = ip.previewAllocation(Money(max.paise + d), back);
        expect(pv.refusedOver.isZero, d <= 0, reason: 'delta $d');
      }
      // Paying it: later payments still fully absorbed; loan closes on
      // the last recorded payment, with no excess.
      final after = replay(c, <LedgerTransaction>[
        ...full,
        itx('px', 0, back, paise: max.paise, at: DateTime.utc(2026, 12, 28, 9)),
      ], today);
      expect(after.excess, Money.zero);
      expect(after.isClosed, isTrue);
      expect(after.closedOn, day(2026, 12, 28));
      expect(ip.previewAllocation(max, back).closesLoan, isTrue);
    });

    test('back-dated payoff with an owner capitalise and a rate change in '
        'the history still adds no excess', () {
      final evs = <ContractEvent>[
        iev(
          'e1',
          ContractEventType.interestCapitalise,
          noonIst(day(2026, 12, 22)),
          period: day(2026, 12, 21),
        ),
        iev(
          'e2',
          ContractEventType.rateChange,
          noonIst(day(2026, 12, 15)),
          from: day(2026, 12, 28),
          before: 200,
          after: 150,
        ),
      ];
      final txs = <LedgerTransaction>[
        disb,
        ...referencePayments(withLast: false),
        itx('p5', 300, day(2026, 12, 28)),
      ];
      final ip = replay(c, txs, today, evs);
      expect(ip.excess, Money.zero);
      for (final back in <CivilDate>[
        day(2026, 11, 30),
        day(2026, 12, 7),
        day(2026, 12, 12),
        day(2026, 12, 21),
        today,
      ]) {
        final max = ip.payoff(back);
        expect(
          ip.previewAllocation(max, back).refusedOver,
          Money.zero,
          reason: '$back',
        );
        expect(
          ip
              .previewAllocation(max + const Money(100), back)
              .refusedOver
              .isPositive,
          isTrue,
          reason: '$back',
        );
      }
    });

    test('reversal of the 14 Dec payment re-prices later periods', () {
      final ip = replay(c, <LedgerTransaction>[
        ...full,
        itx(
          'v2',
          400,
          day(2026, 12, 14),
          type: TxType.reversal,
          reverses: 'p2',
        ),
      ], today);
      expect(ip.periods[2].interest, r(200));
      expect(ip.principalCollected, Money.zero);
    });

    test('defer: excluded from overdue, included in payoff', () {
      final txs = <LedgerTransaction>[
        disb,
        ...referencePayments(withLast: false),
      ];
      final ev = iev(
        'e1',
        ContractEventType.interestDefer,
        noonIst(day(2026, 12, 23)),
        period: day(2026, 12, 21),
      );
      final ip = replay(c, txs, today, <ContractEvent>[ev]);
      expect(ip.overdueInterest, Money.zero);
      expect(ip.payoff(today), r(9800 + 196 + 196));
    });

    test('semi-monthly 30 & 31 collapse to one due date in February', () {
      final sm = interestLoan(
        frequency: Frequency.semiMonthly,
        monthDays: <int>[30, 31],
        weekday: null,
        firstDue: day(2027, 1, 30),
        disbursedOn: day(2027, 1, 20),
      );
      final ip = replay(sm, const <LedgerTransaction>[], day(2027, 3, 31));
      final dates = ip.periods.map((InterestPeriod p) => p.dueDate).toList();
      expect(dates.where((CivilDate d) => d.month == 2), <CivilDate>[
        day(2027, 2, 28),
      ]);
      expect(dates.toSet().length, dates.length);
    });

    test('adapter: outstanding = principal + interest due to date; overdue '
        '= overdue interest', () {
      final txs = <LedgerTransaction>[
        disb,
        ...referencePayments(withLast: false),
      ];
      final p = projectAny(
        contract: c,
        installments: const <Installment>[],
        transactions: txs,
        today: today,
      );
      expect(p.outstanding, r(9800 + 196 + 196));
      expect(p.overdueAmount, r(196));
      expect(p.totalPaid, r(600));
    });
  });

  group('integration', () {
    test('payment split: activity meta == report split == dashboard '
        'interest earned', () async {
      final db = PathRecordingFirestore();
      final repo = PaymentRepository(
        firestore: db,
        clock: clockAt(today),
        uuid: SeqUuid(),
      );
      await seedInterest(db, c, txs: referenceTxs());
      await repo.recordPayment(
        RecordPaymentCommand(
          cid: kCid,
          snapshot: await readInterestSnapshot(db, 'c1'),
          amount: r(500),
          paidOn: today,
          mode: PaymentMode.cash,
          actor: collector,
        ),
      );
      final meta = (await rawDoc(db, 'activity/id-1'))!['meta'] as Map;
      final snap = await readInterestSnapshot(db, 'c1');
      final range = ReportRange.custom(day(2026, 12, 1), day(2026, 12, 31));
      final m = buildReport(
        data: ReportData(
          transactions: snap.transactions,
          createdContracts: const <Contract>[],
          cancelledContracts: const <Contract>[],
          interestLoans: <Contract>[snap.contract],
          interestTransactions: snap.transactions,
        ),
        range: range,
        sections: ReportSection.defaults,
        meta: rf.testMeta,
      );
      final item = m.collectionItems.firstWhere(
        (CollectionItem i) => i.date == today && i.amount == r(500),
      );
      expect(item.interest!.paise, meta['interestPaise']);
      expect(item.principal!.paise, meta['principalPaise']);
      expect(
        m.summary.interestCollected + m.summary.principalCollected,
        m.summary.collected,
      );
      final proj = projectAny(
        contract: snap.contract,
        installments: const <Installment>[],
        transactions: snap.transactions,
        today: today,
      );
      final pm = computePortfolio(
        projections: <ContractProjection>[proj],
        allTransactions: snap.transactions,
        today: today,
        contractsById: <String, Contract>{'c1': snap.contract},
      );
      expect(pm.interestEarned, m.summary.interestCollected);
      expect(pm.principalRecovered, m.summary.principalCollected);
      expect(pm.showsInterestEarned, isTrue);
    });

    test('back-dated payoff via the repository closes the loan and the '
        'stored replay has no excess; a further payment is refused', () async {
      final db = PathRecordingFirestore();
      final repo = PaymentRepository(
        firestore: db,
        clock: clockAt(today),
        uuid: SeqUuid(),
      );
      await seedInterest(db, c, txs: full);
      final snap = await readInterestSnapshot(db, 'c1');
      final back = day(2026, 12, 10);
      final max = snap.interestOn(today)!.payoff(back);
      Future<PaymentWriteResult> pay(ContractSnapshot s, Money a) =>
          repo.recordPayment(
            RecordPaymentCommand(
              cid: kCid,
              snapshot: s,
              amount: a,
              paidOn: back,
              mode: PaymentMode.cash,
              actor: collector,
            ),
          );
      await expectLater(
        pay(snap, max + const Money(100)),
        throwsA(isA<ValidationFailure>()),
      );
      expect(db.batches, isEmpty);
      final res = await pay(snap, max);
      expect(res.closed, isTrue);
      final after = await readInterestSnapshot(db, 'c1');
      expect(after.contract.status, ContractStatus.closed);
      final ip = after.interestOn(today)!;
      expect(ip.excess, Money.zero);
      expect(ip.isClosed, isTrue);
      await expectLater(pay(after, r(1)), throwsA(isA<ValidationFailure>()));
    });

    test('back-dated settle-for-less (owner) uses the fixed payoff and '
        'leaves no excess', () async {
      final db = PathRecordingFirestore();
      final repo = PaymentRepository(
        firestore: db,
        clock: clockAt(today),
        uuid: SeqUuid(),
      );
      await seedInterest(db, c, txs: full);
      final snap = await readInterestSnapshot(db, 'c1');
      final back = day(2026, 12, 10);
      final payoff = snap.interestOn(today)!.payoff(back);
      CloseWithWaiverCommand cmd(Money cash, Money waiver, Role role) =>
          CloseWithWaiverCommand(
            cid: kCid,
            snapshot: snap,
            cashAmount: cash,
            waiverAmount: waiver,
            reason: 'Settled',
            paidOn: back,
            mode: PaymentMode.cash,
            actor: role == Role.owner ? owner : collector,
            role: role,
          );
      await expectLater(
        repo.closeWithWaiver(cmd(r(1000), payoff - r(1000), Role.collector)),
        throwsA(isA<PermissionDeniedFailure>()),
      );
      // The old (pre-fix) figure ₹10,200 is refused.
      await expectLater(
        repo.closeWithWaiver(cmd(r(1000), r(9200), Role.owner)),
        throwsA(isA<ValidationFailure>()),
      );
      await repo.closeWithWaiver(cmd(r(1000), payoff - r(1000), Role.owner));
      final ip = (await readInterestSnapshot(db, 'c1')).interestOn(today)!;
      expect(ip.isClosed, isTrue);
      expect(ip.excess, Money.zero);
      expect(ip.interestWaived + ip.principalWaived, payoff - r(1000));
    });

    test('rate change: collector denied; owner next-period change reaches '
        'the engine; a past/current period is refused', () async {
      final db = PathRecordingFirestore();
      final repo = ContractEventRepository(
        firestore: db,
        clock: clockAt(today),
        uuid: SeqUuid(),
      );
      await seedInterest(db, c, txs: full);
      final snap = await readInterestSnapshot(db, 'c1');
      ContractEventTarget target(Role role) => ContractEventTarget(
        cid: kCid,
        snapshot: snap,
        actor: role == Role.owner ? owner : collector,
        role: role,
      );
      await expectLater(
        repo.changeRate(
          target(Role.collector),
          effectiveFrom: day(2027, 1, 4),
          newRateBps: 150,
        ),
        throwsA(isA<PermissionDeniedFailure>()),
      );
      // 28 Dec (today) is the running period: refused.
      await expectLater(
        repo.changeRate(
          target(Role.owner),
          effectiveFrom: today,
          newRateBps: 150,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        repo.waiveInterest(
          target(Role.collector),
          periodDueDate: day(2026, 12, 21),
          reason: 'x',
        ),
        throwsA(isA<PermissionDeniedFailure>()),
      );
      expect(db.batches, isEmpty);
      await repo.changeRate(
        target(Role.owner),
        effectiveFrom: day(2027, 1, 4),
        newRateBps: 150,
      );
      final events = await rawAll(db, 'contractEvents');
      final acts = await rawAll(db, 'activity');
      expect(events, hasLength(1));
      expect(acts, hasLength(1));
      expect(acts.single['type'], 'interestRateChanged');
      final ip = (await readInterestSnapshot(
        db,
        'c1',
      )).interestOn(day(2027, 1, 4))!;
      final jan4 = ip.periods.firstWhere(
        (InterestPeriod p) => p.dueDate == day(2027, 1, 4),
      );
      expect(jan4.rateBps, 150);
      expect(
        ip.periods.firstWhere((InterestPeriod p) => p.dueDate == today).rateBps,
        200,
      );
      expect(ip.rateHistory, hasLength(1));
    });

    test('borrower ledger balances follow the replay after a back-dated '
        'payment re-splits later ones', () {
      final txs = <LedgerTransaction>[
        ...full,
        itx('pb', 1000, day(2026, 12, 10), at: DateTime.utc(2026, 12, 28, 9)),
      ];
      final p = projectAny(
        contract: c,
        installments: const <Installment>[],
        transactions: txs,
        today: today,
      );
      final s = summarizeBorrower(
        active: <ContractProjection>[p],
        contracts: <Contract>[c],
        transactions: txs,
        today: today,
      );
      final bal = <String, Money?>{
        for (final e in s.ledger) e.tx.id: e.balanceAfter,
      };
      final alloc = <String, Money>{
        for (final a in p.interest!.allocations) a.txId: a.principalAfter,
      };
      expect(bal['tx-d'], r(10000));
      for (final id in <String>['p1', 'pb', 'p2', 'p4']) {
        expect(bal[id], alloc[id], reason: id);
      }
      expect(bal['p4'], p.interest!.principalOutstanding);
      expect(s.activeExposure, p.outstanding);
    });
  });
}
