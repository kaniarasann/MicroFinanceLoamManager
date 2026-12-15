import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart';

/// Sprint 5 Task 9: `InterestPeriod.clearedOn`, the replay date after which
/// a period's interest + principal part (net of waived / capitalised /
/// deferred) is first fully covered. Reference loan: ₹10,000 at 2% a week,
/// Mondays from 7 Dec 2026 (₹200 a week).
void main() {
  final c = interestLoan();

  InterestPeriod period(InterestProjection ip, CivilDate due) =>
      ip.periods.firstWhere((InterestPeriod p) => p.dueDate == due);

  test('paid on time: cleared on the due date', () {
    final ip = replay(c, <LedgerTransaction>[
      itx('p1', 200, day(2026, 12, 7)),
    ], day(2026, 12, 7));
    expect(period(ip, day(2026, 12, 7)).clearedOn, day(2026, 12, 7));
    expect(period(ip, day(2026, 12, 14)).clearedOn, isNull);
  });

  test('paid in advance: cleared before the due date', () {
    final ip = replay(c, <LedgerTransaction>[
      itx('p1', 200, day(2026, 12, 7)),
      itx('p2', 200, day(2026, 12, 9)),
    ], day(2026, 12, 9));
    expect(period(ip, day(2026, 12, 14)).clearedOn, day(2026, 12, 9));
  });

  test('paid late: cleared on the late payment date', () {
    final ip = replay(c, <LedgerTransaction>[
      itx('p1', 200, day(2026, 12, 10)),
    ], day(2026, 12, 20));
    final p1 = period(ip, day(2026, 12, 7));
    expect(p1.status, InterestPeriodStatus.paid);
    expect(p1.clearedOn, day(2026, 12, 10));
  });

  test('partial then completed: cleared by the completing payment', () {
    final partial = replay(c, <LedgerTransaction>[
      itx('p1', 100, day(2026, 12, 7)),
    ], day(2026, 12, 7));
    expect(period(partial, day(2026, 12, 7)).clearedOn, isNull);

    final done = replay(c, <LedgerTransaction>[
      itx('p1', 100, day(2026, 12, 7)),
      itx('p2', 100, day(2026, 12, 9)),
    ], day(2026, 12, 9));
    expect(period(done, day(2026, 12, 7)).clearedOn, day(2026, 12, 9));
  });

  test('an unpaid period stays null (overdue)', () {
    final ip = replay(c, const <LedgerTransaction>[], day(2026, 12, 20));
    final p1 = period(ip, day(2026, 12, 7));
    expect(p1.status, InterestPeriodStatus.overdue);
    expect(p1.clearedOn, isNull);
    expect(period(ip, day(2026, 12, 14)).clearedOn, isNull);
  });

  test('back-dated payment dates the period it covers by its paidOn', () {
    // Without the back-dated payment, the 14 Dec cash covers 7 Dec late.
    final late = replay(c, <LedgerTransaction>[
      itx('p2', 200, day(2026, 12, 14)),
    ], day(2026, 12, 15));
    expect(period(late, day(2026, 12, 7)).clearedOn, day(2026, 12, 14));
    expect(period(late, day(2026, 12, 14)).clearedOn, isNull);

    // 7 Dec cash recorded on 15 Dec, back-dated to 7 Dec.
    final ip = replay(c, <LedgerTransaction>[
      itx('p2', 200, day(2026, 12, 14)),
      itx('p1', 200, day(2026, 12, 7), at: noonIst(day(2026, 12, 15))),
    ], day(2026, 12, 15));
    expect(period(ip, day(2026, 12, 7)).clearedOn, day(2026, 12, 7));
    expect(period(ip, day(2026, 12, 14)).clearedOn, day(2026, 12, 14));
  });

  test('reversal un-clears, the next covering payment re-clears', () {
    final reversed = replay(c, <LedgerTransaction>[
      itx('p1', 200, day(2026, 12, 7)),
      itx('r1', 200, day(2026, 12, 9), type: TxType.reversal, reverses: 'p1'),
    ], day(2026, 12, 10));
    expect(period(reversed, day(2026, 12, 7)).clearedOn, isNull);

    final again = replay(c, <LedgerTransaction>[
      itx('p1', 200, day(2026, 12, 7)),
      itx('r1', 200, day(2026, 12, 9), type: TxType.reversal, reverses: 'p1'),
      itx('p3', 200, day(2026, 12, 12)),
    ], day(2026, 12, 12));
    expect(period(again, day(2026, 12, 7)).clearedOn, day(2026, 12, 12));
  });

  test('waive completes a partly paid period on the waive date', () {
    final ip = replay(
      c,
      <LedgerTransaction>[itx('p1', 100, day(2026, 12, 7))],
      day(2026, 12, 10),
      <ContractEvent>[
        iev(
          'w',
          ContractEventType.interestWaive,
          noonIst(day(2026, 12, 9)),
          period: day(2026, 12, 7),
        ),
      ],
    );
    final p1 = period(ip, day(2026, 12, 7));
    expect(p1.status, InterestPeriodStatus.waived);
    expect(p1.interestWaived, r(100));
    expect(p1.clearedOn, day(2026, 12, 9));
  });

  test('a waive on an already paid period keeps the payment date', () {
    final ip = replay(
      c,
      <LedgerTransaction>[itx('p1', 200, day(2026, 12, 7))],
      day(2026, 12, 10),
      <ContractEvent>[
        iev(
          'w',
          ContractEventType.interestWaive,
          noonIst(day(2026, 12, 9)),
          period: day(2026, 12, 7),
        ),
      ],
    );
    expect(period(ip, day(2026, 12, 7)).clearedOn, day(2026, 12, 7));
  });

  test('capitalise clears on the event date; next due re-priced', () {
    final ip = replay(
      c,
      <LedgerTransaction>[
        ...referencePayments(withLast: false),
        itx('p4', 200, day(2026, 12, 28)),
      ],
      day(2026, 12, 28),
      <ContractEvent>[
        iev(
          'k',
          ContractEventType.interestCapitalise,
          noonIst(day(2026, 12, 23)),
          period: day(2026, 12, 21),
        ),
      ],
    );
    expect(period(ip, day(2026, 12, 7)).clearedOn, day(2026, 12, 7));
    expect(period(ip, day(2026, 12, 14)).clearedOn, day(2026, 12, 14));
    final dec21 = period(ip, day(2026, 12, 21));
    expect(dec21.status, InterestPeriodStatus.capitalised);
    expect(dec21.clearedOn, day(2026, 12, 23));
    // The re-priced 28 Dec due (₹200 on ₹9,996) clears once covered.
    final dec28 = period(ip, day(2026, 12, 28));
    expect(dec28.interest, r(200));
    expect(dec28.clearedOn, day(2026, 12, 28));
  });

  test('defer clears on the event date; paying it later keeps the date', () {
    final events = <ContractEvent>[
      iev(
        'd',
        ContractEventType.interestDefer,
        noonIst(day(2026, 12, 23)),
        period: day(2026, 12, 21),
      ),
    ];
    final open = replay(
      c,
      referencePayments(withLast: false),
      day(2026, 12, 24),
      events,
    );
    final deferred = period(open, day(2026, 12, 21));
    expect(deferred.status, InterestPeriodStatus.deferred);
    expect(deferred.clearedOn, day(2026, 12, 23));

    // 28 Dec ₹10,192 = ₹196 interest + ₹9,800 principal + ₹196 deferred.
    final closed = replay(
      c,
      <LedgerTransaction>[
        ...referencePayments(withLast: false),
        itx('p4', 10192, day(2026, 12, 28)),
      ],
      day(2026, 12, 28),
      events,
    );
    expect(closed.closedOn, day(2026, 12, 28));
    expect(period(closed, day(2026, 12, 21)).clearedOn, day(2026, 12, 23));
    expect(period(closed, day(2026, 12, 28)).clearedOn, day(2026, 12, 28));
  });

  group('fixed style (₹1,000 principal a period)', () {
    final f = interestLoan(
      style: RepaymentStyle.fixedPrincipal,
      principalPerPeriodRs: 1000,
    );

    test('interest alone does not clear; the part completes it', () {
      final interestOnly = replay(f, <LedgerTransaction>[
        itx('p1', 200, day(2026, 12, 7)),
      ], day(2026, 12, 7));
      expect(period(interestOnly, day(2026, 12, 7)).clearedOn, isNull);

      // 9 Dec ₹1,200: ₹200 to the 14 Dec interest, ₹1,000 to the 7 Dec part.
      final ip = replay(f, <LedgerTransaction>[
        itx('p1', 200, day(2026, 12, 7)),
        itx('p2', 1200, day(2026, 12, 9)),
      ], day(2026, 12, 9));
      expect(period(ip, day(2026, 12, 7)).clearedOn, day(2026, 12, 9));
      final dec14 = period(ip, day(2026, 12, 14));
      expect(dec14.paidInterest, r(200));
      expect(dec14.clearedOn, isNull);
    });

    test('paid in full on the due date', () {
      final ip = replay(f, <LedgerTransaction>[
        itx('p1', 1200, day(2026, 12, 7)),
      ], day(2026, 12, 7));
      expect(period(ip, day(2026, 12, 7)).clearedOn, day(2026, 12, 7));
    });

    test('capitalise with the part unpaid does not clear until paid', () {
      final events = <ContractEvent>[
        iev(
          'k',
          ContractEventType.interestCapitalise,
          noonIst(day(2026, 12, 9)),
          period: day(2026, 12, 7),
        ),
      ];
      final open = replay(
        f,
        const <LedgerTransaction>[],
        day(2026, 12, 9),
        events,
      );
      expect(period(open, day(2026, 12, 7)).clearedOn, isNull);

      // 14 Dec interest re-priced on ₹10,200 → ₹204; ₹1,204 on 10 Dec pays
      // it and the 7 Dec part.
      final ip = replay(
        f,
        <LedgerTransaction>[itx('p1', 1204, day(2026, 12, 10))],
        day(2026, 12, 10),
        events,
      );
      expect(period(ip, day(2026, 12, 14)).interest, r(204));
      expect(period(ip, day(2026, 12, 7)).clearedOn, day(2026, 12, 10));
    });
  });

  test('open-ended payoff clears the period and closes the loan', () {
    final ip = replay(c, <LedgerTransaction>[
      itx('p1', 10200, day(2026, 12, 7)),
    ], day(2026, 12, 7));
    expect(ip.closedOn, day(2026, 12, 7));
    expect(period(ip, day(2026, 12, 7)).clearedOn, day(2026, 12, 7));
  });

  test('toContractProjection rows carry the period clearedOn', () {
    final ip = replay(c, <LedgerTransaction>[
      itx('p1', 200, day(2026, 12, 7)),
    ], day(2026, 12, 10));
    final cp = toContractProjection(ip);
    expect(cp.rows.first.clearedOn, day(2026, 12, 7));
    expect(cp.rows[1].clearedOn, isNull);
    // Amounts are untouched.
    expect(cp.rows.first.paid, r(200));
    expect(ip.cashCollected, const Money(20000));
  });
}
