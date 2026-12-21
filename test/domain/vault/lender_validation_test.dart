import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/lender_interest.dart';
import 'package:nordic_ledger/domain/ledger/lender_validation.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'vault_fixtures.dart';

CivilDate _d(int y, int m, int d) => CivilDate(y, m, d);

Money _rs(int r) => Money.fromRupees(r);

VaultLender _lender({
  LenderInterestType type = LenderInterestType.monthlyOnOutstanding,
  int dueDay = 1,
  List<LenderRate>? rates,
  Money openingPrincipal = Money.zero,
}) => VaultLender(
  id: 'l1',
  name: 'Ramesh Capital',
  nameLower: 'ramesh capital',
  interestType: type,
  dueDay: dueDay,
  rates:
      rates ??
      const <LenderRate>[LenderRate(from: CivilDate(2026, 4, 1), rateBps: 150)],
  openingPrincipal: openingPrincipal,
  activityId: 'a',
  recordedBy: 'u',
  recordedByName: 'Ravi',
  clientRecordedAt: vt0,
  deviceId: 'd',
);

List<String> _fields(List<dynamic> errors) => <String>[
  for (final e in errors) e.field as String,
];

void main() {
  group('parseLenderRateBps', () {
    test('two decimals at most', () {
      expect(parseLenderRateBps('1.5'), 150);
      expect(parseLenderRateBps(' 1.50 '), 150);
      expect(parseLenderRateBps('2'), 200);
      expect(parseLenderRateBps('1.25'), 125);
      expect(parseLenderRateBps('0.01'), 1);
      expect(parseLenderRateBps('1.'), 100);
      expect(parseLenderRateBps('1.255'), isNull);
      expect(parseLenderRateBps(''), isNull);
      expect(parseLenderRateBps('abc'), isNull);
    });
  });

  group('lenderNextPeriodStart', () {
    test('this month when the due day is still ahead', () {
      expect(lenderNextPeriodStart(20, _d(2026, 12, 17)), _d(2026, 12, 20));
    });
    test('next month on and after the due day', () {
      expect(lenderNextPeriodStart(17, _d(2026, 12, 17)), _d(2027, 1, 17));
      expect(lenderNextPeriodStart(1, _d(2026, 12, 17)), _d(2027, 1, 1));
    });
    test('clamped to short months (31st → 28 Feb, then 31 Mar)', () {
      expect(lenderNextPeriodStart(31, _d(2027, 2, 10)), _d(2027, 2, 28));
      expect(lenderNextPeriodStart(31, _d(2027, 2, 28)), _d(2027, 3, 31));
    });
  });

  group('validateNewLender', () {
    List<String> run({
      String name = 'Ramesh',
      String? phone,
      int? rate = 150,
      LenderInterestType type = LenderInterestType.monthlyOnOutstanding,
      int? dueDay = 1,
      Money opening = Money.zero,
      Money original = Money.zero,
    }) => _fields(
      validateNewLender(
        name: name,
        phoneE164: phone,
        rateBps: rate,
        interestType: type,
        dueDay: dueDay,
        openingPrincipal: opening,
        openingOriginal: original,
      ),
    );

    test('valid', () {
      expect(run(), isEmpty);
      expect(run(phone: '+919845012890'), isEmpty);
      expect(run(rate: 1000, dueDay: 31), isEmpty);
    });
    test('name required and ≤ 60', () {
      expect(run(name: '  '), <String>[LenderFields.name]);
      expect(run(name: 'x' * 61), <String>[LenderFields.name]);
      expect(run(name: 'x' * 60), isEmpty);
    });
    test('phone must be +91 E.164', () {
      expect(run(phone: '12345'), <String>[LenderFields.phone]);
      expect(run(phone: '+915845012890'), <String>[LenderFields.phone]);
    });
    test('rate > 0 and ≤ 10%, parsed', () {
      expect(run(rate: null), <String>[LenderFields.rate]);
      expect(run(rate: 0), <String>[LenderFields.rate]);
      expect(run(rate: 1001), <String>[LenderFields.rate]);
    });
    test('due day 1–31', () {
      expect(run(dueDay: null), <String>[LenderFields.dueDay]);
      expect(run(dueDay: 0), <String>[LenderFields.dueDay]);
      expect(run(dueDay: 32), <String>[LenderFields.dueDay]);
    });
    test('opening principal ≥ ₹0', () {
      expect(run(opening: const Money(-1)), <String>[
        LenderFields.openingPrincipal,
      ]);
    });
    test('flat: the original is at least the opening principal', () {
      const flat = LenderInterestType.flatOnOriginal;
      final e = validateNewLender(
        name: 'K',
        phoneE164: null,
        rateBps: 200,
        interestType: flat,
        dueDay: 10,
        openingPrincipal: _rs(300000),
        openingOriginal: _rs(200000),
      );
      expect(_fields(e), <String>[LenderFields.openingOriginal]);
      expect(e.single.message, contains('₹3,00,000'));
      expect(
        run(type: flat, opening: _rs(300000), original: _rs(500000)),
        isEmpty,
      );
      expect(run(type: flat), isEmpty, reason: 'no opening: no original');
      // Monthly lenders ignore the original.
      expect(run(opening: _rs(300000)), isEmpty);
    });
    test('flat: an original with no opening principal is refused', () {
      const flat = LenderInterestType.flatOnOriginal;
      final e = validateNewLender(
        name: 'K',
        phoneE164: null,
        rateBps: 200,
        interestType: flat,
        dueDay: 10,
        openingPrincipal: Money.zero,
        openingOriginal: _rs(500000),
      );
      expect(_fields(e), <String>[LenderFields.openingOriginal]);
      expect(
        e.single.message,
        'Enter the principal still outstanding first, or leave the original '
        'amount empty.',
      );
      // Monthly lenders ignore the original.
      expect(run(original: _rs(500000)), isEmpty);
    });
  });

  group('validateLenderEdit', () {
    final today = _d(2026, 12, 17);
    List<dynamic> run(VaultLender before, {int? rate = 150, String? phone}) =>
        validateLenderEdit(
          before: before,
          name: 'Ramesh',
          phoneE164: phone,
          rateBps: rate,
          today: today,
        );

    test('unchanged rate and a new rate are fine', () {
      expect(run(_lender()), isEmpty);
      expect(run(_lender(), rate: 200), isEmpty);
    });
    test('name, phone and rate format errors', () {
      expect(
        _fields(
          validateLenderEdit(
            before: _lender(),
            name: '',
            phoneE164: 'bad',
            rateBps: null,
            today: today,
          ),
        ),
        <String>[LenderFields.name, LenderFields.phone, LenderFields.rate],
      );
    });
    test('a step already saved from the next period start is refused', () {
      final l = _lender(
        rates: const <LenderRate>[
          LenderRate(from: CivilDate(2026, 4, 1), rateBps: 150),
          LenderRate(from: CivilDate(2027, 1, 1), rateBps: 200),
        ],
      );
      final e = run(l, rate: 250);
      expect(_fields(e), <String>[LenderFields.rate]);
      expect(e.single.message, contains('1 Jan 2027'));
      expect(run(l, rate: 200), isEmpty, reason: 'unchanged');
    });
    test('at most 60 steps', () {
      final l = _lender(
        rates: <LenderRate>[
          for (var i = 0; i < 60; i++)
            LenderRate(from: _d(2021, 1, 1).addDays(i), rateBps: 100 + i),
        ],
      );
      expect(_fields(run(l, rate: 300)), <String>[LenderFields.rate]);
    });
    test('an empty schedule (never valid in storage) adds no rate error', () {
      expect(run(_lender(rates: const <LenderRate>[]), rate: 300), isEmpty);
    });
  });

  group('lenderRateOn / lenderScheduledRate', () {
    final l = _lender(
      rates: const <LenderRate>[
        LenderRate(from: CivilDate(2026, 6, 1), rateBps: 150),
        LenderRate(from: CivilDate(2027, 1, 1), rateBps: 200),
      ],
    );
    test('the last step on or before the date, else the first', () {
      expect(lenderRateOn(l, _d(2026, 4, 1))!.rateBps, 150);
      expect(lenderRateOn(l, _d(2026, 12, 31))!.rateBps, 150);
      expect(lenderRateOn(l, _d(2027, 1, 1))!.rateBps, 200);
      expect(
        lenderRateOn(_lender(rates: const <LenderRate>[]), _d(2027, 1, 1)),
        isNull,
      );
    });
    test('a later step is scheduled', () {
      expect(lenderScheduledRate(l, _d(2026, 12, 17))!.rateBps, 200);
      expect(lenderScheduledRate(l, _d(2027, 1, 1)), isNull);
      expect(lenderScheduledRate(_lender(), _d(2026, 12, 17)), isNull);
    });
  });

  group('LenderState.periodRows (payments oldest period first)', () {
    // D-3: ₹10,00,000 at 1.5% from 1 Apr, due day 1: ₹15,000 a month.
    final lender = _lender();
    VaultEntry received() => entry(
      VaultEntryType.lenderReceived,
      _rs(1000000),
      _d(2026, 4, 1),
      id: 'r',
      lenderId: 'l1',
    );
    VaultEntry paid(int rupees, CivilDate on, String id) => entry(
      VaultEntryType.lenderInterestPaid,
      Money.fromRupees(rupees),
      on,
      id: id,
      lenderId: 'l1',
    );
    LenderState replay(List<VaultEntry> e, CivilDate asOf) =>
        replayLender(lender, e, asOf: asOf, startOn: _d(2026, 4, 1));

    test('paid, part paid, due and accruing', () {
      final s = replay(<VaultEntry>[
        received(),
        paid(15000, _d(2026, 5, 2), 'p1'),
        paid(5000, _d(2026, 6, 2), 'p2'),
      ], _d(2026, 7, 10));
      final rows = s.periodRows;
      expect(rows.map((LenderPeriodRow r) => r.status), <LenderPeriodStatus>[
        LenderPeriodStatus.paid,
        LenderPeriodStatus.partPaid,
        LenderPeriodStatus.due,
        LenderPeriodStatus.accruing,
      ]);
      expect(rows[1].paid, _rs(5000));
      expect(rows[1].unpaid, _rs(10000));
      expect(rows[2].paid, Money.zero);
      expect(s.oldestUnpaidDueOn, _d(2026, 6, 1));
    });

    test('an advance is applied to the current period', () {
      final s = replay(<VaultEntry>[
        received(),
        paid(20000, _d(2026, 4, 20), 'p1'),
      ], _d(2026, 5, 10));
      final rows = s.periodRows;
      expect(rows.first.status, LenderPeriodStatus.paid);
      expect(rows.last.status, LenderPeriodStatus.accruing);
      expect(rows.last.paid, _rs(5000));
      expect(s.oldestUnpaidDueOn, isNull);
      expect(s.paidInAdvance, _rs(5000));
    });

    test('only today’s interest unpaid: the oldest unpaid due is today', () {
      final s = replay(<VaultEntry>[received()], _d(2026, 5, 1));
      expect(s.oldestUnpaidDueOn, _d(2026, 5, 1));
    });
  });
}
