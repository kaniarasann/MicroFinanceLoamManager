import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'ledger_fixtures.dart';

List<Money> _amounts(List<PlannedInstallment> s) =>
    s.map((PlannedInstallment p) => p.amount).toList();

List<CivilDate> _dates(List<PlannedInstallment> s) =>
    s.map((PlannedInstallment p) => p.dueDate).toList();

Money _sum(List<PlannedInstallment> s) =>
    s.fold(Money.zero, (Money acc, PlannedInstallment p) => acc + p.amount);

List<PlannedInstallment> _gen(
  Money sanctioned,
  Money installment, {
  int? tenure,
  Frequency frequency = Frequency.daily,
  int? weekday,
  int? monthDay,
}) => generateSchedule(
  sanctioned: sanctioned,
  installmentAmount: installment,
  frequency: frequency,
  firstDueDate: d(2024, 1, 31),
  preferredWeekday: weekday,
  preferredMonthDay: monthDay,
  tenure: tenure,
);

List<ValidationError> _validate(
  Money sanctioned,
  Money installment, {
  int? tenure,
}) => validateContractTerms(
  sanctioned: sanctioned,
  upfrontMode: UpfrontMode.flat,
  upfrontInput: 0,
  installmentAmount: installment,
  frequency: Frequency.daily,
  firstDueDate: d(2024, 1, 31),
  disbursedOn: d(2024, 1, 1),
  tenure: tenure,
);

List<ValidationError> _countErrors(List<ValidationError> errors) => errors
    .where((ValidationError e) => e.field == LedgerFields.installmentCount)
    .toList();

const String _tenureMsg8 =
    'Choose 1 to 8 instalments. More would leave the last instalment at '
    '₹0 or less.';

void main() {
  group('maxTenure', () {
    test('is ⌈sanctioned / installment⌉ below the cap', () {
      expect(maxTenure(rs(150000), rs(20000)), 8);
      expect(maxTenure(rs(100000), rs(20000)), 5);
    });

    test('is capped at maxInstallmentCount', () {
      expect(maxTenure(rs(100000), rs(100)), maxInstallmentCount);
      expect(maxTenure(rs(36600), rs(100)), maxInstallmentCount);
    });
  });

  group('generateSchedule with a tenure', () {
    test('₹1,50,000 / ₹20,000 / 7 → six × ₹20,000 + one ₹30,000', () {
      final s = _gen(rs(150000), rs(20000), tenure: 7);
      expect(_amounts(s), <Money>[
        ...List<Money>.filled(6, rs(20000)),
        rs(30000),
      ]);
      expect(s.map((PlannedInstallment p) => p.seq), <int>[
        1, 2, 3, 4, 5, 6, 7, //
      ]);
      expect(_sum(s), rs(150000));
    });

    test('null tenure keeps today\'s rows (8 rows, last ₹10,000)', () {
      final s = _gen(rs(150000), rs(20000));
      expect(s, hasLength(8));
      expect(s.last.amount, rs(10000));
      expect(_amounts(s).take(7), everyElement(rs(20000)));
      expect(_sum(s), rs(150000));
    });

    test('tenure = max equals the blank result', () {
      final max = maxTenure(rs(150000), rs(20000));
      expect(
        _gen(rs(150000), rs(20000), tenure: max),
        _gen(rs(150000), rs(20000)),
      );
    });

    test('exact multiple ₹1,00,000 / ₹20,000 / 4 → last ₹40,000', () {
      final s = _gen(rs(100000), rs(20000), tenure: 4);
      expect(_amounts(s), <Money>[rs(20000), rs(20000), rs(20000), rs(40000)]);
      expect(_sum(s), rs(100000));
    });

    test('tenure 1 is a single row of the whole amount', () {
      final s = _gen(rs(150000), rs(20000), tenure: 1);
      expect(_amounts(s), <Money>[rs(150000)]);
    });

    test('a valid tenure ≤ 366 clears the 366 cap', () {
      final s = _gen(rs(100000), rs(100), tenure: maxInstallmentCount);
      expect(s, hasLength(maxInstallmentCount));
      expect(s.last.amount, rs(100000 - 100 * 365));
      expect(_sum(s), rs(100000));
    });

    test('throws on tenure 0, max + 1 and > 366', () {
      expect(() => _gen(rs(150000), rs(20000), tenure: 0), throwsArgumentError);
      expect(
        () => _gen(rs(150000), rs(20000), tenure: -1),
        throwsArgumentError,
      );
      expect(() => _gen(rs(150000), rs(20000), tenure: 9), throwsArgumentError);
      expect(
        () => _gen(rs(100000), rs(100), tenure: maxInstallmentCount + 1),
        throwsArgumentError,
      );
    });

    test('blank schedule over 366 rows still throws', () {
      expect(() => _gen(rs(100000), rs(100)), throwsArgumentError);
    });

    for (final (name, frequency, weekday, monthDay)
        in <(String, Frequency, int?, int?)>[
          ('daily', Frequency.daily, null, null),
          ('weekly', Frequency.weekly, 3, null),
          ('monthly', Frequency.monthly, null, 31),
        ]) {
      test('$name dates match the blank schedule for the same count', () {
        // ₹1,40,000 / ₹20,000 → 7 blank rows; tenure 7 on ₹1,50,000.
        final blank = _gen(
          rs(140000),
          rs(20000),
          frequency: frequency,
          weekday: weekday,
          monthDay: monthDay,
        );
        final fixed = _gen(
          rs(150000),
          rs(20000),
          tenure: 7,
          frequency: frequency,
          weekday: weekday,
          monthDay: monthDay,
        );
        expect(blank, hasLength(7));
        expect(_dates(fixed), _dates(blank));
      });
    }
  });

  group('validateContractTerms with a tenure', () {
    test('null and in-range tenures are valid', () {
      expect(_validate(rs(150000), rs(20000)), isEmpty);
      expect(_validate(rs(150000), rs(20000), tenure: 1), isEmpty);
      expect(_validate(rs(150000), rs(20000), tenure: 7), isEmpty);
      expect(_validate(rs(150000), rs(20000), tenure: 8), isEmpty);
    });

    test('tenure 0 and max + 1 are rejected', () {
      for (final t in <int>[0, 9]) {
        expect(_validate(rs(150000), rs(20000), tenure: t), <ValidationError>[
          const ValidationError(LedgerFields.installmentCount, _tenureMsg8),
        ]);
      }
    });

    test('tenure > 366 is rejected once, with the tenure message', () {
      final errors = _countErrors(
        _validate(rs(100000), rs(100), tenure: maxInstallmentCount + 1),
      );
      expect(errors, hasLength(1));
      expect(errors.single.message, startsWith('Choose 1 to 366 instalments.'));
    });

    test('a valid tenure ≤ 366 clears the "> 366 installments" error', () {
      expect(_countErrors(_validate(rs(100000), rs(100))), hasLength(1));
      expect(
        _validate(rs(100000), rs(100), tenure: maxInstallmentCount),
        isEmpty,
      );
    });

    test('tenure is not checked when the amounts are invalid', () {
      expect(
        _countErrors(_validate(Money.zero, rs(20000), tenure: 0)),
        isEmpty,
      );
      expect(
        _countErrors(_validate(rs(150000), Money.zero, tenure: 0)),
        isEmpty,
      );
    });
  });
}
