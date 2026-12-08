import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'ledger_fixtures.dart';

/// Successive due dates: the first on or after [from], then [count] − 1
/// steps of [nextDueDate].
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

List<CivilDate> _dates(List<PlannedInstallment> s) =>
    s.map((PlannedInstallment p) => p.dueDate).toList();

void main() {
  group('semi-monthly', () {
    const firstAndSixteenth = SchedulePrefs(monthDays: <int>[1, 16]);

    test('1 + 16: the 1st and 16th of every month', () {
      expect(
        _walk(d(2027, 1, 1), Frequency.semiMonthly, firstAndSixteenth, 6),
        <CivilDate>[
          d(2027, 1, 1),
          d(2027, 1, 16),
          d(2027, 2, 1),
          d(2027, 2, 16),
          d(2027, 3, 1),
          d(2027, 3, 16),
        ],
      );
    });

    test('a start between the two days lands on the next one', () {
      expect(
        firstDueOnOrAfter(
          d(2027, 1, 5),
          Frequency.semiMonthly,
          firstAndSixteenth,
        ),
        d(2027, 1, 16),
      );
      // After the 16th, the next is the 1st of the next month.
      expect(
        nextDueDate(d(2027, 1, 20), Frequency.semiMonthly, firstAndSixteenth),
        d(2027, 2, 1),
      );
      // Month end rolls into the new month.
      expect(
        nextDueDate(d(2027, 12, 31), Frequency.semiMonthly, firstAndSixteenth),
        d(2028, 1, 1),
      );
    });

    test('31st falls on the last day in February and April', () {
      const prefs = SchedulePrefs(monthDays: <int>[15, 31]);
      expect(
        _walk(d(2027, 1, 20), Frequency.semiMonthly, prefs, 8),
        <CivilDate>[
          d(2027, 1, 31),
          d(2027, 2, 15),
          d(2027, 2, 28),
          d(2027, 3, 15),
          d(2027, 3, 31),
          d(2027, 4, 15),
          d(2027, 4, 30),
          d(2027, 5, 15),
        ],
      );
      // Leap year: 29 Feb.
      expect(
        nextDueDate(d(2028, 2, 15), Frequency.semiMonthly, prefs),
        d(2028, 2, 29),
      );
    });

    test('clamping both days onto one date collapses them into one due', () {
      const prefs = SchedulePrefs(monthDays: <int>[30, 31]);
      expect(
        _walk(d(2027, 1, 30), Frequency.semiMonthly, prefs, 7),
        <CivilDate>[
          d(2027, 1, 30),
          d(2027, 1, 31),
          d(2027, 2, 28), // 30 and 31 both clamp to the 28th: one due
          d(2027, 3, 30),
          d(2027, 3, 31),
          d(2027, 4, 30), // 30 and 31 both clamp to the 30th: one due
          d(2027, 5, 30),
        ],
      );
    });

    test('no days (null or empty) defaults to the 1st and 16th', () {
      expect(defaultScheduleMonthDays, <int>[1, 16]);
      expect(nextDueDate(d(2027, 1, 5), Frequency.semiMonthly), d(2027, 1, 16));
      expect(
        nextDueDate(
          d(2027, 1, 16),
          Frequency.semiMonthly,
          const SchedulePrefs(monthDays: <int>[]),
        ),
        d(2027, 2, 1),
      );
    });
  });

  group('custom (every N weeks)', () {
    test('every 2 weeks on Monday from a Wednesday start', () {
      const prefs = SchedulePrefs(weekday: DateTime.monday, everyNWeeks: 2);
      // 9 Dec 2026 is a Wednesday; the first Monday on or after is the 14th.
      expect(d(2026, 12, 9).weekday, DateTime.wednesday);
      expect(_walk(d(2026, 12, 9), Frequency.custom, prefs, 4), <CivilDate>[
        d(2026, 12, 14),
        d(2026, 12, 28),
        d(2027, 1, 11),
        d(2027, 1, 25),
      ]);
    });

    test('a start on the weekday is the first due itself', () {
      const prefs = SchedulePrefs(weekday: DateTime.monday, everyNWeeks: 2);
      expect(
        firstDueOnOrAfter(d(2026, 12, 7), Frequency.custom, prefs),
        d(2026, 12, 7),
      );
    });

    test('an off-anchor date moves to the next weekday', () {
      const prefs = SchedulePrefs(weekday: DateTime.monday, everyNWeeks: 3);
      expect(
        nextDueDate(d(2026, 12, 8), Frequency.custom, prefs),
        d(2026, 12, 14),
      );
      expect(
        nextDueDate(d(2026, 12, 14), Frequency.custom, prefs),
        d(2027, 1, 4),
      );
    });

    test('no weekday: plain N-week steps from the start itself', () {
      const prefs = SchedulePrefs(everyNWeeks: 3);
      expect(
        firstDueOnOrAfter(d(2026, 12, 9), Frequency.custom, prefs),
        d(2026, 12, 9),
      );
      expect(
        nextDueDate(d(2026, 12, 9), Frequency.custom, prefs),
        d(2026, 12, 30),
      );
    });

    test('no N: every week', () {
      expect(
        nextDueDate(
          d(2026, 12, 7),
          Frequency.custom,
          const SchedulePrefs(weekday: DateTime.monday),
        ),
        d(2026, 12, 14),
      );
    });
  });

  group('generateSchedule with the new frequencies', () {
    test('upfront ₹1,00,000 at ₹30,000 semi-monthly (1 + 16)', () {
      final s = generateSchedule(
        sanctioned: rs(100000),
        installmentAmount: rs(30000),
        frequency: Frequency.semiMonthly,
        firstDueDate: d(2027, 1, 10),
        scheduleMonthDays: const <int>[1, 16],
      );
      expect(_dates(s), <CivilDate>[
        d(2027, 1, 16),
        d(2027, 2, 1),
        d(2027, 2, 16),
        d(2027, 3, 1),
      ]);
      expect(s.map((PlannedInstallment p) => p.amount), <Money>[
        rs(30000),
        rs(30000),
        rs(30000),
        rs(10000),
      ]);
    });

    test('upfront semi-monthly 15 + 31 across February', () {
      final s = generateSchedule(
        sanctioned: rs(40000),
        installmentAmount: rs(10000),
        frequency: Frequency.semiMonthly,
        firstDueDate: d(2027, 2, 1),
        scheduleMonthDays: const <int>[15, 31],
      );
      expect(_dates(s), <CivilDate>[
        d(2027, 2, 15),
        d(2027, 2, 28),
        d(2027, 3, 15),
        d(2027, 3, 31),
      ]);
    });

    test('upfront custom every 2 weeks on Monday', () {
      final s = generateSchedule(
        sanctioned: rs(30000),
        installmentAmount: rs(10000),
        frequency: Frequency.custom,
        firstDueDate: d(2026, 12, 9),
        preferredWeekday: DateTime.monday,
        everyNWeeks: 2,
      );
      expect(_dates(s), <CivilDate>[
        d(2026, 12, 14),
        d(2026, 12, 28),
        d(2027, 1, 11),
      ]);
    });

    test('custom without a weekday anchors on the first due date', () {
      final s = generateSchedule(
        sanctioned: rs(20000),
        installmentAmount: rs(10000),
        frequency: Frequency.custom,
        firstDueDate: d(2026, 12, 9),
        everyNWeeks: 4,
      );
      expect(_dates(s), <CivilDate>[d(2026, 12, 9), d(2027, 1, 6)]);
    });
  });

  group('SchedulePrefs', () {
    test('of(contract) reads every anchor', () {
      final c = makeContract(frequency: Frequency.custom, weekday: 1).copyWith(
        preferredMonthDay: 5,
        scheduleMonthDays: const <int>[1, 16],
        everyNWeeks: 2,
      );
      expect(
        SchedulePrefs.of(c),
        const SchedulePrefs(
          weekday: 1,
          monthDay: 5,
          monthDays: <int>[1, 16],
          everyNWeeks: 2,
        ),
      );
    });

    test('equality and hashCode include monthDays and everyNWeeks', () {
      const a = SchedulePrefs(monthDays: <int>[1, 16], everyNWeeks: 2);
      final b = SchedulePrefs(
        monthDays: List<int>.of(<int>[1, 16]),
        everyNWeeks: 2,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(
        a == const SchedulePrefs(monthDays: <int>[1, 15], everyNWeeks: 2),
        isFalse,
      );
      expect(
        a == const SchedulePrefs(monthDays: <int>[1], everyNWeeks: 2),
        isFalse,
      );
      expect(a == const SchedulePrefs(everyNWeeks: 2), isFalse);
      expect(const SchedulePrefs(everyNWeeks: 2) == a, isFalse);
      expect(
        a == const SchedulePrefs(monthDays: <int>[1, 16], everyNWeeks: 3),
        isFalse,
      );
      expect(const SchedulePrefs(), const SchedulePrefs());
      expect(const SchedulePrefs().hashCode, const SchedulePrefs().hashCode);
    });
  });

  group('projection auto-extension uses the contract anchors', () {
    test('a missed semi-monthly row is added on the next anchor date', () {
      final c = makeContract(
        frequency: Frequency.semiMonthly,
        weekday: null,
        sanctioned: rs(20000),
        installment: rs(10000),
        firstDue: d(2027, 1, 1),
        disbursedOn: d(2026, 12, 20),
      ).copyWith(scheduleMonthDays: const <int>[1, 16]);
      final rows = scheduleFor(c);
      expect(rows.map((Installment i) => i.dueDate), <CivilDate>[
        d(2027, 1, 1),
        d(2027, 1, 16),
      ]);
      final p = projectContract(
        contract: c,
        installments: rows,
        transactions: const <LedgerTransaction>[],
        today: d(2027, 1, 20),
      );
      final ext = p.rows.where((ProjectedRow r) => r.isExtension).toList();
      expect(ext, isNotEmpty);
      // Extension dates sit on the 1st / 16th, never before today.
      for (final r in ext) {
        expect(<int>[1, 16], contains(r.dueDate.day));
        expect(r.dueDate.isBefore(d(2027, 1, 20)), isFalse);
      }
    });
  });
}
