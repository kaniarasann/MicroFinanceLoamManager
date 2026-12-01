import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/reports/report_range.dart';

void main() {
  const today = CivilDate(2026, 11, 20);

  group('ReportRange presets', () {
    test('this month runs from the 1st to today', () {
      final r = ReportRange.thisMonth(today);
      expect(r.kind, ReportRangeKind.thisMonth);
      expect(r.from, const CivilDate(2026, 11, 1));
      expect(r.to, today);
      expect(r.days, 20);
    });

    test('last month is the whole previous calendar month', () {
      final r = ReportRange.lastMonth(today);
      expect(r.kind, ReportRangeKind.lastMonth);
      expect(r.from, const CivilDate(2026, 10, 1));
      expect(r.to, const CivilDate(2026, 10, 31));
      expect(r.days, 31);
    });

    test('last month across a year boundary and a leap February', () {
      final jan = ReportRange.lastMonth(const CivilDate(2027, 1, 5));
      expect(jan.from, const CivilDate(2026, 12, 1));
      expect(jan.to, const CivilDate(2026, 12, 31));
      final mar = ReportRange.lastMonth(const CivilDate(2028, 3, 31));
      expect(mar.from, const CivilDate(2028, 2, 1));
      expect(mar.to, const CivilDate(2028, 2, 29));
    });

    test('contains is inclusive on both ends', () {
      final r = ReportRange.lastMonth(today);
      expect(r.contains(const CivilDate(2026, 10, 1)), isTrue);
      expect(r.contains(const CivilDate(2026, 10, 31)), isTrue);
      expect(r.contains(const CivilDate(2026, 9, 30)), isFalse);
      expect(r.contains(const CivilDate(2026, 11, 1)), isFalse);
    });
  });

  group('ReportRange.custom validation', () {
    test('accepts from == to (one day)', () {
      final r = ReportRange.custom(today, today);
      expect(r.kind, ReportRangeKind.custom);
      expect(r.days, 1);
    });

    test('accepts exactly 366 days', () {
      const from = CivilDate(2025, 11, 20);
      final to = from.addDays(365);
      expect(ReportRange.validateCustom(from, to), isNull);
      expect(ReportRange.custom(from, to).days, ReportRange.maxDays);
    });

    test('rejects 367 days', () {
      const from = CivilDate(2025, 11, 20);
      final to = from.addDays(366);
      expect(ReportRange.validateCustom(from, to), ReportRange.tooLongMessage);
      expect(() => ReportRange.custom(from, to), throwsArgumentError);
    });

    test('rejects from after to', () {
      expect(
        ReportRange.validateCustom(today, today.addDays(-1)),
        ReportRange.fromAfterToMessage,
      );
      expect(
        () => ReportRange.custom(today, today.addDays(-1)),
        throwsArgumentError,
      );
    });
  });

  group('equality and labels', () {
    test('value equality on kind and dates', () {
      expect(ReportRange.thisMonth(today), ReportRange.thisMonth(today));
      expect(
        ReportRange.thisMonth(today).hashCode,
        ReportRange.thisMonth(today).hashCode,
      );
      expect(
        ReportRange.thisMonth(today) ==
            ReportRange.custom(const CivilDate(2026, 11, 1), today),
        isFalse,
      );
      expect(ReportRange.thisMonth(today) == Object(), isFalse);
    });

    test('label: whole month, month to date, or a span', () {
      expect(ReportRange.lastMonth(today).label, 'October 2026');
      expect(ReportRange.thisMonth(today).label, '1 Nov 2026 – 20 Nov 2026');
      expect(
        ReportRange.custom(today, today).label,
        '20 Nov 2026 – 20 Nov 2026',
      );
    });

    test('toString names the dates', () {
      expect(
        ReportRange.lastMonth(today).toString(),
        'ReportRange(lastMonth, 2026-10-01..2026-10-31)',
      );
    });
  });

  group('IST helpers', () {
    test('istCivilDateOf converts a UTC instant to the IST day', () {
      // 18:29 UTC = 23:59 IST same day; 18:30 UTC = 00:00 IST next day.
      expect(
        istCivilDateOf(DateTime.utc(2026, 10, 31, 18, 29)),
        const CivilDate(2026, 10, 31),
      );
      expect(
        istCivilDateOf(DateTime.utc(2026, 10, 31, 18, 30)),
        const CivilDate(2026, 11, 1),
      );
    });

    test('istStartOfDayUtc is 18:30 UTC on the previous day', () {
      expect(
        istStartOfDayUtc(const CivilDate(2026, 11, 1)),
        DateTime.utc(2026, 10, 31, 18, 30),
      );
    });
  });
}
