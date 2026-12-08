import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/application/interest_loan_draft.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/collection_day_picker.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/loan_terms_controller.dart';

Money r(int rupees) => Money.fromRupees(rupees);

void main() {
  // Mon 30 Nov 2026; first due Mon 7 Dec (the Section 1 reference loan).
  const today = CivilDate(2026, 11, 30);

  InterestLoanDraft draft({
    RepaymentStyle style = RepaymentStyle.openEnded,
    Money? ppp,
    int? rate = 200,
    Money? sanctioned,
  }) => InterestLoanDraft(
    sanctioned: sanctioned ?? r(10000),
    interestRateBps: rate,
    repaymentStyle: style,
    principalPerPeriod: ppp,
    frequency: Frequency.weekly,
    weekday: 1,
    firstDueDate: const CivilDate(2026, 12, 7),
    disbursedOn: today,
  );

  test('open-ended: 200 / 200 / 200, no period count', () {
    final d = draft();
    expect(d.isValid, isTrue);
    expect(d.interestPerPeriod, r(200));
    final rows = d.preview();
    expect(rows.map((InterestPreviewRow x) => x.interest), <Money>[
      r(200),
      r(200),
      r(200),
    ]);
    expect(rows.map((InterestPreviewRow x) => x.principal), <Money>[
      Money.zero,
      Money.zero,
      Money.zero,
    ]);
    expect(rows.map((InterestPreviewRow x) => x.dueDate), <CivilDate>[
      const CivilDate(2026, 12, 7),
      const CivilDate(2026, 12, 14),
      const CivilDate(2026, 12, 21),
    ]);
    expect(d.periodCount, isNull);
    expect(d.lastDue, isNull);
  });

  test('fixed ₹1,000: 200+1000, 180+1000, 160+1000; 10 periods to 8 Feb', () {
    final d = draft(style: RepaymentStyle.fixedPrincipal, ppp: r(1000));
    final rows = d.preview();
    expect(rows.map((InterestPreviewRow x) => x.total), <Money>[
      r(1200),
      r(1180),
      r(1160),
    ]);
    expect(d.periodCount, 10);
    expect(d.lastDue, const CivilDate(2027, 2, 8)); // Stitch 11a
  });

  test('fixed: the last period clears the remainder', () {
    final d = draft(style: RepaymentStyle.fixedPrincipal, ppp: r(4000));
    final rows = d.preview(count: 5);
    expect(rows, hasLength(3));
    expect(rows.last.principal, r(2000));
    expect(rows.last.interest, r(40));
  });

  test('invalid terms: no preview, field errors', () {
    final d = draft(rate: null, sanctioned: Money.zero);
    expect(d.preview(), isEmpty);
    expect(d.interestPerPeriod, isNull);
    expect(d.errorFor('interestRateBps'), isNotNull);
    expect(d.errorFor('sanctioned'), isNotNull);
    expect(d.errorFor('everyNWeeks'), isNull);
  });

  test('frequencyCadence and ordinalDay', () {
    expect(frequencyCadence(Frequency.daily), 'every day');
    expect(frequencyCadence(Frequency.monthly), 'every month');
    expect(frequencyCadence(Frequency.custom, everyNWeeks: 1), 'every week');
    expect(frequencyCadence(Frequency.custom, everyNWeeks: 3), 'every 3 weeks');
    expect(
      <String>[
        for (final d in <int>[1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 31])
          ordinalDay(d),
      ],
      <String>[
        '1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '22nd',
        '23rd', '31st', //
      ],
    );
  });

  test('LoanTermsController: semi-monthly pair stays ascending, N clamps, '
      'prefill for rollover', () {
    final t = LoanTermsController(frequency: Frequency.semiMonthly);
    addTearDown(t.dispose);
    expect(t.monthDays, <int>[1, 16]);
    t.monthDayPairChanged(0, 20);
    expect(t.monthDays, <int>[16, 20]);
    expect(t.draft(today).monthDays, <int>[16, 20]);
    t
      ..frequencyChanged(Frequency.custom)
      ..everyNWeeksChanged(12);
    expect(t.everyNWeeks, 8);

    final prefilled = LoanTermsController(
      frequency: Frequency.custom,
      weekday: 1,
      monthDays: <int>[5, 20],
      everyNWeeks: 3,
    );
    addTearDown(prefilled.dispose);
    final d = prefilled.draft(today);
    expect(d.everyNWeeks, 3);
    expect(d.anchors.monthDays, isNull); // only the custom anchors count
    expect(prefilled.monthDays, <int>[5, 20]);

    final interest = prefilled
      ..sanctionedChanged(r(10000))
      ..rateChanged('2.5');
    expect(interest.interestDraft(today).interestRateBps, 250);
    expect(interest.interestDraft(today).everyNWeeks, 3);
  });
}
