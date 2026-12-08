import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'ledger_fixtures.dart';

Set<String> _fields(List<ValidationError> e) =>
    e.map((ValidationError v) => v.field).toSet();

List<ValidationError> _terms(
  Frequency f, {
  int? weekday,
  int? monthDay,
  List<int>? monthDays,
  int? everyNWeeks,
}) => validateContractTerms(
  sanctioned: rs(100000),
  upfrontMode: UpfrontMode.flat,
  upfrontInput: 0,
  installmentAmount: rs(10000),
  frequency: f,
  preferredWeekday: weekday,
  preferredMonthDay: monthDay,
  scheduleMonthDays: monthDays,
  everyNWeeks: everyNWeeks,
  firstDueDate: d(2027, 1, 1),
  disbursedOn: d(2026, 12, 20),
);

void main() {
  group('validateInterestRateBps (1–5000)', () {
    test('accepts the bounds', () {
      expect(validateInterestRateBps(1), isEmpty);
      expect(validateInterestRateBps(200), isEmpty);
      expect(validateInterestRateBps(5000), isEmpty);
      expect(minInterestRateBps, 1);
      expect(maxInterestRateBps, 5000);
    });

    test('rejects null, 0 and above 5000', () {
      for (final bps in <int?>[null, 0, -5, 5001]) {
        expect(validateInterestRateBps(bps), const <ValidationError>[
          ValidationError(
            LedgerFields.interestRateBps,
            'Enter a rate between 0.01% and 50% per period.',
          ),
        ]);
      }
    });
  });

  group('validateScheduleMonthDays', () {
    test('accepts two distinct ascending days 1–31', () {
      expect(validateScheduleMonthDays(const <int>[1, 16]), isEmpty);
      expect(validateScheduleMonthDays(const <int>[30, 31]), isEmpty);
    });

    test('rejects missing, wrong count and out-of-range days', () {
      for (final days in <List<int>?>[
        null,
        const <int>[],
        const <int>[1],
        const <int>[1, 10, 20],
        const <int>[0, 16],
        const <int>[1, 32],
      ]) {
        expect(validateScheduleMonthDays(days), const <ValidationError>[
          ValidationError(
            LedgerFields.scheduleMonthDays,
            'Choose two collection days between 1 and 31.',
          ),
        ], reason: '$days');
      }
    });

    test('rejects equal or descending days', () {
      for (final days in <List<int>>[
        const <int>[16, 16],
        const <int>[16, 1],
      ]) {
        expect(validateScheduleMonthDays(days), const <ValidationError>[
          ValidationError(
            LedgerFields.scheduleMonthDays,
            'Choose two different days, the earlier one first.',
          ),
        ]);
      }
    });
  });

  group('validateEveryNWeeks (1–8)', () {
    test('accepts 1 to 8', () {
      for (var n = 1; n <= maxEveryNWeeks; n++) {
        expect(validateEveryNWeeks(n), isEmpty);
      }
    });

    test('rejects null, 0 and 9', () {
      for (final n in <int?>[null, 0, 9]) {
        expect(validateEveryNWeeks(n), const <ValidationError>[
          ValidationError(
            LedgerFields.everyNWeeks,
            'Choose every 1 to 8 weeks.',
          ),
        ]);
      }
    });
  });

  group('validatePrincipalPerPeriod', () {
    test('accepts more than ₹0 up to the principal', () {
      expect(validatePrincipalPerPeriod(rs(5000), rs(50000)), isEmpty);
      expect(validatePrincipalPerPeriod(rs(50000), rs(50000)), isEmpty);
      // An invalid principal is reported on its own field, not here.
      expect(validatePrincipalPerPeriod(rs(5000), Money.zero), isEmpty);
    });

    test('rejects null and ₹0', () {
      for (final m in <Money?>[null, Money.zero, const Money(-100)]) {
        expect(
          validatePrincipalPerPeriod(m, rs(50000)),
          const <ValidationError>[
            ValidationError(
              LedgerFields.principalPerPeriod,
              'Principal per period must be more than ₹0.',
            ),
          ],
        );
      }
    });

    test('rejects more than the principal', () {
      expect(
        validatePrincipalPerPeriod(rs(50001), rs(50000)),
        const <ValidationError>[
          ValidationError(
            LedgerFields.principalPerPeriod,
            'Principal per period cannot exceed the principal.',
          ),
        ],
      );
    });
  });

  group('validateContractTerms with the new frequencies', () {
    test('semi-monthly needs a valid date pair', () {
      expect(
        _terms(Frequency.semiMonthly, monthDays: const <int>[1, 16]),
        isEmpty,
      );
      expect(_fields(_terms(Frequency.semiMonthly)), <String>{
        LedgerFields.scheduleMonthDays,
      });
    });

    test('custom needs a weekday and N', () {
      expect(_terms(Frequency.custom, weekday: 1, everyNWeeks: 2), isEmpty);
      expect(_fields(_terms(Frequency.custom)), <String>{
        LedgerFields.preferredWeekday,
        LedgerFields.everyNWeeks,
      });
      expect(
        _fields(_terms(Frequency.custom, weekday: 8, everyNWeeks: 9)),
        <String>{LedgerFields.preferredWeekday, LedgerFields.everyNWeeks},
      );
    });

    test('existing frequencies are unchanged', () {
      expect(_terms(Frequency.daily), isEmpty);
      expect(_terms(Frequency.weekly, weekday: 3), isEmpty);
      expect(_fields(_terms(Frequency.weekly)), <String>{
        LedgerFields.preferredWeekday,
      });
      expect(_terms(Frequency.monthly, monthDay: 31), isEmpty);
      expect(_fields(_terms(Frequency.monthly)), <String>{
        LedgerFields.preferredMonthDay,
      });
    });

    test('validateFrequencyConfig alone', () {
      expect(validateFrequencyConfig(frequency: Frequency.daily), isEmpty);
      expect(
        _fields(
          validateFrequencyConfig(
            frequency: Frequency.custom,
            preferredWeekday: 0,
            everyNWeeks: 1,
          ),
        ),
        <String>{LedgerFields.preferredWeekday},
      );
    });
  });
}
