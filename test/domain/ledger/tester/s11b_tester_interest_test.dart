import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../interest_fixtures.dart';
import '../ledger_fixtures.dart' as up;

/// Tester, Sprint 11b: independent, hand-computed checks of the interest
/// engine (expected values worked out by hand, not copied from the
/// implementation's tests).
void main() {
  InterestPeriod at(InterestProjection ip, CivilDate d) =>
      ip.periods.firstWhere((InterestPeriod p) => p.dueDate == d);

  group('reference table (₹10,000 @ 2% weekly)', () {
    test('rows 1-4 and next period', () {
      final ip = replay(interestLoan(), referencePayments(), day(2026, 12, 28));
      final p1 = at(ip, day(2026, 12, 7));
      final p2 = at(ip, day(2026, 12, 14));
      final p3 = at(ip, day(2026, 12, 21));
      final p4 = at(ip, day(2026, 12, 28));
      expect(
        [p1.openingPrincipal, p1.interest, p1.paidInterest, p1.paidPrincipal],
        [r(10000), r(200), r(200), Money.zero],
      );
      expect(
        [p2.openingPrincipal, p2.interest, p2.paidInterest, p2.paidPrincipal],
        [r(10000), r(200), r(200), Money.zero],
      );
      expect([p3.openingPrincipal, p3.interest, p3.paidInterest], [
        r(9800),
        r(196),
        r(196),
      ]);
      expect([p4.openingPrincipal, p4.interest, p4.paidInterest], [
        r(9800),
        r(196),
        r(196),
      ]);
      final a4 = ip.allocations.firstWhere(
        (InterestAllocation a) => a.txId == 'p4',
      );
      expect([a4.interest, a4.principal, a4.principalAfter], [
        r(392),
        r(108),
        r(9692),
      ]);
      final a2 = ip.allocations.firstWhere(
        (InterestAllocation a) => a.txId == 'p2',
      );
      expect([a2.interest, a2.principal, a2.principalAfter], [
        r(200),
        r(200),
        r(9800),
      ]);
      expect(ip.principalOutstanding, r(9692));
      // Next period (4 Jan): 2% of 9,692 = 193.84 -> 194.
      expect(ip.nextDue!.date, day(2027, 1, 4));
      expect(ip.nextDue!.amount, r(194));
    });

    test('week 3 missed shows overdue on 28 Dec before the payment', () {
      final ip = replay(
        interestLoan(),
        referencePayments(withLast: false),
        day(2026, 12, 28),
      );
      final p3 = at(ip, day(2026, 12, 21));
      expect(p3.status, InterestPeriodStatus.overdue);
      expect(p3.daysOverdue, 7);
      expect(ip.maxDaysOverdue, 7);
      expect(ip.overdueInterest, r(196));
      expect(ip.interestDueToDate, r(392));
      expect(ip.payoff(day(2026, 12, 28)), r(10192));
    });
  });

  group('second example: ₹50,000 monthly 3%', () {
    final c = interestLoan(
      sanctionedRs: 50000,
      rateBps: 300,
      frequency: Frequency.monthly,
      weekday: null,
      monthDay: 1,
      firstDue: day(2027, 1, 1),
      disbursedOn: day(2026, 12, 1),
    );
    final txs = [
      itx('m1', 1500, day(2027, 1, 1)),
      itx('m2', 6500, day(2027, 2, 1)),
      itx('m4', 3000, day(2027, 4, 1)),
    ];

    test('1,500 -> interest only; 6,500 -> 45,000; missed; 3,000 -> 44,700',
        () {
      final ip = replay(c, txs, day(2027, 4, 1));
      InterestAllocation al(String id) =>
          ip.allocations.firstWhere((InterestAllocation a) => a.txId == id);
      expect([al('m1').interest, al('m1').principal], [r(1500), Money.zero]);
      expect([al('m2').interest, al('m2').principal, al('m2').principalAfter],
          [r(1500), r(5000), r(45000)]);
      expect(at(ip, day(2027, 3, 1)).interest, r(1350));
      expect(at(ip, day(2027, 4, 1)).interest, r(1350));
      expect([al('m4').interest, al('m4').principal, al('m4').principalAfter],
          [r(2700), r(300), r(44700)]);
      expect(ip.principalOutstanding, r(44700));
      // Next: 3% of 44,700 = 1,341 on 1 May.
      expect(ip.nextDue!.date, day(2027, 5, 1));
      expect(ip.nextDue!.amount, r(1341));
    });

    test('on 15 Mar the missed period is overdue by 14 days', () {
      final ip = replay(c, txs.take(2).toList(), day(2027, 3, 15));
      expect(at(ip, day(2027, 3, 1)).status, InterestPeriodStatus.overdue);
      expect(ip.maxDaysOverdue, 14);
      expect(ip.overdueInterest, r(1350));
      expect(ip.interestDueToDate, r(1350));
      // Payoff mid-period: 45,000 + 1,350 overdue + 1,350 full current.
      expect(ip.payoff(day(2027, 3, 15)), r(47700));
    });
  });

  group('rounding half-up to the rupee', () {
    test('formula', () {
      expect(interestForPeriodPaise(150, 983300), 14700); // 147.495
      expect(interestForPeriodPaise(200, 982500), 19700); // 196.50
      expect(interestForPeriodPaise(200, 982475), 19600); // 196.495
      expect(interestForPeriodPaise(200, 1000000), 20000);
    });

    test('engine: pay ₹375 then period 2 is 2% of 9,825 = ₹197', () {
      final ip = replay(
        interestLoan(),
        [itx('a', 375, day(2026, 12, 7))],
        day(2026, 12, 14),
      );
      expect(at(ip, day(2026, 12, 14)).openingPrincipal, r(9825));
      expect(at(ip, day(2026, 12, 14)).interest, r(197));
    });

    test('engine: 1.5% of ₹9,833 = ₹147', () {
      final ip = replay(
        interestLoan(sanctionedRs: 9833, rateBps: 150),
        const [],
        day(2026, 12, 7),
      );
      expect(at(ip, day(2026, 12, 7)).interest, r(147));
    });
  });

  group('owner events', () {
    final today = day(2026, 12, 28);
    final rate = iev(
      'e-rate',
      ContractEventType.rateChange,
      noonIst(day(2026, 12, 14)),
      from: day(2026, 12, 28),
      before: 200,
      after: 150,
    );

    test('rate change from a future due date affects only that onwards; '
        'reversal restores', () {
      final txs = referencePayments(withLast: false);
      final ip = replay(interestLoan(), txs, today, [rate]);
      expect(at(ip, day(2026, 12, 7)).interest, r(200));
      expect(at(ip, day(2026, 12, 14)).interest, r(200));
      expect(at(ip, day(2026, 12, 21)).interest, r(196));
      expect(at(ip, day(2026, 12, 21)).rateBps, 200);
      expect(at(ip, day(2026, 12, 28)).rateBps, 150);
      expect(at(ip, day(2026, 12, 28)).interest, r(147)); // 1.5% of 9,800
      expect(ip.payoff(today), r(9800 + 196 + 147));
      expect(ip.rateHistory, hasLength(1));

      final rev = iev(
        'e-rev',
        ContractEventType.eventReversal,
        noonIst(day(2026, 12, 15)),
        reverses: 'e-rate',
      );
      final ip2 = replay(interestLoan(), txs, today, [rate, rev]);
      expect(at(ip2, day(2026, 12, 28)).rateBps, 200);
      expect(at(ip2, day(2026, 12, 28)).interest, r(196));
      expect(ip2.payoff(today), r(10192));
    });

    test('waive then a payment: payment goes to the next obligation', () {
      final w = iev(
        'e-w',
        ContractEventType.interestWaive,
        noonIst(day(2026, 12, 22)),
        period: day(2026, 12, 21),
      );
      final ip = replay(interestLoan(), referencePayments(), today, [w]);
      final p3 = at(ip, day(2026, 12, 21));
      expect(p3.status, InterestPeriodStatus.waived);
      expect(p3.interestWaived, r(196));
      expect(p3.unpaidInterest, Money.zero);
      final a4 = ip.allocations.firstWhere(
        (InterestAllocation a) => a.txId == 'p4',
      );
      // 196 current + 304 principal -> 9,496.
      expect([a4.interest, a4.principal, a4.principalAfter], [
        r(196),
        r(304),
        r(9496),
      ]);
      expect(ip.interestWaived, r(196));
      expect(ip.overdueInterest, Money.zero);
    });

    test('capitalise raises the next period interest', () {
      final cap = iev(
        'e-c',
        ContractEventType.interestCapitalise,
        noonIst(day(2026, 12, 22)),
        period: day(2026, 12, 21),
      );
      // Action on 22 Dec: the very next due (28 Dec), already generated on
      // ₹9,800, is re-priced on 9,996 (user-reported 2026-12-14); 4 Jan
      // follows the new principal too.
      final ip = replay(
        interestLoan(),
        referencePayments(withLast: false),
        day(2027, 1, 4),
        [cap],
      );
      expect(at(ip, day(2026, 12, 21)).status,
          InterestPeriodStatus.capitalised);
      expect(at(ip, day(2026, 12, 21)).unpaidInterest, Money.zero);
      expect(at(ip, day(2026, 12, 28)).openingPrincipal, r(9996));
      expect(at(ip, day(2026, 12, 28)).interest, r(200)); // 199.92 -> 200
      final p5 = at(ip, day(2027, 1, 4));
      expect(p5.openingPrincipal, r(9996));
      expect(p5.interest, r(200));
      expect(ip.principalOutstanding, r(9996));
      expect(ip.overdueInterest, r(200)); // only 28 Dec, re-priced
      expect(ip.interestCapitalised, r(196));
    });

    test('defer: not overdue, collected only once principal is 0 / payoff',
        () {
      final df = iev(
        'e-d',
        ContractEventType.interestDefer,
        noonIst(day(2026, 12, 22)),
        period: day(2026, 12, 21),
      );
      final ip = replay(interestLoan(), referencePayments(), today, [df]);
      expect(at(ip, day(2026, 12, 21)).status, InterestPeriodStatus.deferred);
      expect(ip.overdueInterest, Money.zero);
      expect(ip.hasOverdue, isFalse);
      expect(ip.deferredOutstanding, r(196));
      final a4 = ip.allocations.firstWhere(
        (InterestAllocation a) => a.txId == 'p4',
      );
      expect([a4.interest, a4.principal, a4.deferred], [
        r(196),
        r(304),
        Money.zero,
      ]);
      // Payoff = 9,496 + 196 deferred.
      expect(ip.payoff(today), r(9692));
      final pv = ip.previewAllocation(r(9692), today);
      expect([pv.interest, pv.principal, pv.deferred, pv.principalAfter], [
        Money.zero,
        r(9496),
        r(196),
        Money.zero,
      ]);
      expect(pv.closesLoan, isTrue);
      // Paying only the principal leaves the deferred open.
      final pv2 = ip.previewAllocation(r(9496), today);
      expect(pv2.deferred, Money.zero);
      expect(pv2.closesLoan, isFalse);
      // A partial principal payment never touches deferred.
      final pv3 = ip.previewAllocation(r(1000), today);
      expect([pv3.principal, pv3.deferred], [r(1000), Money.zero]);
    });
  });

  group('foreclosure and back-dated payments', () {
    test('payoff mid-period includes the FULL current-period interest', () {
      final ip = replay(
        interestLoan(),
        referencePayments(withLast: false),
        day(2026, 12, 24),
      );
      // 9,800 + 196 (21 Dec overdue) + 196 (28 Dec period, in full).
      expect(ip.payoff(day(2026, 12, 24)), r(10192));
      final over = ip.previewAllocation(r(10193), day(2026, 12, 24));
      expect(over.refusedOver, r(1));
      final exact = ip.previewAllocation(r(10192), day(2026, 12, 24));
      expect(exact.refusedOver, Money.zero);
      expect(exact.closesLoan, isTrue);
      expect(exact.principalAfter, Money.zero);
    });

    test('a back-dated payment recorded later re-splits earlier periods', () {
      final late = itx(
        'late',
        196,
        day(2026, 12, 21),
        at: noonIst(day(2026, 12, 29)),
      );
      final ip = replay(
        interestLoan(),
        [...referencePayments(), late],
        day(2026, 12, 29),
      );
      expect(
        ip.allocations.map((InterestAllocation a) => a.txId).toList(),
        ['p1', 'p2', 'late', 'p4'],
      );
      final a4 = ip.allocations.firstWhere(
        (InterestAllocation a) => a.txId == 'p4',
      );
      expect([a4.interest, a4.principal, a4.principalAfter], [
        r(196),
        r(304),
        r(9496),
      ]);
      expect(at(ip, day(2026, 12, 21)).status, InterestPeriodStatus.paid);
    });

    test('payment reversal removes it and later periods recalc', () {
      final rv = itx(
        'rv',
        400,
        day(2026, 12, 15),
        type: TxType.reversal,
        reverses: 'p2',
      );
      final ip = replay(
        interestLoan(),
        [...referencePayments(withLast: false), rv],
        day(2026, 12, 28),
      );
      expect(at(ip, day(2026, 12, 21)).openingPrincipal, r(10000));
      expect(at(ip, day(2026, 12, 21)).interest, r(200));
      expect(ip.overdueInterest, r(400)); // 14 Dec + 21 Dec
      expect(ip.principalOutstanding, r(10000));
    });
  });

  group('upfront loans unchanged', () {
    test('projectAny == projectContract for an upfront loan', () {
      final c = up.makeContract();
      final txs = [
        up.tx('c1', up.rs(10000), up.d(2023, 10, 31), id: 'u1'),
        up.tx('c1', up.rs(5000), up.d(2023, 11, 7), id: 'u2'),
      ];
      final today = up.d(2023, 11, 20);
      final a = projectAny(
        contract: c,
        installments: up.scheduleFor(c),
        transactions: txs,
        today: today,
      );
      final b = up.project(c, txs, today);
      expect(a.interest, isNull);
      expect(
        [a.outstanding, a.totalPaid, a.excess, a.overdueAmount, a.rows.length],
        [b.outstanding, b.totalPaid, b.excess, b.overdueAmount, b.rows.length],
      );
      for (var i = 0; i < a.rows.length; i++) {
        expect(a.rows[i].status, b.rows[i].status);
        expect(a.rows[i].paid, b.rows[i].paid);
        expect(a.rows[i].due, b.rows[i].due);
      }
      final m = computePortfolio(
        projections: [a],
        allTransactions: txs,
        today: today,
        contractsById: {c.id: c},
      );
      expect(m.interestEarned, Money.zero);
      expect(m.principalRecovered, Money.zero);
    });

    test('interest loan with paid > sanctioned is not "excess"', () {
      final c = interestLoan(
        id: 'ci',
        status: ContractStatus.closed,
        totalPaid: r(10800),
      );
      final m = computePortfolio(
        projections: const [],
        allTransactions: const [],
        today: day(2027, 2, 1),
        contractsById: const {},
        historyContracts: [c],
      );
      expect(m.excessToReview, isEmpty);
    });
  });
}
