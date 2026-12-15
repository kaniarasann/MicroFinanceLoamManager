import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/contract_projection.dart';
import 'package:nordic_ledger/domain/ledger/portfolio_metrics.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_builder.dart';
import 'package:nordic_ledger/domain/reports/report_charts.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/domain/reports/report_range.dart';

import '../ledger/ledger_fixtures.dart' as lf;
import '../ledger/promise_fixtures.dart';
import 'report_fixtures.dart';

// Sprint 7 Task 15: report chart data (G-3, G-5).

const nov5 = CivilDate(2026, 11, 5);
const nov6 = CivilDate(2026, 11, 6);

ReportModel _model() => buildReport(
  data: ReportData(
    transactions: <LedgerTransaction>[
      tx(
        'p1',
        type: TxType.payment,
        amount: 800000,
        on: nov5,
        mode: PaymentMode.cash,
      ),
      tx(
        'p2',
        type: TxType.payment,
        amount: 400000,
        on: nov6,
        mode: PaymentMode.upi,
      ),
      tx(
        'r1',
        type: TxType.reversal,
        amount: 100000,
        on: nov6,
        mode: PaymentMode.cash,
        reverses: 'p1',
      ),
      tx('p3', type: TxType.payment, amount: 50000, on: nov6),
    ],
    createdContracts: const <Contract>[],
    cancelledContracts: const <Contract>[],
    promises: <Promise>[
      promiseDoc(
        'k',
        contractId: 'c1',
        amount: const Money(100),
        recordedOn: nov5,
      ),
      promiseDoc(
        'b',
        contractId: 'c2',
        amount: const Money(100),
        recordedOn: nov5,
      ),
      promiseDoc(
        'o',
        contractId: 'c3',
        amount: const Money(100),
        recordedOn: const CivilDate(2026, 11, 29),
      ),
    ],
  ),
  range: november,
  sections: ReportSection.recommended,
  meta: testMeta,
  dueByDay: <CivilDate, Money>{
    nov5: const Money(1000000),
    nov6: const Money(500000),
  },
);

void main() {
  group('dailyDueVsCollected', () {
    test('one zero-filled bar per day; due and collected per day', () {
      final days = dailyDueVsCollected(
        ReportRange.custom(nov5, const CivilDate(2026, 11, 7)),
        dueByDay: <CivilDate, Money>{
          nov5: const Money(300),
          const CivilDate(2026, 11, 8): const Money(999),
        },
        collectionsByDay: const <DayTotal>[
          DayTotal(
            date: nov6,
            paymentCount: 1,
            gross: Money(500),
            reversed: Money(100),
          ),
          DayTotal(
            date: CivilDate(2026, 11, 9),
            paymentCount: 1,
            gross: Money(7),
            reversed: Money.zero,
          ),
        ],
      );
      expect(days.map((DailyDueCollected d) => d.date), <CivilDate>[
        nov5,
        nov6,
        const CivilDate(2026, 11, 7),
      ]);
      expect(days[0].due, const Money(300));
      expect(days[0].collected, Money.zero);
      expect(days[1].due, Money.zero);
      expect(days[1].collected, const Money(400));
      expect(days[2].due, Money.zero);
    });

    test('G-5: Σ collected equals the report\'s Collected', () {
      final m = _model();
      final days = dailyDueVsCollectedOf(m);
      expect(days, hasLength(30));
      expect(
        Money.sum(days.map((DailyDueCollected d) => d.collected)),
        m.summary.collected,
      );
      expect(
        Money.sum(days.map((DailyDueCollected d) => d.due)),
        const Money(1500000),
      );
      for (final t in m.collectionsByDay) {
        expect(
          days.firstWhere((DailyDueCollected d) => d.date == t.date).collected,
          t.net,
        );
      }
    });

    test('summary line', () {
      final m = _model();
      expect(
        dailyDueVsCollectedSummary(dailyDueVsCollectedOf(m)),
        'Collected ₹11,500 of ₹15,000 due over 30 days (77%).',
      );
      expect(
        dailyDueVsCollectedSummary(const <DailyDueCollected>[
          DailyDueCollected(date: nov5, due: Money.zero, collected: Money.zero),
        ]),
        'Nothing was due or collected in this range.',
      );
      expect(
        dailyDueVsCollectedSummary(const <DailyDueCollected>[
          DailyDueCollected(
            date: nov5,
            due: Money.zero,
            collected: Money(10000),
          ),
        ]),
        'Collected ₹100 on this day; nothing was due.',
      );
      expect(
        dailyDueVsCollectedSummary(const <DailyDueCollected>[
          DailyDueCollected(
            date: nov5,
            due: Money(20000),
            collected: Money(10000),
          ),
        ]),
        'Collected ₹100 of ₹200 due on this day (50%).',
      );
      expect(
        dailyDueVsCollectedSummary(const <DailyDueCollected>[]),
        'Nothing was due or collected in this range.',
      );
    });
  });

  group('collectionsByMode', () {
    test('one bar per mode, net of reversals; Σ = Collected (G-5)', () {
      final m = _model();
      final bars = collectionsByMode(m.collectionsByMode);
      expect(bars.map((ModeBar b) => b.label), <String>[
        'Cash',
        'UPI',
        'Bank',
        'Not recorded',
      ]);
      expect(bars[0].mode, PaymentMode.cash);
      expect(bars[0].amount, const Money(700000));
      expect(bars[0].paymentCount, 1);
      expect(bars[3].mode, isNull);
      expect(bars[3].amount, const Money(50000));
      expect(Money.sum(bars.map((ModeBar b) => b.amount)), m.summary.collected);
      expect(
        collectionsByModeSummary(bars),
        'Cash ₹7,000 · UPI ₹4,000 · Bank ₹0 · Not recorded ₹500. '
        'Total ₹11,500.',
      );
    });

    test('empty range', () {
      final bars = collectionsByMode(const <ModeTotal>[
        ModeTotal(
          mode: PaymentMode.cash,
          paymentCount: 0,
          reversalCount: 0,
          gross: Money.zero,
          reversed: Money.zero,
        ),
      ]);
      expect(collectionsByModeSummary(bars), 'No collections in this range.');
      expect(
        collectionsByModeSummary(const <ModeBar>[]),
        'No collections in this range.',
      );
    });

    test('a reversal-only mode still counts as activity', () {
      const bars = <ModeBar>[
        ModeBar(mode: PaymentMode.bank, amount: Money(-10000), paymentCount: 0),
      ];
      expect(collectionsByModeSummary(bars), 'Bank −₹100. Total −₹100.');
    });
  });

  group('promiseOutcomeCounts', () {
    test('counts the Promises rows by outcome; total = rows (G-5)', () {
      final m = buildReport(
        data: ReportData(
          transactions: <LedgerTransaction>[
            tx(
              'k1',
              type: TxType.payment,
              amount: 100,
              on: nov6,
              mode: PaymentMode.cash,
            ),
          ],
          createdContracts: const <Contract>[],
          cancelledContracts: const <Contract>[],
          promises: <Promise>[
            promiseDoc(
              'k',
              contractId: 'c1',
              amount: const Money(100),
              recordedOn: nov5,
            ),
            promiseDoc(
              'b',
              contractId: 'c2',
              amount: const Money(100),
              recordedOn: nov5,
            ),
            promiseDoc(
              'o',
              contractId: 'c3',
              amount: const Money(100),
              recordedOn: const CivilDate(2026, 11, 29),
            ),
            promiseDoc(
              'w',
              contractId: 'c4',
              amount: const Money(100),
              recordedOn: nov5,
            ),
            Promise(
              id: 'ww',
              type: PromiseType.withdrawal,
              contractId: 'c4',
              borrowerId: 'b-c4',
              loanNo: 1,
              recordedOnDate: nov5,
              withdrawsId: 'w',
              activityId: 'a',
              recordedBy: 'u',
              recordedByName: 'Kani',
              clientRecordedAt: DateTime.utc(2026, 11, 5, 7),
            ),
          ],
        ),
        range: november,
        sections: ReportSection.recommended,
        meta: testMeta,
      );
      final c = promiseOutcomeCounts(m.promises);
      expect(c.kept, 1);
      expect(c.broken, 1);
      expect(c.open, 1);
      expect(c.withdrawn, 1);
      expect(c.total, m.promises.length);
      expect(c.of(PromiseOutcome.kept), 1);
      expect(c.of(PromiseOutcome.broken), 1);
      expect(c.of(PromiseOutcome.open), 1);
      expect(c.of(PromiseOutcome.withdrawn), 1);
      expect(c.keptBps, 5000);
      expect(
        promiseOutcomeSummary(c),
        '4 promises: 1 kept, 1 broken, 1 open, 1 withdrawn (50% kept).',
      );
    });

    test('none recorded; one open (no rate yet)', () {
      final none = promiseOutcomeCounts(const <PromiseRow>[]);
      expect(none.total, 0);
      expect(none.keptBps, 0);
      expect(
        promiseOutcomeSummary(none),
        'No promises recorded in this range.',
      );
      const one = PromiseOutcomeCounts(
        kept: 0,
        broken: 0,
        open: 1,
        withdrawn: 0,
      );
      expect(
        promiseOutcomeSummary(one),
        '1 promise: 0 kept, 0 broken, 1 open, 0 withdrawn.',
      );
    });

    test('formatBpsPercent rounds half up', () {
      expect(formatBpsPercent(6666), '67%');
      expect(formatBpsPercent(6649), '66%');
      expect(formatBpsPercent(10000), '100%');
    });
  });

  group('dueByDayFrom', () {
    test('the calendar\'s scheduled due per day, across months', () {
      final c = lf.makeContract();
      final today = lf.d(2023, 10, 24);
      final m = computePortfolio(
        projections: <ContractProjection>[
          lf.project(c, const <LedgerTransaction>[], today),
        ],
        allTransactions: const <LedgerTransaction>[],
        today: today,
        contractsById: <String, Contract>{c.id: c},
      );
      final due = dueByDayFrom(
        m,
        ReportRange.custom(lf.d(2023, 10, 31), lf.d(2023, 11, 13)),
      );
      expect(due, <CivilDate, Money>{
        lf.d(2023, 10, 31): lf.rs(10000),
        lf.d(2023, 11, 7): lf.rs(10000),
      });
      final calendarNov = m.calendarBuckets(2023, 11);
      expect(due[lf.d(2023, 11, 7)], calendarNov[6].scheduled);
    });
  });
}
