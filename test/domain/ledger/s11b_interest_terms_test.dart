import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/application/contract_draft.dart';

import 'interest_fixtures.dart';

void main() {
  group('SchedulePrefs.only', () {
    SchedulePrefs only(Frequency f) => SchedulePrefs.only(
      f,
      weekday: 3,
      monthDay: 9,
      monthDays: const <int>[1, 16],
      everyNWeeks: 2,
    );

    test('keeps only the anchors each frequency uses', () {
      expect(only(Frequency.daily), const SchedulePrefs());
      expect(only(Frequency.weekly), const SchedulePrefs(weekday: 3));
      expect(only(Frequency.monthly), const SchedulePrefs(monthDay: 9));
      expect(
        only(Frequency.semiMonthly),
        const SchedulePrefs(monthDays: <int>[1, 16]),
      );
      expect(
        only(Frequency.custom),
        const SchedulePrefs(weekday: 3, everyNWeeks: 2),
      );
    });
  });

  group('interest due dates', () {
    final c = interestLoan(); // Mondays from 7 Dec 2026

    test('first due, next due dates and membership', () {
      expect(interestFirstDue(c), day(2026, 12, 7));
      expect(
        interestFirstDue(c.copyWith(firstDueDate: day(2026, 12, 2))),
        day(2026, 12, 7),
      );
      expect(interestDueDatesAfter(c, day(2026, 12, 28)), <CivilDate>[
        day(2027, 1, 4),
        day(2027, 1, 11),
        day(2027, 1, 18),
      ]);
      expect(interestDueDatesAfter(c, day(2026, 11, 1), count: 1), <CivilDate>[
        day(2026, 12, 7),
      ]);
      expect(isInterestDueDate(c, day(2026, 12, 7)), isTrue);
      expect(isInterestDueDate(c, day(2027, 1, 4)), isTrue);
      expect(isInterestDueDate(c, day(2027, 1, 5)), isFalse);
      expect(isInterestDueDate(c, day(2026, 11, 30)), isFalse);
    });

    test('anchors default to the first due date', () {
      final p = interestSchedulePrefs(
        c.copyWith(preferredWeekday: null, preferredMonthDay: null),
      );
      expect(p.weekday, 1);
      expect(p.monthDay, 7);
    });

    test('semi-monthly and custom loans', () {
      final s = interestLoan(
        frequency: Frequency.semiMonthly,
        monthDays: const <int>[1, 16],
        weekday: null,
      );
      expect(interestDueDatesAfter(s, day(2026, 12, 28)), <CivilDate>[
        day(2027, 1, 1),
        day(2027, 1, 16),
        day(2027, 2, 1),
      ]);
      final k = interestLoan(frequency: Frequency.custom, everyNWeeks: 2);
      expect(interestDueDatesAfter(k, day(2026, 12, 8)), <CivilDate>[
        day(2026, 12, 21),
        day(2027, 1, 4),
        day(2027, 1, 18),
      ]);
      expect(isInterestDueDate(k, day(2026, 12, 14)), isFalse);
    });
  });

  group('validateInterestLoanTerms', () {
    List<String> fields({
      int sanctionedRs = 10000,
      UpfrontMode feeMode = UpfrontMode.flat,
      int feeInput = 0,
      int? rate = 200,
      RepaymentStyle style = RepaymentStyle.openEnded,
      Money? ppp,
      Frequency frequency = Frequency.weekly,
      int? weekday = 1,
      CivilDate? firstDue,
    }) => <String>[
      for (final e in validateInterestLoanTerms(
        sanctioned: r(sanctionedRs),
        feeMode: feeMode,
        feeInput: feeInput,
        interestRateBps: rate,
        repaymentStyle: style,
        principalPerPeriod: ppp,
        frequency: frequency,
        preferredWeekday: weekday,
        firstDueDate: firstDue ?? day(2026, 12, 7),
        disbursedOn: day(2026, 11, 30),
      ))
        e.field,
    ];

    test('valid terms', () {
      expect(fields(), isEmpty);
      expect(
        fields(style: RepaymentStyle.fixedPrincipal, ppp: r(1000)),
        isEmpty,
      );
      expect(fields(feeMode: UpfrontMode.percent, feeInput: 150), isEmpty);
    });

    test('each failure', () {
      expect(fields(sanctionedRs: 0), <String>[LedgerFields.sanctioned]);
      expect(fields(feeInput: -1), <String>[LedgerFields.upfrontInput]);
      expect(fields(feeInput: 1000000), <String>[LedgerFields.upfrontInput]);
      expect(fields(feeMode: UpfrontMode.percent, feeInput: 10001), <String>[
        LedgerFields.upfrontInput,
      ]);
      expect(fields(feeMode: UpfrontMode.percent, feeInput: -1), <String>[
        LedgerFields.upfrontInput,
      ]);
      expect(fields(feeMode: UpfrontMode.percent, feeInput: 10000), <String>[
        LedgerFields.upfrontInput,
      ]);
      expect(fields(rate: null), <String>[LedgerFields.interestRateBps]);
      expect(fields(rate: 5001), <String>[LedgerFields.interestRateBps]);
      // Rounds to ₹0 a period (open-ended only).
      expect(fields(sanctionedRs: 100, rate: 1), <String>[
        LedgerFields.interestRateBps,
      ]);
      expect(
        fields(
          sanctionedRs: 100,
          rate: 1,
          style: RepaymentStyle.fixedPrincipal,
          ppp: r(10),
        ),
        isEmpty,
      );
      expect(fields(style: RepaymentStyle.fixedPrincipal), <String>[
        LedgerFields.principalPerPeriod,
      ]);
      expect(fields(style: RepaymentStyle.fixedPrincipal, ppp: r(10)), <String>[
        LedgerFields.principalPerPeriod,
      ]);
      expect(
        fields(
          sanctionedRs: 0,
          style: RepaymentStyle.fixedPrincipal,
          ppp: r(1),
        ),
        <String>[LedgerFields.sanctioned],
      );
      expect(fields(weekday: null), <String>[LedgerFields.preferredWeekday]);
      expect(fields(firstDue: day(2026, 11, 29)), <String>[
        LedgerFields.firstDueDate,
      ]);
    });

    test('the period-count message', () {
      final e = validateInterestLoanTerms(
        sanctioned: r(10000),
        feeMode: UpfrontMode.flat,
        feeInput: 0,
        interestRateBps: 200,
        repaymentStyle: RepaymentStyle.fixedPrincipal,
        principalPerPeriod: r(10),
        frequency: Frequency.daily,
        firstDueDate: day(2026, 12, 7),
        disbursedOn: day(2026, 11, 30),
      );
      expect(
        e.single.message,
        'This makes 1000 periods; the maximum is 366. Increase the principal '
        'per period.',
      );
    });
  });

  test('interestLoanFigures: open-ended has no part and 0 periods', () {
    final f = interestLoanFigures(
      sanctioned: r(10000),
      feeMode: UpfrontMode.flat,
      feeInput: 20000,
      interestRateBps: 200,
      repaymentStyle: RepaymentStyle.openEnded,
      principalPerPeriod: r(1000), // ignored
    );
    expect(f.fee, r(200));
    expect(f.netDisbursed, r(9800));
    expect(f.firstDue, r(200));
    expect(f.periodCount, 0);
  });

  test(
    'interestLoanFigures: fixed style (part below / capped at principal)',
    () {
      InterestLoanFigures f(int pppRs) => interestLoanFigures(
        sanctioned: r(10000),
        feeMode: UpfrontMode.percent,
        feeInput: 150,
        interestRateBps: 200,
        repaymentStyle: RepaymentStyle.fixedPrincipal,
        principalPerPeriod: r(pppRs),
      );
      expect(f(3000).firstDue, r(3200));
      expect(f(3000).periodCount, 4);
      expect(f(3000).fee, r(150));
      expect(f(20000).firstDue, r(10200));
      expect(f(20000).periodCount, 1);
    },
  );

  group('activity meta', () {
    const actor = ActivityActor(
      uid: 'u',
      name: 'Ravi',
      role: Role.owner,
      deviceId: 'dev',
    );
    final now = DateTime.utc(2026, 12, 28, 6);

    test('paymentRecorded / waiverRecorded carry the split when given', () {
      final c = interestLoan();
      final p = itx('p4', 500, day(2026, 12, 28));
      final split = InterestSplit(interest: r(392), principal: r(108));
      final pay = ActivityBuilder.paymentRecorded(
        id: 'a1',
        contract: c,
        payment: p,
        closes: false,
        actor: actor,
        now: now,
        split: split,
      );
      expect(pay.meta, <String, dynamic>{
        'txId': 'p4',
        'paidOn': '2026-12-28',
        'interestPaise': 39200,
        'principalPaise': 10800,
      });
      final waiver = ActivityBuilder.waiverRecorded(
        id: 'a2',
        contract: c,
        waiver: r(192),
        cash: r(10000),
        reason: 'Hardship',
        actor: actor,
        now: now,
        split: InterestSplit(interest: Money.zero, principal: r(192)),
      );
      expect(waiver.meta, <String, dynamic>{
        'cashPaise': 1000000,
        'closesLoan': true,
        'interestPaise': 0,
        'principalPaise': 19200,
      });
      // Without a split the upfront shape is unchanged.
      expect(
        ActivityBuilder.paymentRecorded(
          id: 'a3',
          contract: c,
          payment: p,
          closes: false,
          actor: actor,
          now: now,
        ).meta,
        <String, dynamic>{'txId': 'p4', 'paidOn': '2026-12-28'},
      );
    });

    test('loanCreated of an interest loan names kind, rate and style', () {
      final e = ActivityBuilder.loanCreated(
        id: 'a',
        contract: interestLoan(
          style: RepaymentStyle.fixedPrincipal,
          principalPerPeriodRs: 1000,
        ),
        actor: actor,
        now: now,
      );
      expect(e.meta!['kind'], 'interest');
      expect(e.meta!['style'], 'fixedPrincipal');
      expect(e.meta!['rateBps'], 200);
    });

    test('interestLoanMeta: interest loans only', () {
      expect(interestLoanMeta(interestLoan()), <String, dynamic>{
        'kind': 'interest',
        'rateBps': 200,
        'style': 'openEnded',
      });
      expect(
        interestLoanMeta(interestLoan().copyWith(kind: ContractKind.upfront)),
        isEmpty,
      );
    });

    test('InterestSplit: deferred only when paid', () {
      expect(
        InterestSplit(interest: r(196), principal: r(4)).meta,
        <String, dynamic>{'interestPaise': 19600, 'principalPaise': 400},
      );
      expect(
        InterestSplit(
          interest: Money.zero,
          principal: r(9800),
          deferred: r(196),
        ).meta,
        <String, dynamic>{
          'interestPaise': 0,
          'principalPaise': 980000,
          'deferredPaise': 19600,
        },
      );
    });
  });

  test('rowSettlements is empty for an interest loan', () {
    final p = projectAny(
      contract: interestLoan(),
      installments: const <Installment>[],
      transactions: referencePayments(),
      today: day(2026, 12, 28),
    );
    expect(rowSettlements(p, referencePayments()), isEmpty);
  });

  test(
    'defaultFirstDue: custom starts on the next weekday, not N weeks on',
    () {
      // Wed 9 Dec 2026 → Mon 14 Dec (every 2 weeks on Monday).
      expect(
        defaultFirstDue(
          day(2026, 12, 9),
          Frequency.custom,
          weekday: 1,
          everyNWeeks: 2,
        ),
        day(2026, 12, 14),
      );
      // On a Monday the first due is the next Monday.
      expect(
        defaultFirstDue(
          day(2026, 12, 14),
          Frequency.custom,
          weekday: 1,
          everyNWeeks: 2,
        ),
        day(2026, 12, 21),
      );
      expect(
        defaultFirstDue(
          day(2026, 12, 9),
          Frequency.semiMonthly,
          monthDays: const <int>[1, 16],
        ),
        day(2026, 12, 16),
      );
    },
  );
}
