// Sprint 11 tester-added cases: frequency edge cases the implementation
// tests did not pin down.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../../helpers/model_fixtures.dart';
import 'ledger_fixtures.dart';

List<CivilDate> _walk(
  CivilDate from,
  Frequency f,
  SchedulePrefs prefs,
  int count,
) {
  final out = <CivilDate>[firstDueOnOrAfter(from, f, prefs)];
  while (out.length < count) {
    out.add(nextDueDate(out.last, f, prefs));
  }
  return out;
}

void main() {
  group('semi-monthly (tester)', () {
    test('1 + 31: 31 clamps to 29 Feb 2028, 28 Feb 2027, 30 Apr', () {
      const prefs = SchedulePrefs(monthDays: <int>[1, 31]);
      expect(_walk(d(2028, 2, 2), Frequency.semiMonthly, prefs, 4), <CivilDate>[
        d(2028, 2, 29),
        d(2028, 3, 1),
        d(2028, 3, 31),
        d(2028, 4, 1),
      ]);
      expect(
        nextDueDate(d(2027, 2, 1), Frequency.semiMonthly, prefs),
        d(2027, 2, 28),
      );
      expect(
        nextDueDate(d(2027, 4, 1), Frequency.semiMonthly, prefs),
        d(2027, 4, 30),
      );
    });

    test('30 + 31 collapse to a single 29 Feb 2028 due', () {
      const prefs = SchedulePrefs(monthDays: <int>[30, 31]);
      expect(_walk(d(2028, 1, 31), Frequency.semiMonthly, prefs, 3), <CivilDate>[
        d(2028, 1, 31),
        d(2028, 2, 29),
        d(2028, 3, 30),
      ]);
    });

    test('first due on the 16th itself is kept; on the 17th moves on', () {
      const prefs = SchedulePrefs(monthDays: <int>[1, 16]);
      expect(
        firstDueOnOrAfter(d(2027, 3, 16), Frequency.semiMonthly, prefs),
        d(2027, 3, 16),
      );
      expect(
        firstDueOnOrAfter(d(2027, 3, 17), Frequency.semiMonthly, prefs),
        d(2027, 4, 1),
      );
    });

    test('a full year of 1 + 16 has 24 dues, all on the 1st or 16th', () {
      const prefs = SchedulePrefs(monthDays: <int>[1, 16]);
      final dates = _walk(d(2027, 1, 1), Frequency.semiMonthly, prefs, 25);
      expect(dates.last, d(2028, 1, 1));
      for (final c in dates) {
        expect(<int>[1, 16], contains(c.day));
      }
    });
  });

  group('custom (tester)', () {
    test('N = 1 matches weekly for every weekday and start', () {
      for (var wd = 1; wd <= 7; wd++) {
        for (var off = 0; off < 7; off++) {
          final start = d(2026, 12, 7).addDays(off);
          final prefs = SchedulePrefs(weekday: wd, everyNWeeks: 1);
          expect(
            _walk(start, Frequency.custom, prefs, 10),
            _walk(start, Frequency.weekly, prefs, 10),
            reason: 'weekday $wd start $start',
          );
        }
      }
    });

    test('N = 8 on Friday from a Wednesday: first Friday, then +56 days', () {
      const prefs = SchedulePrefs(weekday: DateTime.friday, everyNWeeks: 8);
      expect(_walk(d(2026, 12, 9), Frequency.custom, prefs, 3), <CivilDate>[
        d(2026, 12, 11),
        d(2027, 2, 5),
        d(2027, 4, 2),
      ]);
    });

    test('upfront custom every 8 weeks: count and dates', () {
      final s = generateSchedule(
        sanctioned: rs(25000),
        installmentAmount: rs(10000),
        frequency: Frequency.custom,
        firstDueDate: d(2026, 12, 9),
        preferredWeekday: DateTime.monday,
        everyNWeeks: 8,
      );
      expect(s.length, 3);
      expect(s.map((PlannedInstallment p) => p.dueDate), <CivilDate>[
        d(2026, 12, 14),
        d(2027, 2, 8),
        d(2027, 4, 5),
      ]);
      expect(s.last.amount, rs(5000));
    });
  });

  group('existing frequencies unchanged (tester)', () {
    test('daily / weekly / monthly schedules', () {
      List<CivilDate> gen(Frequency f, {int? wd, int? md}) => generateSchedule(
        sanctioned: rs(30000),
        installmentAmount: rs(10000),
        frequency: f,
        firstDueDate: d(2027, 1, 31),
        preferredWeekday: wd,
        preferredMonthDay: md,
      ).map((PlannedInstallment p) => p.dueDate).toList();

      expect(gen(Frequency.daily), <CivilDate>[
        d(2027, 1, 31),
        d(2027, 2, 1),
        d(2027, 2, 2),
      ]);
      // 31 Jan 2027 is a Sunday; Monday anchor.
      expect(gen(Frequency.weekly, wd: DateTime.monday), <CivilDate>[
        d(2027, 2, 1),
        d(2027, 2, 8),
        d(2027, 2, 15),
      ]);
      expect(gen(Frequency.monthly), <CivilDate>[
        d(2027, 1, 31),
        d(2027, 2, 28),
        d(2027, 3, 31),
      ]);
    });
  });

  group('validators (tester)', () {
    test('rate boundaries 0 / 1 / 5000 / 5001', () {
      expect(validateInterestRateBps(0), isNotEmpty);
      expect(validateInterestRateBps(1), isEmpty);
      expect(validateInterestRateBps(5000), isEmpty);
      expect(validateInterestRateBps(5001), isNotEmpty);
    });

    test('everyNWeeks 0 / 1 / 8 / 9', () {
      expect(validateEveryNWeeks(0), isNotEmpty);
      expect(validateEveryNWeeks(1), isEmpty);
      expect(validateEveryNWeeks(8), isEmpty);
      expect(validateEveryNWeeks(9), isNotEmpty);
    });

    test('monthDays: duplicates, out of range, unsorted, negative', () {
      expect(validateScheduleMonthDays(const <int>[1, 1]), isNotEmpty);
      expect(validateScheduleMonthDays(const <int>[1, 32]), isNotEmpty);
      expect(validateScheduleMonthDays(const <int>[-1, 5]), isNotEmpty);
      expect(validateScheduleMonthDays(const <int>[31, 15]), isNotEmpty);
      expect(validateScheduleMonthDays(const <int>[15, 31]), isEmpty);
    });
  });

  group('JSON (tester)', () {
    test('Frequency semimonthly / custom wire values decode', () {
      final json =
          jsonDecode(jsonEncode(Fixtures.contract.toJson()))
              as Map<String, dynamic>;
      for (final (wire, f) in <(String, Frequency)>[
        ('semimonthly', Frequency.semiMonthly),
        ('custom', Frequency.custom),
      ]) {
        final c = Contract.fromJson(<String, dynamic>{
          ...json,
          'id': Fixtures.contract.id,
          'frequency': wire,
        });
        expect(c.frequency, f);
        expect(c.frequency.storedName, wire);
        expect(c.toJson()['frequency'], wire);
      }
    });
  });
}
