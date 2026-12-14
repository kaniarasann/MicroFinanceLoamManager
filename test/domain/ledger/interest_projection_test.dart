import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart';

typedef _Row = (String due, int open, int interest, int paidI, String status);

List<_Row> _rows(InterestProjection ip) => <_Row>[
  for (final p in ip.periods)
    (
      p.dueDate.toString(),
      p.openingPrincipal.rupeesPart,
      p.interest.rupeesPart,
      p.paidInterest.rupeesPart,
      p.status.name,
    ),
];

typedef _Split = (int interest, int principal, int deferred, int after);

List<_Split> _splits(InterestProjection ip) => <_Split>[
  for (final a in ip.allocations)
    (
      a.interest.rupeesPart,
      a.principal.rupeesPart,
      a.deferred.rupeesPart,
      a.principalAfter.rupeesPart,
    ),
];

void main() {
  group('interestForPeriodPaise', () {
    test('rounds half up to the rupee', () {
      expect(interestForPeriodPaise(200, r(10000).paise), r(200).paise);
      expect(interestForPeriodPaise(200, r(9800).paise), r(196).paise);
      // ₹9,825 × 2% = ₹196.50 → ₹197; ₹9,824 × 2% = ₹196.48 → ₹196.
      expect(interestForPeriodPaise(200, r(9825).paise), r(197).paise);
      expect(interestForPeriodPaise(200, r(9824).paise), r(196).paise);
      // ₹9,692 × 2% = ₹193.84 → ₹194.
      expect(interestForPeriodPaise(200, r(9692).paise), r(194).paise);
      expect(interestForPeriodPaise(150, r(9800).paise), r(147).paise);
      expect(interestForPeriodPaise(0, r(9800).paise), 0);
      expect(interestForPeriodPaise(200, 0), 0);
    });
  });

  group('Section 1 reference table', () {
    test('reproduces the worked example exactly', () {
      final ip = replay(interestLoan(), referencePayments(), day(2026, 12, 28));
      expect(_rows(ip), <_Row>[
        ('2026-12-07', 10000, 200, 200, 'paid'),
        ('2026-12-14', 10000, 200, 200, 'paid'),
        ('2026-12-21', 9800, 196, 196, 'paid'),
        ('2026-12-28', 9800, 196, 196, 'paid'),
        ('2027-01-04', 9692, 194, 0, 'upcoming'),
      ]);
      expect(_splits(ip), <_Split>[
        (200, 0, 0, 10000),
        (200, 200, 0, 9800),
        (392, 108, 0, 9692),
      ]);
      expect(ip.principalOutstanding, r(9692));
      expect(ip.interestCollected, r(792));
      expect(ip.principalCollected, r(308));
      expect(ip.cashCollected, r(1100));
      expect(ip.interestDueToDate, Money.zero);
      expect(ip.overdueInterest, Money.zero);
      expect(ip.hasOverdue, isFalse);
      expect(ip.excess, Money.zero);
      expect(ip.nextDue!.date, day(2027, 1, 4));
      expect(ip.nextDue!.amount, r(194));
      expect(ip.isClosed, isFalse);
      expect(ip.projectedLastDue, isNull);
      expect(ip.periods.every((InterestPeriod p) => p.rateBps == 200), isTrue);
    });

    test('week 3 is overdue before the ₹500 payment', () {
      final ip = replay(
        interestLoan(),
        referencePayments(withLast: false),
        day(2026, 12, 22),
      );
      expect(_rows(ip), <_Row>[
        ('2026-12-07', 10000, 200, 200, 'paid'),
        ('2026-12-14', 10000, 200, 200, 'paid'),
        ('2026-12-21', 9800, 196, 0, 'overdue'),
        ('2026-12-28', 9800, 196, 0, 'upcoming'),
      ]);
      expect(ip.periods[2].daysOverdue, 1);
      expect(ip.periods[2].unpaidInterest, r(196));
      expect(ip.maxDaysOverdue, 1);
      expect(ip.overdueInterest, r(196));
      expect(ip.hasOverdue, isTrue);
      expect(ip.interestDueToDate, r(196));
      expect(ip.nextDue!.date, day(2026, 12, 28));
      // The Record Payment sheet (Stitch 11b): ₹500 → ₹392 / ₹108 / ₹9,692.
      final preview = ip.previewAllocation(r(500), day(2026, 12, 28));
      expect(preview.interest, r(392));
      expect(preview.principal, r(108));
      expect(preview.deferred, Money.zero);
      expect(preview.principalAfter, r(9692));
      expect(preview.refusedOver, Money.zero);
      expect(preview.closesLoan, isFalse);
      // Close loan ₹10,192 = 9,800 + 196 overdue + 196 current.
      expect(ip.payoff(day(2026, 12, 28)), r(10192));
      final over = ip.previewAllocation(r(10200), day(2026, 12, 28));
      expect(over.refusedOver, r(8));
      expect(over.closesLoan, isTrue);
      expect(over.principalAfter, Money.zero);
    });
  });

  group('payment timing', () {
    test('payment before the first due pays I_1 then principal', () {
      final ip = replay(interestLoan(), <LedgerTransaction>[
        itx('p', 1200, day(2026, 12, 3)),
      ], day(2026, 12, 3));
      // Period 1 is settled in advance, so one more period is shown.
      expect(_rows(ip), <_Row>[
        ('2026-12-07', 10000, 200, 200, 'paid'),
        ('2026-12-14', 9000, 180, 0, 'upcoming'),
      ]);
      expect(_splits(ip), <_Split>[(200, 1000, 0, 9000)]);
      expect(ip.nextDue!.date, day(2026, 12, 14));
      expect(ip.nextDue!.amount, r(180));
    });

    test('a partial payment before the due date is partial', () {
      final ip = replay(interestLoan(), <LedgerTransaction>[
        itx('p', 50, day(2026, 12, 3)),
      ], day(2026, 12, 4));
      expect(ip.periods.single.status, InterestPeriodStatus.partial);
      expect(ip.periods.single.unpaidInterest, r(150));
      expect(ip.nextDue!.amount, r(150));
    });

    test('payment on the due date pays that period (current = d_k ≥ t)', () {
      final ip = replay(interestLoan(), <LedgerTransaction>[
        itx('p', 300, day(2026, 12, 7)),
      ], day(2026, 12, 7));
      expect(_splits(ip), <_Split>[(200, 100, 0, 9900)]);
      expect(ip.periods[1].openingPrincipal, r(9900));
      expect(ip.periods[1].interest, r(198));
    });

    test('two missed periods, then a big payment', () {
      final ip = replay(interestLoan(), <LedgerTransaction>[
        itx('p', 1000, day(2026, 12, 21)),
      ], day(2026, 12, 21));
      expect(_rows(ip), <_Row>[
        ('2026-12-07', 10000, 200, 200, 'paid'),
        ('2026-12-14', 10000, 200, 200, 'paid'),
        ('2026-12-21', 10000, 200, 200, 'paid'),
        ('2026-12-28', 9600, 192, 0, 'upcoming'),
      ]);
      expect(_splits(ip), <_Split>[(600, 400, 0, 9600)]);
    });

    test('a small payment pays the oldest overdue interest first', () {
      final ip = replay(interestLoan(), <LedgerTransaction>[
        itx('p', 250, day(2026, 12, 15)),
      ], day(2026, 12, 15));
      expect(ip.periods[0].paidInterest, r(200));
      expect(ip.periods[1].paidInterest, r(50));
      expect(ip.periods[1].status, InterestPeriodStatus.overdue);
      expect(ip.overdueInterest, r(150));
      expect(ip.periods[1].daysOverdue, 1);
    });

    test('back-dated late payment re-splits everything after it', () {
      final before = replay(
        interestLoan(),
        referencePayments(withLast: false),
        day(2026, 12, 22),
      );
      expect(before.periods[2].openingPrincipal, r(9800));
      // Synced late: paid on 10 Dec, recorded after the 14 Dec payment.
      final late = itx(
        'late',
        300,
        day(2026, 12, 10),
        at: DateTime.utc(2026, 12, 16),
      );
      final ip = replay(interestLoan(), <LedgerTransaction>[
        ...referencePayments(withLast: false),
        late,
      ], day(2026, 12, 22));
      expect(_splits(ip), <_Split>[
        (200, 0, 0, 10000),
        (200, 100, 0, 9900),
        (0, 400, 0, 9500),
      ]);
      expect(ip.periods[2].openingPrincipal, r(9500));
      expect(ip.periods[2].interest, r(190));
      expect(ip.allocations[1].txId, 'late');
    });

    test('same date orders by clientRecordedAt, then type, then id', () {
      final t = DateTime.utc(2026, 12, 7, 6);
      final ip = replay(interestLoan(), <LedgerTransaction>[
        itx('b', 100, day(2026, 12, 7), at: t),
        itx('a', 100, day(2026, 12, 7), at: t),
        itx(
          'z',
          100,
          day(2026, 12, 7),
          at: t.subtract(const Duration(hours: 1)),
        ),
      ], day(2026, 12, 7));
      expect(ip.allocations.map((InterestAllocation a) => a.txId), <String>[
        'z',
        'a',
        'b',
      ]);
    });

    test('reversal removes the payment and later periods recompute', () {
      final ip = replay(interestLoan(), <LedgerTransaction>[
        ...referencePayments(withLast: false),
        itx(
          'rv',
          400,
          day(2026, 12, 15),
          type: TxType.reversal,
          reverses: 'p2',
        ),
        // Ignored types.
        itx('d', 10000, day(2026, 11, 30), type: TxType.disbursement),
        itx('rs', 0, day(2026, 12, 15), type: TxType.reschedule),
        itx('rvx', 1, day(2026, 12, 15), type: TxType.reversal),
        // Another contract.
        itx('o', 999, day(2026, 12, 7), contractId: 'c2'),
      ], day(2026, 12, 22));
      expect(_rows(ip), <_Row>[
        ('2026-12-07', 10000, 200, 200, 'paid'),
        ('2026-12-14', 10000, 200, 0, 'overdue'),
        ('2026-12-21', 10000, 200, 0, 'overdue'),
        ('2026-12-28', 10000, 200, 0, 'upcoming'),
      ]);
      expect(ip.cashCollected, r(200));
      expect(ip.allocations, hasLength(1));
      expect(ip.maxDaysOverdue, 8);
    });
  });

  group('owner events', () {
    final missed = <LedgerTransaction>[itx('p', 200, day(2026, 12, 14))];
    final actionAt = noonIst(day(2026, 12, 10));

    test('waive: the missed interest becomes 0; reversal restores it', () {
      final waive = iev(
        'w',
        ContractEventType.interestWaive,
        actionAt,
        period: day(2026, 12, 7),
      );
      final ip = replay(
        interestLoan(),
        missed,
        day(2026, 12, 15),
        <ContractEvent>[waive],
      );
      expect(ip.periods[0].status, InterestPeriodStatus.waived);
      expect(ip.periods[0].interestWaived, r(200));
      expect(ip.periods[0].unpaidInterest, Money.zero);
      expect(ip.periods[0].eventLabels, <String>['Interest waived']);
      expect(ip.periods[1].status, InterestPeriodStatus.paid);
      expect(ip.interestWaived, r(200));
      expect(ip.overdueInterest, Money.zero);

      final reversed =
          replay(interestLoan(), missed, day(2026, 12, 15), <ContractEvent>[
            waive,
            iev(
              'wr',
              ContractEventType.eventReversal,
              noonIst(day(2026, 12, 11)),
              reverses: 'w',
            ),
          ]);
      expect(reversed.periods[0].status, InterestPeriodStatus.paid);
      expect(reversed.periods[1].status, InterestPeriodStatus.overdue);
      expect(reversed.interestWaived, Money.zero);
      expect(reversed.overdueInterest, r(200));
    });

    test('waive keeps the paid part paid', () {
      final ip = replay(
        interestLoan(),
        <LedgerTransaction>[itx('p', 50, day(2026, 12, 8))],
        day(2026, 12, 12),
        <ContractEvent>[
          iev(
            'w',
            ContractEventType.interestWaive,
            actionAt,
            period: day(2026, 12, 7),
          ),
        ],
      );
      expect(ip.periods[0].paidInterest, r(50));
      expect(ip.periods[0].interestWaived, r(150));
      expect(ip.periods[0].status, InterestPeriodStatus.waived);
    });

    test('capitalise: unpaid interest joins principal from the next due '
        'period; reversal undoes it', () {
      final cap = iev(
        'k',
        ContractEventType.interestCapitalise,
        actionAt,
        period: day(2026, 12, 7),
      );
      final ip = replay(
        interestLoan(),
        missed,
        day(2026, 12, 15),
        <ContractEvent>[cap],
      );
      expect(_rows(ip), <_Row>[
        ('2026-12-07', 10000, 200, 0, 'capitalised'),
        // Capitalised on 10 Dec: the 14 Dec due is re-priced on ₹10,200,
        // so the ₹200 paid leaves ₹4 overdue.
        ('2026-12-14', 10200, 204, 200, 'overdue'),
        ('2026-12-21', 10200, 204, 0, 'upcoming'),
      ]);
      expect(ip.periods[0].interestCapitalised, r(200));
      expect(ip.periods[0].eventLabels, <String>['Added to principal']);
      expect(ip.interestCapitalised, r(200));
      expect(ip.principalOutstanding, r(10200));

      final reversed =
          replay(interestLoan(), missed, day(2026, 12, 15), <ContractEvent>[
            cap,
            iev(
              'kr',
              ContractEventType.eventReversal,
              noonIst(day(2026, 12, 11)),
              reverses: 'k',
            ),
          ]);
      expect(reversed.principalOutstanding, r(10000));
      expect(reversed.interestCapitalised, Money.zero);
      expect(reversed.periods[1].status, InterestPeriodStatus.overdue);
    });

    test('defer: excluded from overdue and steps 1–2, paid at step 5', () {
      final defer = iev(
        'f',
        ContractEventType.interestDefer,
        actionAt,
        period: day(2026, 12, 7),
      );
      final ip = replay(
        interestLoan(),
        missed,
        day(2026, 12, 20),
        <ContractEvent>[defer],
      );
      expect(ip.periods[0].status, InterestPeriodStatus.deferred);
      expect(ip.periods[0].eventLabels, <String>['Deferred to closing']);
      expect(ip.periods[0].deferredUnpaid, r(200));
      expect(ip.periods[0].interestDeferred, r(200));
      // The 14 Dec payment went to the 14 Dec period, not the deferred one.
      expect(ip.periods[1].status, InterestPeriodStatus.paid);
      expect(ip.overdueInterest, Money.zero);
      expect(ip.deferredOutstanding, r(200));
      expect(ip.interestDueToDate, r(200));
      // Payoff = principal + current I (21 Dec) + deferred.
      expect(ip.payoff(day(2026, 12, 20)), r(10400));

      final preview = ip.previewAllocation(r(10400), day(2026, 12, 20));
      expect(preview.interest, r(200));
      expect(preview.principal, r(10000));
      expect(preview.deferred, r(200));
      expect(preview.closesLoan, isTrue);

      final reversed =
          replay(interestLoan(), missed, day(2026, 12, 20), <ContractEvent>[
            defer,
            iev(
              'fr',
              ContractEventType.eventReversal,
              noonIst(day(2026, 12, 11)),
              reverses: 'f',
            ),
          ]);
      expect(reversed.deferredOutstanding, Money.zero);
      expect(reversed.overdueInterest, r(200));
      expect(reversed.periods[1].status, InterestPeriodStatus.overdue);
    });

    test('deferred interest is paid after principal, even past the last '
        'period, and then the loan closes', () {
      final ip = replay(
        interestLoan(),
        <LedgerTransaction>[
          ...missed,
          itx('big', 10200, day(2026, 12, 20)),
          itx('tail', 150, day(2026, 12, 29)),
          itx('tail2', 80, day(2026, 12, 30)),
        ],
        day(2026, 12, 30),
        <ContractEvent>[
          iev(
            'f',
            ContractEventType.interestDefer,
            actionAt,
            period: day(2026, 12, 7),
          ),
        ],
      );
      expect(_splits(ip), <_Split>[
        (200, 0, 0, 10000),
        (200, 10000, 0, 0),
        (0, 0, 150, 0),
        (0, 0, 50, 0),
      ]);
      // No period is generated once principal is 0.
      expect(ip.periods, hasLength(3));
      expect(ip.periods[0].status, InterestPeriodStatus.paid);
      expect(ip.periods[0].deferredPaid, r(200));
      expect(ip.closedOn, day(2026, 12, 30));
      expect(ip.excess, r(30));
      expect(ip.interestCollected, r(600));
      expect(ip.isClosedBy(day(2026, 12, 29)), isFalse);
      expect(ip.isClosedBy(day(2026, 12, 30)), isTrue);
    });

    test('deferred periods are paid oldest first', () {
      final ip = replay(
        interestLoan(),
        <LedgerTransaction>[itx('big', 10000, day(2026, 12, 17))],
        day(2026, 12, 17),
        <ContractEvent>[
          // Recorded out of period order.
          iev(
            'f2',
            ContractEventType.interestDefer,
            noonIst(day(2026, 12, 15)),
            period: day(2026, 12, 14),
          ),
          iev(
            'f1',
            ContractEventType.interestDefer,
            noonIst(day(2026, 12, 16)),
            period: day(2026, 12, 7),
          ),
        ],
      );
      // 17 Dec: I_3 (21 Dec) 200, then 9,800 principal; nothing deferred.
      expect(_splits(ip), <_Split>[(200, 9800, 0, 200)]);
      final pay = ip.previewAllocation(r(300), day(2026, 12, 18));
      expect(pay.principal, r(200));
      expect(pay.deferred, r(100));
      final after = replay(
        interestLoan(),
        <LedgerTransaction>[
          itx('big', 10000, day(2026, 12, 17)),
          itx('rest', 300, day(2026, 12, 18)),
        ],
        day(2026, 12, 18),
        <ContractEvent>[
          iev(
            'f2',
            ContractEventType.interestDefer,
            noonIst(day(2026, 12, 15)),
            period: day(2026, 12, 14),
          ),
          iev(
            'f1',
            ContractEventType.interestDefer,
            noonIst(day(2026, 12, 16)),
            period: day(2026, 12, 7),
          ),
        ],
      );
      expect(after.periods[0].deferredPaid, r(100));
      expect(after.periods[1].deferredPaid, Money.zero);
    });

    test('first non-reversed action per period wins; a reversed first '
        'action lets the next one apply', () {
      final waive = iev(
        'w',
        ContractEventType.interestWaive,
        actionAt,
        period: day(2026, 12, 7),
      );
      final defer = iev(
        'f',
        ContractEventType.interestDefer,
        noonIst(day(2026, 12, 11)),
        period: day(2026, 12, 7),
      );
      final both = replay(
        interestLoan(),
        missed,
        day(2026, 12, 15),
        <ContractEvent>[defer, waive],
      );
      expect(both.periods[0].status, InterestPeriodStatus.waived);
      expect(both.deferredOutstanding, Money.zero);

      final afterReversal =
          replay(interestLoan(), missed, day(2026, 12, 15), <ContractEvent>[
            waive,
            defer,
            iev(
              'wr',
              ContractEventType.eventReversal,
              noonIst(day(2026, 12, 12)),
              reverses: 'w',
            ),
          ]);
      expect(afterReversal.periods[0].status, InterestPeriodStatus.deferred);
    });

    test('actions on a missing or future period, malformed events and '
        'other contracts are ignored', () {
      final ip = replay(
        interestLoan(),
        missed,
        day(2026, 12, 15),
        <ContractEvent>[
          // Not due yet when recorded (period not generated at 10 Dec).
          iev(
            'x1',
            ContractEventType.interestWaive,
            actionAt,
            period: day(2026, 12, 28),
          ),
          // No such due date.
          iev(
            'x2',
            ContractEventType.interestWaive,
            actionAt,
            period: day(2026, 12, 8),
          ),
          // No period at all.
          iev('x3', ContractEventType.interestWaive, actionAt),
          // Rate change without effectiveFrom / rate.
          iev('x4', ContractEventType.rateChange, actionAt, after: 100),
          iev(
            'x5',
            ContractEventType.rateChange,
            actionAt,
            from: day(2026, 12, 14),
          ),
          // Reversal with no target.
          iev('x6', ContractEventType.eventReversal, actionAt),
          // Another contract.
          iev(
            'x7',
            ContractEventType.interestWaive,
            actionAt,
            period: day(2026, 12, 7),
            contractId: 'c2',
          ),
        ],
      );
      expect(ip.periods[1].status, InterestPeriodStatus.overdue);
      expect(ip.interestWaived, Money.zero);
      expect(ip.rateHistory, isEmpty);
      expect(ip.periods.every((InterestPeriod p) => p.rateBps == 200), isTrue);
    });

    test('an action on an already paid period changes nothing', () {
      final ip = replay(
        interestLoan(),
        <LedgerTransaction>[itx('p', 200, day(2026, 12, 7))],
        day(2026, 12, 10),
        <ContractEvent>[
          iev(
            'w',
            ContractEventType.interestWaive,
            actionAt,
            period: day(2026, 12, 7),
          ),
        ],
      );
      expect(ip.periods[0].status, InterestPeriodStatus.paid);
      expect(ip.interestWaived, Money.zero);
    });

    test('event action date is the IST date of clientRecordedAt', () {
      // 20:00 UTC on 13 Dec is 01:30 IST on 14 Dec.
      final waive = iev(
        'w',
        ContractEventType.interestWaive,
        DateTime.utc(2026, 12, 13, 20),
        period: day(2026, 12, 7),
      );
      final ip = replay(
        interestLoan(),
        missed,
        day(2026, 12, 15),
        <ContractEvent>[waive],
      );
      // Dated 14 Dec (IST) and recorded before the payment: the payment
      // finds period 1 already waived and pays period 2.
      expect(ip.periods[0].status, InterestPeriodStatus.waived);
      expect(ip.periods[1].status, InterestPeriodStatus.paid);
    });
  });

  group('rate change', () {
    final change = iev(
      'rc',
      ContractEventType.rateChange,
      noonIst(day(2026, 12, 22)),
      from: day(2026, 12, 28),
      before: 200,
      after: 150,
      note: 'Regular payer',
    );

    test('2% → 1.5% from 28 Dec; past periods keep their rate', () {
      final ip = replay(
        interestLoan(),
        referencePayments(withLast: false),
        day(2026, 12, 22),
        <ContractEvent>[change],
      );
      expect(ip.periods.map((InterestPeriod p) => p.rateBps), <int>[
        200,
        200,
        200,
        150,
      ]);
      expect(ip.periods[3].interest, r(147));
      expect(ip.periods[3].eventLabels, <String>['Rate 2% → 1.5%']);
      expect(ip.periods[2].eventLabels, isEmpty);
      expect(ip.rateBpsFor(day(2026, 12, 21)), 200);
      expect(ip.rateBpsFor(day(2027, 1, 4)), 150);
      final h = ip.rateHistory.single;
      expect(h.eventId, 'rc');
      expect(h.effectiveFrom, day(2026, 12, 28));
      expect(h.rateBpsBefore, 200);
      expect(h.rateBpsAfter, 150);
      expect(h.recordedByName, 'Kani');
      expect(h.recordedAt, noonIst(day(2026, 12, 22)));
      expect(h.note, 'Regular payer');
    });

    test('reversal of the rate change restores 2%', () {
      final ip = replay(
        interestLoan(),
        referencePayments(withLast: false),
        day(2026, 12, 22),
        <ContractEvent>[
          change,
          iev(
            'rcr',
            ContractEventType.eventReversal,
            noonIst(day(2026, 12, 23)),
            reverses: 'rc',
          ),
        ],
      );
      expect(ip.periods[3].interest, r(196));
      expect(ip.rateHistory, isEmpty);
    });

    test('latest effectiveFrom wins; ties go to the later record', () {
      final ip = replay(
        interestLoan(),
        const <LedgerTransaction>[],
        day(2026, 12, 22),
        <ContractEvent>[
          iev(
            'b',
            ContractEventType.rateChange,
            noonIst(day(2026, 12, 2)),
            from: day(2026, 12, 14),
            before: 200,
            after: 100,
          ),
          iev(
            'a',
            ContractEventType.rateChange,
            noonIst(day(2026, 12, 1)),
            from: day(2026, 12, 14),
            before: 200,
            after: 300,
          ),
          iev(
            'c',
            ContractEventType.rateChange,
            noonIst(day(2026, 12, 1)),
            from: day(2026, 12, 21),
            before: 100,
            after: 100,
          ),
        ],
      );
      expect(ip.periods.map((InterestPeriod p) => p.rateBps), <int>[
        200,
        100,
        100,
        100,
      ]);
      expect(ip.rateHistory.map((InterestRateChange h) => h.eventId), <String>[
        'a',
        'b',
        'c',
      ]);
      // Same rate again: no label.
      expect(ip.periods[2].eventLabels, isEmpty);
    });
  });

  group('fixed principal + interest', () {
    Contract fixed() => interestLoan(
      style: RepaymentStyle.fixedPrincipal,
      principalPerPeriodRs: 3000,
    );

    test('overdue principal parts, then the last-period remainder', () {
      final mid = replay(fixed(), <LedgerTransaction>[
        itx('p1', 3200, day(2026, 12, 7)),
      ], day(2026, 12, 20));
      expect(
        mid.periods.map(
          (InterestPeriod p) => (
            p.openingPrincipal.rupeesPart,
            p.interest.rupeesPart,
            p.principalPart.rupeesPart,
            p.status.name,
          ),
        ),
        <(int, int, int, String)>[
          (10000, 200, 3000, 'paid'),
          (7000, 140, 3000, 'overdue'),
          (7000, 140, 3000, 'upcoming'),
        ],
      );
      expect(mid.periods[1].unpaidPrincipalPart, r(3000));
      expect(mid.overdueInterest, r(140));
      expect(mid.overduePrincipalParts, r(3000));
      // 7,000 − 6,000 scheduled = 1,000 unscheduled → one more period.
      expect(mid.projectedLastDue, day(2026, 12, 28));
      expect(mid.nextDue!.amount, r(3140));
      expect(mid.payoff(day(2026, 12, 21)), r(7280));

      final ip = replay(fixed(), <LedgerTransaction>[
        itx('p1', 3200, day(2026, 12, 7)),
        itx('p3', 6280, day(2026, 12, 21)),
        itx('p4', 1020, day(2026, 12, 28)),
      ], day(2026, 12, 30));
      expect(_splits(ip), <_Split>[
        (200, 3000, 0, 7000),
        (280, 6000, 0, 1000),
        (20, 1000, 0, 0),
      ]);
      expect(ip.periods[3].principalPart, r(1000));
      expect(ip.periods[3].openingPrincipal, r(1000));
      // Closure stops periods: nothing after 28 Dec.
      expect(ip.periods, hasLength(4));
      expect(ip.closedOn, day(2026, 12, 28));
      expect(ip.nextDue, isNull);
      expect(ip.projectedLastDue, day(2026, 12, 28));
      expect(ip.payoff(day(2026, 12, 30)), Money.zero);
    });

    test('a partial payment pays overdue parts before Q_c', () {
      final ip = replay(fixed(), <LedgerTransaction>[
        itx('p1', 3200, day(2026, 12, 7)),
        itx('p3', 3500, day(2026, 12, 21)),
      ], day(2026, 12, 21));
      expect(ip.periods[1].paidPrincipal, r(3000));
      expect(ip.periods[2].paidPrincipal, r(220));
      expect(ip.periods[2].status, InterestPeriodStatus.partial);
    });

    test('an extra payment after closure is excess (no current period)', () {
      final ip = replay(fixed(), <LedgerTransaction>[
        itx('all', 10200, day(2026, 12, 5)),
        itx('dup', 500, day(2026, 12, 20)),
      ], day(2026, 12, 20));
      expect(ip.closedOn, day(2026, 12, 5));
      expect(ip.excess, r(500));
      expect(ip.allocations.last.excess, r(500));
      expect(ip.periods, hasLength(1));
    });

    test('fixed style without a principal part reads as open-ended', () {
      final ip = replay(
        interestLoan(style: RepaymentStyle.fixedPrincipal),
        const <LedgerTransaction>[],
        day(2026, 12, 8),
      );
      expect(ip.periods.first.principalPart, Money.zero);
      expect(ip.projectedLastDue, isNull);
    });
  });

  group('frequencies', () {
    test('semi-monthly periods on the 1st and 16th', () {
      final ip = replay(
        interestLoan(
          frequency: Frequency.semiMonthly,
          monthDays: <int>[1, 16],
          rateBps: 100,
          firstDue: day(2027, 1, 1),
          disbursedOn: day(2026, 12, 20),
        ),
        <LedgerTransaction>[itx('p', 600, day(2027, 1, 16))],
        day(2027, 1, 20),
      );
      expect(_rows(ip), <_Row>[
        ('2027-01-01', 10000, 100, 100, 'paid'),
        ('2027-01-16', 10000, 100, 100, 'paid'),
        ('2027-02-01', 9600, 96, 0, 'upcoming'),
      ]);
    });

    test('custom every 2 weeks on Monday; daily and monthly anchors', () {
      final custom = replay(
        interestLoan(
          frequency: Frequency.custom,
          everyNWeeks: 2,
          firstDue: day(2026, 12, 9),
        ),
        const <LedgerTransaction>[],
        day(2027, 1, 1),
      );
      expect(
        custom.periods.map((InterestPeriod p) => p.dueDate.toString()),
        <String>['2026-12-14', '2026-12-28', '2027-01-11'],
      );
      final monthly = replay(
        interestLoan(frequency: Frequency.monthly, weekday: null),
        const <LedgerTransaction>[],
        day(2027, 1, 8),
      );
      expect(
        monthly.periods.map((InterestPeriod p) => p.dueDate.toString()),
        <String>['2026-12-07', '2027-01-07', '2027-02-07'],
      );
    });
  });

  group('foreclosure', () {
    final paid1 = <LedgerTransaction>[itx('p1', 200, day(2026, 12, 7))];

    test('payoff in mid-period includes the full current interest', () {
      final ip = replay(interestLoan(), paid1, day(2026, 12, 10));
      expect(ip.payoff(day(2026, 12, 10)), r(10200));
      // A payoff further ahead generates the periods it needs.
      expect(ip.payoff(day(2026, 12, 20)), r(10400));
      final closing = replay(interestLoan(), <LedgerTransaction>[
        ...paid1,
        itx('close', 10200, day(2026, 12, 10)),
      ], day(2026, 12, 10));
      expect(closing.closedOn, day(2026, 12, 10));
      expect(closing.periods, hasLength(2));
      expect(closing.principalOutstanding, Money.zero);
      expect(closing.nextDue, isNull);
      expect(
        closing.previewAllocation(r(100), day(2026, 12, 11)).closesLoan,
        isFalse,
      );
    });

    test('owner waiver settle-for-less splits interest and principal', () {
      final t = DateTime.utc(2026, 12, 10, 6);
      final ip = replay(interestLoan(), <LedgerTransaction>[
        ...paid1,
        // Same batch: the waiver id sorts first but ranks after the cash.
        itx('a-waiver', 10100, day(2026, 12, 10), type: TxType.waiver, at: t),
        itx('z-cash', 100, day(2026, 12, 10), at: t),
      ], day(2026, 12, 10));
      expect(ip.allocations[1].txId, 'z-cash');
      expect(ip.allocations[1].interest, r(100));
      expect(ip.allocations[2].isWaiver, isTrue);
      expect(ip.interestWaived, r(100));
      expect(ip.principalWaived, r(10000));
      expect(ip.waiverTotal, r(10100));
      expect(ip.cashCollected, r(300));
      expect(ip.interestCollected, r(300));
      expect(ip.closedOn, day(2026, 12, 10));
      expect(ip.excess, Money.zero);
    });

    test('a waiver larger than needed leaves no excess; a reversed waiver '
        'is ignored', () {
      final ip = replay(interestLoan(), <LedgerTransaction>[
        ...paid1,
        itx('w', 20000, day(2026, 12, 10), type: TxType.waiver),
        itx('w2', 50, day(2026, 12, 9), type: TxType.waiver),
        itx(
          'w2r',
          50,
          day(2026, 12, 11),
          type: TxType.reversal,
          reverses: 'w2',
        ),
      ], day(2026, 12, 10));
      expect(ip.excess, Money.zero);
      expect(ip.allocations.last.excess, Money.zero);
      expect(ip.waiverTotal, r(20000));
      expect(ip.closedOn, day(2026, 12, 10));
    });
  });

  group('excess, closure and edge inputs', () {
    test('concurrent offline overpayment is reported as excess', () {
      final ip = replay(interestLoan(), <LedgerTransaction>[
        itx('a', 10200, day(2026, 12, 3)),
        itx('b', 10200, day(2026, 12, 3)),
      ], day(2026, 12, 3));
      expect(ip.excess, r(10200));
      expect(ip.closedOn, day(2026, 12, 3));
      expect(ip.periods, hasLength(1));
    });

    test('no payments: periods run to today plus the next one', () {
      final ip = replay(
        interestLoan(),
        const <LedgerTransaction>[],
        day(2026, 12, 14),
      );
      expect(ip.periods, hasLength(3));
      expect(ip.periods[1].status, InterestPeriodStatus.upcoming);
      expect(ip.interestDueToDate, r(400));
      expect(ip.overdueInterest, r(200));
    });

    test('a future-dated item extends the horizon', () {
      final ip = replay(interestLoan(), <LedgerTransaction>[
        itx('f', 200, day(2026, 12, 21)),
      ], day(2026, 12, 8));
      expect(ip.periods.last.dueDate, day(2026, 12, 28));
    });

    test('missing rate reads as 0%; zero principal is closed at once', () {
      final noRate = replay(
        interestLoan(rateBps: null),
        const <LedgerTransaction>[],
        day(2026, 12, 8),
      );
      expect(noRate.periods.first.interest, Money.zero);
      // Every period is "settled", so only one extra is added.
      expect(noRate.periods, hasLength(3));

      final zero = replay(interestLoan(sanctionedRs: 0), <LedgerTransaction>[
        itx('p', 10, day(2026, 12, 8)),
      ], day(2026, 12, 8));
      expect(zero.periods, isEmpty);
      expect(zero.closedOn, day(2026, 11, 30));
      expect(zero.excess, r(10));
    });

    test('period and allocation value helpers', () {
      final ip = replay(interestLoan(), referencePayments(), day(2026, 12, 28));
      expect(ip.periods.first.toString(), contains('#1 2026-12-07'));
      expect(ip.allocations.first.amount, r(200));
      expect(ip.allocations.first.date, day(2026, 12, 7));
      expect(ip.allocations.first.isWaiver, isFalse);
      expect(ip.contract.id, 'c1');
      expect(ip.today, day(2026, 12, 28));
    });
  });

  group('adapter (toContractProjection)', () {
    test('maps the reference loan at 22 Dec', () {
      final ip = replay(
        interestLoan(),
        referencePayments(withLast: false),
        day(2026, 12, 22),
      );
      final p = toContractProjection(ip);
      expect(p.interest, same(ip));
      expect(p.contract.id, 'c1');
      expect(p.today, day(2026, 12, 22));
      expect(p.rows, hasLength(4));
      for (final row in p.rows) {
        expect(row.installmentId, isNull);
        expect(row.kind, isNull);
        expect(row.isExtension, isFalse);
        expect(row.rescheduledOut, Money.zero);
        expect(row.scheduledAmount, row.due);
      }
      expect(p.rows.map((ProjectedRow r) => r.status), <RowStatus>[
        RowStatus.paid,
        RowStatus.paid,
        RowStatus.overdue,
        RowStatus.upcoming,
      ]);
      expect(p.rows.map((ProjectedRow r) => r.seq), <int>[1, 2, 3, 4]);
      expect(p.rows[1].due, r(200));
      expect(p.rows[1].paid, r(200));
      expect(p.rows[2].daysOverdue, 1);
      expect(p.outstanding, r(9996));
      expect(p.overdueAmount, r(196));
      expect(p.overdueCount, 1);
      expect(p.maxDaysOverdue, 1);
      expect(p.totalPaid, r(600));
      expect(p.totalWaived, Money.zero);
      expect(p.excess, Money.zero);
      expect(p.clearedBps, 200);
      expect(p.nextDue!.dueDate, day(2026, 12, 21));
      expect(p.maturityDate, day(2026, 12, 28));
      expect(p.cyclesTotal, 4);
      expect(p.cyclesPaid, 2);
    });

    test('statuses: due today, planned, partial, waived, deferred', () {
      final dueToday = toContractProjection(
        replay(interestLoan(), const <LedgerTransaction>[], day(2026, 12, 7)),
      );
      expect(dueToday.rows.first.status, RowStatus.dueToday);
      expect(dueToday.nextDue!.seq, 1);

      final monthly = toContractProjection(
        replay(
          interestLoan(
            frequency: Frequency.monthly,
            firstDue: day(2026, 12, 15),
          ),
          <LedgerTransaction>[itx('p', 50, day(2026, 12, 1))],
          day(2026, 12, 1),
        ),
      );
      expect(monthly.rows.first.status, RowStatus.planned);
      expect(monthly.rows.first.isPartial, isTrue);

      final events = <ContractEvent>[
        iev(
          'w',
          ContractEventType.interestWaive,
          noonIst(day(2026, 12, 15)),
          period: day(2026, 12, 7),
        ),
        iev(
          'f',
          ContractEventType.interestDefer,
          noonIst(day(2026, 12, 15)),
          period: day(2026, 12, 14),
        ),
      ];
      final ip = replay(
        interestLoan(),
        const <LedgerTransaction>[],
        day(2026, 12, 16),
        events,
      );
      final p = toContractProjection(ip);
      // Waived: 0 due, reads as paid. Deferred: owed at closing, upcoming.
      expect(p.rows[0].status, RowStatus.paid);
      expect(p.rows[0].due, Money.zero);
      expect(p.rows[1].status, RowStatus.upcoming);
      expect(p.rows[1].due, r(200));
      expect(p.rows[1].isOpen, isTrue);
      expect(p.overdueAmount, Money.zero);
      // The deferred row is not "next due": the 21 Dec one is.
      expect(p.nextDue!.dueDate, day(2026, 12, 21));
      expect(p.outstanding, r(10200));
    });

    test('fixed maturity = projected last; closed open-ended = last '
        'period; capitalised base for clearedBps', () {
      final fixed = toContractProjection(
        replay(
          interestLoan(
            style: RepaymentStyle.fixedPrincipal,
            principalPerPeriodRs: 2500,
          ),
          const <LedgerTransaction>[],
          day(2026, 12, 8),
        ),
      );
      expect(fixed.maturityDate, day(2026, 12, 28));

      final closed = toContractProjection(
        replay(interestLoan(), <LedgerTransaction>[
          itx('c', 10200, day(2026, 12, 3)),
        ], day(2026, 12, 20)),
      );
      expect(closed.maturityDate, day(2026, 12, 7));
      expect(closed.clearedBps, 10000);
      expect(closed.isSettled, isTrue);
      expect(closed.nextDue, isNull);

      final cap = toContractProjection(
        replay(
          interestLoan(),
          <LedgerTransaction>[itx('p', 5100, day(2026, 12, 14))],
          day(2026, 12, 15),
          <ContractEvent>[
            iev(
              'k',
              ContractEventType.interestCapitalise,
              noonIst(day(2026, 12, 10)),
              period: day(2026, 12, 7),
            ),
          ],
        ),
      );
      // 14 Dec is re-priced on ₹10,200 (₹204 interest), so ₹4,896
      // principal repaid of 10,200 (10,000 + 200 capitalised).
      expect(cap.clearedBps, 4800);

      final empty = toContractProjection(
        replay(
          interestLoan(sanctionedRs: 0),
          const <LedgerTransaction>[],
          day(2026, 12, 8),
        ),
      );
      expect(empty.rows, isEmpty);
      expect(empty.clearedBps, 0);
      expect(empty.maturityDate, day(2026, 12, 7));
    });
  });

  group('projectAny', () {
    test('routes upfront loans to projectContract (events ignored)', () {
      final c = interestLoan().copyWith(
        kind: ContractKind.upfront,
        sanctioned: r(1000),
        installmentAmount: r(500),
      );
      final installments = <Installment>[
        for (final (int i, CivilDate dd) in <(int, CivilDate)>[
          (1, day(2026, 12, 7)),
          (2, day(2026, 12, 14)),
        ])
          Installment(
            id: 'i$i',
            contractId: 'c1',
            borrowerId: 'b-c1',
            borrowerName: 'Ravi Kumar',
            loanNo: 1,
            seq: i,
            kind: InstallmentKind.base,
            dueDate: dd,
            amountDue: r(500),
            createdBy: 'uid',
            createdAt: DateTime.utc(2026),
          ),
      ];
      final p = projectAny(
        contract: c,
        installments: installments,
        transactions: <LedgerTransaction>[itx('p', 500, day(2026, 12, 7))],
        events: <ContractEvent>[
          iev(
            'w',
            ContractEventType.interestWaive,
            noonIst(day(2026, 12, 8)),
            period: day(2026, 12, 7),
          ),
        ],
        today: day(2026, 12, 8),
      );
      expect(p.interest, isNull);
      expect(p.rows.first.installmentId, 'i1');
      expect(p.outstanding, r(500));
    });

    test('routes interest loans through the replay and the adapter', () {
      final p = projectAny(
        contract: interestLoan(),
        installments: const <Installment>[],
        transactions: referencePayments(),
        today: day(2026, 12, 28),
      );
      expect(p.interest, isNotNull);
      expect(p.outstanding, r(9692));
    });
  });
}
