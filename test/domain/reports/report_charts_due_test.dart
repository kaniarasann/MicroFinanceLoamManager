import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_builder.dart';
import 'package:nordic_ledger/domain/reports/report_charts.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/domain/reports/report_range.dart';

import 'report_fixtures.dart';

// Sprint 7 Task 16: due per day is reliable only from the dashboard's
// history window start. Before it, the chart shows collected only and
// says so; an under-stated due bar is never drawn.

const nov5 = CivilDate(2026, 11, 5);
const nov20 = CivilDate(2026, 11, 20);

List<DayTotal> _collected(Map<CivilDate, int> byDay) => <DayTotal>[
  for (final e in byDay.entries)
    DayTotal(
      date: e.key,
      paymentCount: 1,
      gross: Money(e.value),
      reversed: Money.zero,
      attachmentCount: 0,
    ),
];

void main() {
  final due = <CivilDate, Money>{
    nov5: const Money(100000),
    nov20: const Money(200000),
  };
  final collected = _collected(<CivilDate, int>{nov5: 50000, nov20: 150000});

  group('dailyDueVsCollected(dueFrom:)', () {
    test('null dueFrom: due shown every day (as before)', () {
      final days = dailyDueVsCollected(
        november,
        dueByDay: due,
        collectionsByDay: collected,
      );
      expect(days.every((DailyDueCollected d) => d.dueShown), isTrue);
      expect(days[4].due, const Money(100000));
      expect(
        dailyDueVsCollectedSummary(days),
        'Collected ₹2,000 of ₹3,000 due over 30 days (67%).',
      );
    });

    test('days before dueFrom: no due, collected kept', () {
      final days = dailyDueVsCollected(
        november,
        dueByDay: due,
        collectionsByDay: collected,
        dueFrom: const CivilDate(2026, 11, 10),
      );
      expect(days[4].dueShown, isFalse);
      expect(days[4].due, Money.zero);
      expect(days[4].collected, const Money(50000));
      expect(days[19].dueShown, isTrue);
      expect(days[19].due, const Money(200000));
      expect(
        dailyDueVsCollectedSummary(days),
        'Collected ₹2,000 over 30 days. From 10 Nov: ₹1,500 of ₹2,000 due '
        '(75%).',
      );
    });

    test('partial window with nothing due after it', () {
      final days = dailyDueVsCollected(
        november,
        dueByDay: <CivilDate, Money>{nov5: const Money(100000)},
        collectionsByDay: collected,
        dueFrom: const CivilDate(2026, 11, 10),
      );
      expect(
        dailyDueVsCollectedSummary(days),
        'Collected ₹2,000 over 30 days. Nothing was due from 10 Nov.',
      );
    });

    test('the whole range before dueFrom: due not available', () {
      final days = dailyDueVsCollected(
        november,
        dueByDay: due,
        collectionsByDay: collected,
        dueFrom: const CivilDate(2026, 12, 1),
      );
      expect(days.any((DailyDueCollected d) => d.dueShown), isFalse);
      expect(
        dailyDueVsCollectedSummary(days),
        'Collected ₹2,000 over 30 days; due is not available for this range.',
      );
    });
  });

  group('dueReliabilityCaption', () {
    test('null when due is reliable for the whole range', () {
      expect(dueReliabilityCaption(november, null), isNull);
      expect(
        dueReliabilityCaption(november, const CivilDate(2026, 11, 1)),
        isNull,
      );
      expect(
        dueReliabilityCaption(november, const CivilDate(2025, 1, 1)),
        isNull,
      );
    });

    test('a range that starts before the window', () {
      expect(
        dueReliabilityCaption(november, const CivilDate(2026, 11, 10)),
        'Due shown from 10 Nov; collected shown for the full range.',
      );
    });

    test('a range entirely before the window', () {
      expect(
        dueReliabilityCaption(november, const CivilDate(2026, 12, 1)),
        'Due is not shown (before 1 Dec 2026, older than the ledger history '
        'on this phone); collected shown for the full range.',
      );
    });
  });

  group('buildReport(dueReliableFrom:)', () {
    ReportModel build(CivilDate? from) => buildReport(
      data: ReportData(
        transactions: <LedgerTransaction>[
          tx(
            'p',
            type: TxType.payment,
            amount: 50000,
            on: nov5,
            mode: PaymentMode.cash,
          ),
        ],
        createdContracts: const <Contract>[],
        cancelledContracts: const <Contract>[],
      ),
      range: november,
      sections: ReportSection.recommended,
      meta: testMeta,
      dueByDay: due,
      dueReliableFrom: from,
    );

    test('kept only when the range starts before it', () {
      expect(build(null).dueReliableFrom, isNull);
      expect(build(const CivilDate(2026, 10, 1)).dueReliableFrom, isNull);
      final m = build(const CivilDate(2026, 11, 10));
      expect(m.dueReliableFrom, const CivilDate(2026, 11, 10));
      expect(
        m.withMeta(testMeta).dueReliableFrom,
        const CivilDate(2026, 11, 10),
      );
      final days = dailyDueVsCollectedOf(m);
      expect(days[4].dueShown, isFalse);
      expect(days[4].collected, const Money(50000));
    });

    test('Today: a single-day range', () {
      final day = ReportRange.today(nov5);
      final days = dailyDueVsCollected(
        day,
        dueByDay: due,
        collectionsByDay: collected,
      );
      expect(days, hasLength(1));
      expect(
        dailyDueVsCollectedSummary(days),
        'Collected ₹500 of ₹1,000 due on this day (50%).',
      );
    });
  });
}
