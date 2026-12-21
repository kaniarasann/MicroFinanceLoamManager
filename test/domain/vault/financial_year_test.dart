import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';

CivilDate d(int y, int m, int day) => CivilDate(y, m, day);

void main() {
  group('FinancialYear', () {
    test('1 Apr – 31 Mar, label and compact label', () {
      const fy = FinancialYear(2026);
      expect(fy.from, d(2026, 4, 1));
      expect(fy.to, d(2027, 3, 31));
      expect(fy.label, 'FY 2026-27');
      expect(fy.compactLabel, 'FY2026-27');
      expect(fy.toString(), 'FY 2026-27');
      expect(const FinancialYear(2099).label, 'FY 2099-00');
      expect(const FinancialYear(2008).label, 'FY 2008-09');
    });

    test('of(): 31 Mar belongs to the earlier FY, 1 Apr to the next (F-6)', () {
      expect(FinancialYear.of(d(2027, 3, 31)), const FinancialYear(2026));
      expect(FinancialYear.of(d(2027, 4, 1)), const FinancialYear(2027));
      expect(FinancialYear.of(d(2027, 1, 15)), const FinancialYear(2026));
      expect(FinancialYear.of(d(2026, 12, 31)), const FinancialYear(2026));
    });

    test('contains, previous, next, ordering, equality', () {
      const fy = FinancialYear(2026);
      expect(fy.contains(d(2026, 4, 1)), isTrue);
      expect(fy.contains(d(2027, 3, 31)), isTrue);
      expect(fy.contains(d(2026, 3, 31)), isFalse);
      expect(fy.contains(d(2027, 4, 1)), isFalse);
      expect(fy.previous, const FinancialYear(2025));
      expect(fy.next, const FinancialYear(2027));
      expect(fy.compareTo(fy.next), lessThan(0));
      expect(fy == const FinancialYear(2026), isTrue);
      expect(fy == fy.next, isFalse);
      // ignore: unrelated_type_equality_checks
      expect(fy == 2026, isFalse);
      expect(fy.hashCode, const FinancialYear(2026).hashCode);
      final sorted = <FinancialYear>[fy.next, fy, fy.previous]..sort();
      expect(sorted.first, fy.previous);
    });

    test('yearsBetween: mid-year start has no earlier year (F-5)', () {
      expect(
        FinancialYear.yearsBetween(d(2026, 9, 15), d(2026, 12, 17)),
        <FinancialYear>[const FinancialYear(2026)],
      );
      expect(
        FinancialYear.yearsBetween(d(2026, 9, 15), d(2028, 4, 1)),
        <FinancialYear>[
          const FinancialYear(2026),
          const FinancialYear(2027),
          const FinancialYear(2028),
        ],
      );
      // A skewed clock (today before the start) still lists the start's FY.
      expect(
        FinancialYear.yearsBetween(d(2027, 5, 1), d(2026, 5, 1)),
        <FinancialYear>[const FinancialYear(2027)],
      );
    });
  });

  group('vaultWindow', () {
    test('mid-year start: from the start to the FY end (F-5)', () {
      final w = vaultWindow(
        const FinancialYear(2026),
        d(2026, 9, 15),
        d(2027, 6, 1),
      );
      expect(w, DateWindow(d(2026, 9, 15), d(2027, 3, 31)));
      expect(w.isEmpty, isFalse);
      expect(w.contains(d(2026, 9, 15)), isTrue);
      expect(w.contains(d(2026, 9, 14)), isFalse);
      expect(w.contains(d(2027, 4, 1)), isFalse);
      expect(w.toString(), '2026-09-15..2027-03-31');
    });

    test('current FY ends today', () {
      final w = vaultWindow(
        const FinancialYear(2026),
        d(2026, 4, 1),
        d(2026, 12, 17),
      );
      expect(w.from, d(2026, 4, 1));
      expect(w.to, d(2026, 12, 17));
    });

    test('a year before the start or after today is empty', () {
      final before = vaultWindow(
        const FinancialYear(2025),
        d(2026, 9, 15),
        d(2026, 12, 17),
      );
      expect(before.isEmpty, isTrue);
      expect(before.contains(d(2026, 1, 1)), isFalse);
      final after = vaultWindow(
        const FinancialYear(2027),
        d(2026, 9, 15),
        d(2026, 12, 17),
      );
      expect(after.isEmpty, isTrue);
    });

    test('DateWindow equality', () {
      final a = DateWindow(d(2026, 4, 1), d(2026, 5, 1));
      expect(a == DateWindow(d(2026, 4, 1), d(2026, 5, 1)), isTrue);
      expect(a == DateWindow(d(2026, 4, 2), d(2026, 5, 1)), isFalse);
      // ignore: unrelated_type_equality_checks
      expect(a == 'x', isFalse);
      expect(a.hashCode, DateWindow(d(2026, 4, 1), d(2026, 5, 1)).hashCode);
    });
  });
}
