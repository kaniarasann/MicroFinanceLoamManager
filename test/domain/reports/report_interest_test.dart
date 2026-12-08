import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_builder.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/domain/reports/report_range.dart';

import '../ledger/interest_fixtures.dart';
import 'report_fixtures.dart' as rf;

/// December 2026, the month of the Section 1 reference loan.
final ReportRange december = ReportRange.custom(
  day(2026, 12, 1),
  day(2026, 12, 31),
);

/// Builds a report over [range] for interest loan(s) [loans] with the full
/// [history]; Q1 is the part of [history] dated in [range] (+ [extraQ1]).
ReportModel build({
  required List<LedgerTransaction> history,
  List<Contract>? loans,
  List<ContractEvent> events = const <ContractEvent>[],
  List<LedgerTransaction> extraQ1 = const <LedgerTransaction>[],
  ReportRange? range,
}) {
  final r = range ?? december;
  return buildReport(
    data: ReportData(
      transactions: <LedgerTransaction>[
        for (final t in history)
          if (r.contains(t.paidOn)) t,
        ...extraQ1,
      ],
      createdContracts: const <Contract>[],
      cancelledContracts: const <Contract>[],
      interestLoans: loans ?? <Contract>[interestLoan()],
      interestTransactions: history,
      contractEvents: events,
    ),
    range: r,
    sections: ReportSection.defaults,
    meta: rf.testMeta,
  );
}

typedef _Split = (int? interest, int? principal);

List<_Split> _itemSplits(ReportModel m) => <_Split>[
  for (final i in m.collectionItems)
    (i.interest?.rupeesPart, i.principal?.rupeesPart),
];

void main() {
  group('payment split from the replay', () {
    test('the reference payments: ₹792 interest, ₹308 principal', () {
      final m = build(history: referencePayments());
      expect(m.hasInterestLoans, isTrue);
      expect(_itemSplits(m), <_Split>[(200, 0), (200, 200), (392, 108)]);
      expect(m.summary.collected, r(1100));
      expect(m.summary.interestCollected, r(792));
      expect(m.summary.principalCollected, r(308));
      expect(m.summary.interestWaived, Money.zero);
      expect(m.summary.interestCapitalised, Money.zero);
      expect(m.interestActions, isEmpty);
    });

    test('the window keeps only splits of payments dated in it', () {
      final m = build(
        history: referencePayments(),
        range: ReportRange.custom(day(2026, 12, 1), day(2026, 12, 20)),
      );
      expect(_itemSplits(m), <_Split>[(200, 0), (200, 200)]);
      expect(m.summary.interestCollected, r(400));
      expect(m.summary.principalCollected, r(200));
    });

    test('earlier history outside the window still drives the split', () {
      // Only the 28 Dec payment is in the window; the replay still sees
      // the 7 and 14 Dec payments (Q7), so it splits ₹392 / ₹108.
      final m = build(
        history: referencePayments(),
        range: ReportRange.custom(day(2026, 12, 21), day(2026, 12, 31)),
      );
      expect(_itemSplits(m), <_Split>[(392, 108)]);
      expect(m.summary.collected, r(500));
    });

    test('a reversed payment and its reversal carry a zero split', () {
      final history = <LedgerTransaction>[
        ...referencePayments(withLast: false),
        itx(
          'r2',
          400,
          day(2026, 12, 15),
          type: TxType.reversal,
          reverses: 'p2',
        ),
      ];
      final m = build(history: history);
      expect(_itemSplits(m), <_Split>[(200, 0), (0, 0), (0, 0)]);
      expect(m.summary.collected, r(200));
      expect(m.summary.interestCollected, r(200));
      expect(m.summary.principalCollected, Money.zero);
    });

    test('a loan missing from Q5 is treated like an upfront loan', () {
      final m = build(history: referencePayments(), loans: const <Contract>[]);
      expect(m.hasInterestLoans, isFalse);
      expect(_itemSplits(m), <_Split>[
        (null, null),
        (null, null),
        (null, null),
      ]);
    });

    test('a duplicate or upfront contract in Q5 is replayed at most once', () {
      final m = build(
        history: referencePayments(),
        loans: <Contract>[interestLoan(), interestLoan(), rf.contract('u1')],
      );
      expect(m.summary.interestCollected, r(792));
    });
  });

  group('waivers and owner actions', () {
    test('an early-closure waiver splits into interest and principal', () {
      // 7 Dec ₹200 pays period 1; the 14 Dec waiver of ₹10,200 clears
      // period 2's ₹200 interest and the ₹10,000 principal.
      final history = <LedgerTransaction>[
        itx('p1', 200, day(2026, 12, 7)),
        itx('w1', 10200, day(2026, 12, 14), type: TxType.waiver),
      ];
      final m = build(history: history);
      expect(m.waivers, hasLength(1));
      expect(m.waivers.single.interest, r(200));
      expect(m.waivers.single.principal, r(10000));
      expect(m.summary.waived, r(10200));
      expect(m.summary.interestWaived, r(200));
      expect(m.summary.interestCollected, r(200));
    });

    test('a reversed waiver carries a zero split on both rows', () {
      final history = <LedgerTransaction>[
        itx('w1', 10200, day(2026, 12, 14), type: TxType.waiver),
        itx(
          'rw',
          10200,
          day(2026, 12, 15),
          type: TxType.reversal,
          reverses: 'w1',
        ),
      ];
      final m = build(history: history);
      // itx gives the reversal a mode; Q1 has the original, so it is a
      // waiver reversal.
      expect(m.waivers.map((WaiverRow w) => w.interest), <Money>[
        Money.zero,
        Money.zero,
      ]);
      expect(m.summary.interestWaived, Money.zero);
    });

    test('waive and capitalise count when recorded in the window', () {
      // Periods 7 and 14 Dec are missed; the owner waives 7 Dec on 10 Dec
      // and adds 14 Dec to principal on 16 Dec; a defer is not listed.
      final events = <ContractEvent>[
        iev(
          'e1',
          ContractEventType.interestWaive,
          noonIst(day(2026, 12, 10)),
          period: day(2026, 12, 7),
        ),
        iev(
          'e2',
          ContractEventType.interestCapitalise,
          noonIst(day(2026, 12, 16)),
          period: day(2026, 12, 14),
        ),
        iev(
          'e3',
          ContractEventType.interestDefer,
          noonIst(day(2026, 12, 22)),
          period: day(2026, 12, 21),
        ),
      ];
      final m = build(history: const <LedgerTransaction>[], events: events);
      expect(m.hasInterestLoans, isTrue);
      expect(
        m.interestActions
            .map(
              (InterestActionRow a) => (
                a.date.toString(),
                a.periodDueDate.toString(),
                a.kind,
                a.amount.rupeesPart,
                a.recordedBy,
              ),
            )
            .toList(),
        <(String, String, InterestActionKind, int, String)>[
          ('2026-12-10', '2026-12-07', InterestActionKind.waived, 200, 'Kani'),
          (
            '2026-12-16',
            '2026-12-14',
            InterestActionKind.capitalised,
            200,
            'Kani',
          ),
        ],
      );
      expect(m.summary.interestWaived, r(200));
      expect(m.summary.interestCapitalised, r(200));
      expect(InterestActionKind.waived.label, 'Interest waived');
      expect(InterestActionKind.capitalised.label, 'Added to principal');

      // A window ending 12 Dec has the waive only.
      final early = build(
        history: const <LedgerTransaction>[],
        events: events,
        range: ReportRange.custom(day(2026, 12, 1), day(2026, 12, 12)),
      );
      expect(early.interestActions, hasLength(1));
      expect(early.summary.interestWaived, r(200));
      expect(early.summary.interestCapitalised, Money.zero);
    });

    test('a reversed action is dropped by the replay', () {
      final events = <ContractEvent>[
        iev(
          'e1',
          ContractEventType.interestWaive,
          noonIst(day(2026, 12, 10)),
          period: day(2026, 12, 7),
        ),
        iev(
          'x1',
          ContractEventType.eventReversal,
          noonIst(day(2026, 12, 11)),
          reverses: 'e1',
        ),
      ];
      final m = build(history: const <LedgerTransaction>[], events: events);
      expect(m.interestActions, isEmpty);
      expect(m.hasInterestLoans, isFalse);
    });

    test('a waive of a fully paid period moves nothing and is not listed', () {
      final m = build(
        history: <LedgerTransaction>[itx('p1', 200, day(2026, 12, 7))],
        events: <ContractEvent>[
          iev(
            'e1',
            ContractEventType.interestWaive,
            noonIst(day(2026, 12, 10)),
            period: day(2026, 12, 7),
          ),
        ],
      );
      expect(m.interestActions, isEmpty);
      expect(m.summary.interestWaived, Money.zero);
    });
  });

  group('upfront loans unchanged', () {
    test('no interest loans: no split, all new figures zero', () {
      final m = buildReport(
        data: ReportData(
          transactions: <LedgerTransaction>[
            rf.tx(
              'p1',
              type: TxType.payment,
              amount: 500000,
              on: day(2026, 12, 3),
              mode: PaymentMode.cash,
            ),
            rf.tx(
              'w1',
              type: TxType.waiver,
              amount: 1000,
              on: day(2026, 12, 4),
            ),
          ],
          createdContracts: const <Contract>[],
          cancelledContracts: const <Contract>[],
        ),
        range: december,
        sections: ReportSection.defaults,
        meta: rf.testMeta,
      );
      expect(m.hasInterestLoans, isFalse);
      expect(m.collectionItems.single.interest, isNull);
      expect(m.collectionItems.single.hasSplit, isFalse);
      expect(m.waivers.single.hasSplit, isFalse);
      expect(m.summary.collected, const Money(500000));
      expect(m.summary.interestCollected, Money.zero);
      expect(m.summary.principalCollected, Money.zero);
      expect(m.summary.interestWaived, Money.zero);
      expect(m.summary.interestCapitalised, Money.zero);
      expect(m.interestActions, isEmpty);
      expect(m.withMeta(rf.testMeta).interestActions, isEmpty);
    });

    test('mixed: upfront entries stay unsplit next to interest ones', () {
      final m = build(
        history: referencePayments(),
        extraQ1: <LedgerTransaction>[
          rf.tx(
            'u1',
            type: TxType.payment,
            amount: 100000,
            on: day(2026, 12, 2),
            contractId: 'up1',
            mode: PaymentMode.upi,
          ),
        ],
      );
      expect(_itemSplits(m), <_Split>[
        (null, null),
        (200, 0),
        (200, 200),
        (392, 108),
      ]);
      expect(m.summary.collected, r(1100) + const Money(100000));
      expect(m.summary.interestCollected, r(792));
      expect(m.summary.principalCollected, r(308));
      // withMeta keeps the interest rows.
      final again = m.withMeta(rf.testMeta);
      expect(again.summary.interestCollected, r(792));
      expect(again.hasInterestLoans, isTrue);
    });
  });
}
