import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/lender_interest.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../ledger/ledger_fixtures.dart';
import 'vault_fixtures.dart';

const String _id = 'lender-1';

CivilDate _d(int y, int m, int d) => CivilDate(y, m, d);

final CivilDate _start = _d(2026, 4, 1);

VaultLender _lender({
  LenderInterestType type = LenderInterestType.monthlyOnOutstanding,
  int dueDay = 1,
  List<LenderRate>? rates,
  int rateBps = 150,
  Money openingPrincipal = Money.zero,
  Money openingOriginal = Money.zero,
  String id = _id,
}) => VaultLender(
  id: id,
  name: 'Ramesh Capital',
  nameLower: 'ramesh capital',
  interestType: type,
  dueDay: dueDay,
  rates: rates ?? <LenderRate>[LenderRate(from: _start, rateBps: rateBps)],
  openingPrincipal: openingPrincipal,
  openingOriginal: openingOriginal,
  activityId: 'act-lender',
  recordedBy: 'uid-owner',
  recordedByName: 'Kani',
  clientRecordedAt: vt0,
  deviceId: 'dev',
);

VaultEntry _received(Money amount, CivilDate on, {String? id, String? lid}) =>
    entry(
      VaultEntryType.lenderReceived,
      amount,
      on,
      id: id,
      accountId: hdfc,
      lenderId: lid ?? _id,
    );

VaultEntry _repaid(Money amount, CivilDate on, {String? id}) => entry(
  VaultEntryType.lenderPrincipalRepaid,
  amount,
  on,
  id: id,
  accountId: hdfc,
  lenderId: _id,
);

VaultEntry _interest(Money amount, CivilDate on) => entry(
  VaultEntryType.lenderInterestPaid,
  amount,
  on,
  accountId: hdfc,
  lenderId: _id,
);

LenderState _replay(
  VaultLender lender,
  List<VaultEntry> entries,
  CivilDate asOf, {
  CivilDate? startOn,
}) => replayLender(lender, entries, asOf: asOf, startOn: startOn ?? _start);

Money? _accruedDueOn(LenderState s, CivilDate dueOn) {
  for (final p in s.periods) {
    if (p.dueOn == dueOn) return p.accrued;
  }
  return null;
}

void main() {
  group('D-3 monthly on outstanding', () {
    final lender = _lender();
    final entries = <VaultEntry>[
      _received(rs(1000000), _d(2026, 4, 1)),
      _repaid(rs(400000), _d(2026, 6, 16)),
    ];

    test('D-3: ₹15,000 due 1 May, ₹12,000 due 1 Jul, then ₹9,000', () {
      final s = _replay(lender, entries, _d(2026, 9, 1));
      expect(_accruedDueOn(s, _d(2026, 5, 1)), rs(15000));
      expect(_accruedDueOn(s, _d(2026, 6, 1)), rs(15000));
      expect(_accruedDueOn(s, _d(2026, 7, 1)), rs(12000));
      expect(_accruedDueOn(s, _d(2026, 8, 1)), rs(9000));
      expect(_accruedDueOn(s, _d(2026, 9, 1)), rs(9000));
      expect(s.outstandingPrincipal, rs(600000));
      expect(s.accruedDue, rs(60000));
      expect(s.interestDue, rs(60000));
      expect(s.paidInAdvance, Money.zero);
      expect(s.nextDue!.dueOn, _d(2026, 10, 1));
      expect(s.nextDue!.accrued, rs(9000));
      expect(s.nextDue!.payable, rs(69000));
      expect(s.totalReceived, rs(1000000));
      expect(s.totalPrincipalRepaid, rs(400000));
    });

    test('the June period is 30 days, 15 at ₹10L and 15 at ₹6L', () {
      final s = _replay(lender, entries, _d(2026, 7, 1));
      final june = s.periods.firstWhere((p) => p.dueOn == _d(2026, 7, 1));
      expect(june.from, _d(2026, 6, 1));
      expect(june.to, _d(2026, 6, 30));
      expect(june.days, 30);
      expect(june.rateBps, 150);
      expect(june.toString(), contains('2026-06-01..2026-06-30'));
    });

    test('a due date equal to asOf is due; nextDue is the one after', () {
      final s = _replay(lender, entries, _d(2026, 5, 1));
      expect(s.accruedDue, rs(15000));
      expect(s.nextDue!.dueOn, _d(2026, 6, 1));
      final before = _replay(lender, entries, _d(2026, 4, 30));
      expect(before.accruedDue, Money.zero);
      expect(before.nextDue!.dueOn, _d(2026, 5, 1));
      expect(before.nextDue!.accrued, rs(15000));
    });

    test('maxRepayable guards the date and every later day', () {
      final s = _replay(lender, entries, _d(2026, 9, 1));
      expect(s.maxRepayable(_d(2026, 3, 31)), Money.zero);
      expect(s.maxRepayable(_d(2026, 6, 10)), rs(600000));
      expect(s.maxRepayable(_d(2026, 6, 16)), rs(600000));
      expect(s.maxRepayable(_d(2026, 9, 1)), rs(600000));
    });
  });

  group('D-4 flat on original', () {
    final lender = _lender(
      type: LenderInterestType.flatOnOriginal,
      dueDay: 10,
      rateBps: 200,
    );
    final entries = <VaultEntry>[
      _received(rs(500000), _d(2026, 4, 10)),
      _repaid(rs(200000), _d(2026, 7, 10)),
      _received(rs(100000), _d(2026, 8, 10)),
    ];

    test('D-4: ₹10,000 every 10th, still ₹10,000 after a repayment, '
        '₹12,000 once ₹1L more is received', () {
      final s = _replay(lender, entries, _d(2026, 9, 10));
      expect(_accruedDueOn(s, _d(2026, 5, 10)), rs(10000));
      expect(_accruedDueOn(s, _d(2026, 6, 10)), rs(10000));
      expect(_accruedDueOn(s, _d(2026, 7, 10)), rs(10000));
      expect(_accruedDueOn(s, _d(2026, 8, 10)), rs(10000));
      expect(_accruedDueOn(s, _d(2026, 9, 10)), rs(12000));
      expect(s.originalAmount, rs(600000));
      expect(s.outstandingPrincipal, rs(400000));
      expect(s.nextDue!.accrued, rs(12000));
    });

    test('D-4: once the principal is fully repaid, no further interest', () {
      final all = <VaultEntry>[
        ...entries,
        _repaid(rs(400000), _d(2026, 9, 25)),
      ];
      final s = _replay(lender, all, _d(2027, 1, 15));
      // 10–24 Sep: 15 of 30 days on ₹6L at 2%.
      expect(_accruedDueOn(s, _d(2026, 10, 10)), rs(6000));
      expect(s.periods.last.dueOn, _d(2026, 10, 10));
      expect(s.outstandingPrincipal, Money.zero);
      expect(s.nextDue, isNull);
      expect(s.maxRepayable(_d(2027, 1, 15)), Money.zero);
    });
  });

  group('calendar', () {
    test('31st of the month clamps to the month length', () {
      final lender = _lender(dueDay: 31, rateBps: 100);
      final s = _replay(lender, <VaultEntry>[
        _received(rs(100000), _d(2027, 1, 31)),
      ], _d(2027, 4, 30));
      expect(s.periods.map((p) => p.dueOn).toList(), <CivilDate>[
        _d(2027, 2, 28),
        _d(2027, 3, 31),
        _d(2027, 4, 30),
        _d(2027, 5, 31),
      ]);
      for (final p in s.periods) {
        expect(p.accrued, rs(1000));
      }
      expect(s.accruedDue, rs(3000));
    });

    test('a mid-period receipt on a 31st lender starts in the period '
        'before', () {
      final lender = _lender(dueDay: 31, rateBps: 100);
      final s = _replay(lender, <VaultEntry>[
        _received(rs(100000), _d(2027, 2, 15)),
      ], _d(2027, 2, 28));
      final first = s.periods.first;
      expect(first.from, _d(2027, 1, 31));
      expect(first.dueOn, _d(2027, 2, 28));
      // 15–27 Feb = 13 of 28 days: 1e7 × 13 × 100 / 280000 = 46428.57.
      expect(first.accrued, const Money(46429));
    });

    test('post-run F-2: accruesFrom is the first day money is owed', () {
      final lender = _lender(dueDay: 31, rateBps: 100);
      final s = _replay(lender, <VaultEntry>[
        _received(rs(100000), _d(2027, 2, 15)),
      ], _d(2027, 3, 31));
      // The mid-period receipt: the period shows 15 Feb, not 31 Jan.
      expect(s.periods.first.from, _d(2027, 1, 31));
      expect(s.periods.first.accruesFrom, _d(2027, 2, 15));
      // A whole period owed starts on its from date.
      expect(s.periods[1].accruesFrom, s.periods[1].from);
    });

    test('post-run F-2: an opening owed starts at the Vault start', () {
      // 21st lender, ₹20,000 owed at a 1 Nov start (the emulator case).
      final lender = _lender(
        dueDay: 21,
        rateBps: 200,
        openingPrincipal: rs(20000),
        rates: <LenderRate>[LenderRate(from: _d(2026, 11, 1), rateBps: 200)],
      );
      final s = _replay(
        lender,
        const <VaultEntry>[],
        _d(2026, 12, 21),
        startOn: _d(2026, 11, 1),
      );
      final first = s.periods.first;
      expect(first.from, _d(2026, 10, 21));
      expect(first.accruesFrom, _d(2026, 11, 1));
      // 20 of 31 days at ₹400: ₹258.06, as on the device.
      expect(first.accrued, const Money(25806));
    });

    test('leap year: February 2028 has 29 days', () {
      final lender = _lender(rateBps: 150);
      final s = _replay(lender, <VaultEntry>[
        _received(rs(100000), _d(2028, 2, 15)),
      ], _d(2028, 3, 1));
      final feb = s.periods.first;
      expect(feb.days, 29);
      // 15 of 29 days: 1.5e8 × 150 / 290000 = 77586.2.
      expect(feb.accrued, const Money(77586));

      final s31 = _replay(_lender(dueDay: 31), <VaultEntry>[
        _received(rs(100000), _d(2028, 1, 31)),
      ], _d(2028, 3, 1));
      expect(s31.periods[0].dueOn, _d(2028, 2, 29));
      expect(s31.periods[0].days, 29);
      expect(s31.periods[1].dueOn, _d(2028, 3, 31));
      expect(s31.periods[1].days, 31);
    });

    test('rounds half-up once per period', () {
      final lender = _lender(rateBps: 100);
      // ₹15 for 1 of 30 days at 1%: 1500 × 100 / 300000 = 0.5 → 1 paisa.
      final half = _replay(lender, <VaultEntry>[
        _received(const Money(1500), _d(2026, 6, 30)),
      ], _d(2026, 6, 30));
      expect(half.nextDue!.accrued, const Money(1));
      final below = _replay(lender, <VaultEntry>[
        _received(const Money(1499), _d(2026, 6, 30)),
      ], _d(2026, 6, 30));
      expect(below.nextDue!.accrued, Money.zero);
      // The period is still listed: principal was at work.
      expect(below.periods, hasLength(1));
    });

    test('monthly full repayment stops accrual', () {
      final s = _replay(_lender(), <VaultEntry>[
        _received(rs(600000), _d(2026, 4, 1)),
        _repaid(rs(600000), _d(2026, 8, 16)),
      ], _d(2026, 12, 1));
      // 1–15 Aug: 6e7 × 15 × 150 / (10000 × 31) = 435483.87.
      expect(_accruedDueOn(s, _d(2026, 9, 1)), const Money(435484));
      expect(s.periods.last.dueOn, _d(2026, 9, 1));
      expect(s.nextDue, isNull);
      expect(s.outstandingPrincipal, Money.zero);
    });
  });

  group('rate schedule', () {
    test('a rate change applies from the next period', () {
      final lender = _lender(
        rates: <LenderRate>[
          LenderRate(from: _start, rateBps: 150),
          LenderRate(from: _d(2026, 5, 15), rateBps: 200),
        ],
      );
      final s = _replay(lender, <VaultEntry>[
        _received(rs(1000000), _d(2026, 4, 1)),
      ], _d(2026, 7, 1));
      expect(_accruedDueOn(s, _d(2026, 6, 1)), rs(15000));
      expect(_accruedDueOn(s, _d(2026, 7, 1)), rs(20000));
    });

    test('a first rate dated inside the first period still applies', () {
      final lender = _lender(
        rates: <LenderRate>[LenderRate(from: _d(2026, 4, 16), rateBps: 150)],
      );
      final s = _replay(lender, <VaultEntry>[
        _received(rs(1000000), _d(2026, 4, 16)),
      ], _d(2026, 5, 1));
      // 16–30 Apr = 15 of 30 days.
      expect(_accruedDueOn(s, _d(2026, 5, 1)), rs(7500));
    });

    test('an empty schedule accrues nothing', () {
      final s = _replay(_lender(rates: const <LenderRate>[]), <VaultEntry>[
        _received(rs(1000000), _d(2026, 4, 1)),
      ], _d(2026, 5, 1));
      expect(s.periods.first.rateBps, 0);
      expect(s.accruedDue, Money.zero);
    });
  });

  group('opening principal', () {
    test('monthly: accrues from the Vault start', () {
      final s = _replay(
        _lender(openingPrincipal: rs(1000000)),
        const <VaultEntry>[],
        _d(2026, 5, 1),
      );
      expect(s.accruedDue, rs(15000));
      expect(s.outstandingPrincipal, rs(1000000));
      expect(s.totalReceived, Money.zero);
    });

    test('flat: on the opening original', () {
      final s = _replay(
        _lender(
          type: LenderInterestType.flatOnOriginal,
          rateBps: 200,
          openingPrincipal: rs(300000),
          openingOriginal: rs(500000),
        ),
        const <VaultEntry>[],
        _d(2026, 5, 1),
      );
      expect(s.accruedDue, rs(10000));
      expect(s.originalAmount, rs(500000));
    });

    test('flat: an original below the opening principal is raised to it', () {
      final s = _replay(
        _lender(
          type: LenderInterestType.flatOnOriginal,
          rateBps: 200,
          openingPrincipal: rs(300000),
        ),
        const <VaultEntry>[],
        _d(2026, 5, 1),
      );
      expect(s.accruedDue, rs(6000));
    });

    // Owner decision 2026-12-19: the flat base restarts once nothing is
    // owed, so an opening original with no opening principal is ignored.
    test('flat: an opening original with no opening principal is ignored', () {
      final s = _replay(
        _lender(
          type: LenderInterestType.flatOnOriginal,
          dueDay: 10,
          rateBps: 200,
          openingOriginal: rs(500000),
        ),
        <VaultEntry>[_received(rs(100000), _d(2026, 5, 10))],
        _d(2026, 6, 10),
      );
      expect(s.periods.first.from, _d(2026, 5, 10));
      expect(s.accruedDue, rs(2000));
      expect(s.originalAmount, rs(100000));
    });

    test('flat: re-borrowing after full repayment restarts the base', () {
      final s = _replay(
        _lender(
          type: LenderInterestType.flatOnOriginal,
          dueDay: 10,
          rateBps: 200,
        ),
        <VaultEntry>[
          _received(rs(500000), _d(2026, 4, 10)),
          _repaid(rs(500000), _d(2026, 7, 10)),
          _received(rs(100000), _d(2026, 9, 10)),
        ],
        _d(2026, 10, 10),
      );
      expect(_accruedDueOn(s, _d(2026, 7, 10)), rs(10000));
      expect(_accruedDueOn(s, _d(2026, 10, 10)), rs(2000));
      expect(s.originalAmount, rs(100000));
    });

    test('flat: full repayment and new money on the same day', () {
      final s = _replay(
        _lender(
          type: LenderInterestType.flatOnOriginal,
          dueDay: 10,
          rateBps: 200,
        ),
        <VaultEntry>[
          _received(rs(500000), _d(2026, 4, 10)),
          _repaid(rs(500000), _d(2026, 6, 10)),
          _received(rs(100000), _d(2026, 6, 10)),
        ],
        _d(2026, 7, 10),
      );
      expect(_accruedDueOn(s, _d(2026, 7, 10)), rs(2000));
    });

    test('flat: a partial repayment keeps the base', () {
      final s = _replay(
        _lender(
          type: LenderInterestType.flatOnOriginal,
          dueDay: 10,
          rateBps: 200,
          openingPrincipal: rs(300000),
          openingOriginal: rs(500000),
        ),
        <VaultEntry>[_repaid(rs(100000), _d(2026, 4, 20))],
        _d(2026, 5, 10),
      );
      expect(s.originalAmount, rs(500000));
    });

    test('asOf before the Vault start: nothing yet', () {
      final s = _replay(
        _lender(openingPrincipal: rs(1000000), openingOriginal: rs(1000000)),
        const <VaultEntry>[],
        _d(2026, 3, 31),
      );
      expect(s.periods, isEmpty);
      expect(s.outstandingPrincipal, Money.zero);
      expect(s.originalAmount, Money.zero);
      expect(s.nextDue, isNull);
      expect(s.maxRepayable(_d(2026, 4, 1)), rs(1000000));
    });

    test('no principal at all: empty state', () {
      final s = _replay(_lender(), const <VaultEntry>[], _d(2026, 9, 1));
      expect(s.periods, isEmpty);
      expect(s.interestDue, Money.zero);
      expect(s.nextDue, isNull);
      expect(s.lender.id, _id);
      expect(s.asOf, _d(2026, 9, 1));
    });
  });

  group('payments', () {
    final lender = _lender();
    final base = <VaultEntry>[_received(rs(1000000), _d(2026, 4, 1))];

    test('interest paid, paid in advance and paid in FY', () {
      final s = _replay(lender, <VaultEntry>[
        ...base,
        _interest(rs(15000), _d(2026, 5, 1)),
        _interest(rs(20000), _d(2026, 6, 1)),
      ], _d(2026, 6, 15));
      expect(s.accruedDue, rs(30000));
      expect(s.interestPaid, rs(35000));
      expect(s.interestDue, Money.zero);
      expect(s.paidInAdvance, rs(5000));
      expect(s.paidInFy(const FinancialYear(2026)), rs(35000));
      expect(s.paidInFy(const FinancialYear(2025)), Money.zero);
      expect(s.nextDue!.payable, rs(10000));
    });

    test('next payable never goes below zero', () {
      final s = _replay(lender, <VaultEntry>[
        ...base,
        _interest(rs(50000), _d(2026, 5, 1)),
      ], _d(2026, 5, 15));
      expect(s.nextDue!.accrued, rs(15000));
      expect(s.nextDue!.payable, Money.zero);
      expect(s.paidInAdvance, rs(35000));
    });
  });

  group('filtering', () {
    test('a reversed entry and its reversal are both dropped', () {
      final dup = _received(rs(1000000), _d(2026, 4, 1), id: 'dup');
      final s = _replay(_lender(), <VaultEntry>[
        _received(rs(1000000), _d(2026, 4, 1)),
        dup,
        // Reversed after asOf: still as if it never happened.
        reversalOf(dup, _d(2026, 6, 20)),
      ], _d(2026, 5, 1));
      expect(s.accruedDue, rs(15000));
      expect(s.outstandingPrincipal, rs(1000000));
    });

    test('other lenders, other types and a malformed reversal are ignored', () {
      final s = _replay(_lender(), <VaultEntry>[
        _received(rs(1000000), _d(2026, 4, 1)),
        _received(rs(500000), _d(2026, 4, 1), lid: 'other'),
        entry(VaultEntryType.capitalAdded, rs(100000), _d(2026, 4, 1)),
        entry(VaultEntryType.reversal, rs(1), _d(2026, 4, 2)),
      ], _d(2026, 5, 1));
      expect(s.accruedDue, rs(15000));
    });

    test('entries after asOf are ignored, but maxRepayable sees them', () {
      final s = _replay(_lender(), <VaultEntry>[
        _received(rs(1000000), _d(2026, 4, 1)),
        _repaid(rs(900000), _d(2026, 7, 1)),
      ], _d(2026, 5, 1));
      expect(s.outstandingPrincipal, rs(1000000));
      expect(s.totalPrincipalRepaid, Money.zero);
      expect(s.maxRepayable(_d(2026, 5, 1)), rs(100000));
    });

    test('invalid data before the start still replays without going '
        'negative', () {
      // A receipt and a larger repayment dated before the Vault start.
      final s = _replay(
        _lender(openingPrincipal: rs(100000)),
        <VaultEntry>[
          _repaid(rs(300000), _d(2026, 2, 28)),
          _received(rs(100000), _d(2026, 3, 15)),
        ],
        _d(2026, 5, 1),
        startOn: _d(2026, 4, 10),
      );
      // Accrual starts at the earliest receipt (15 Mar); the 28 Feb
      // repayment lands before the first period and keeps base at ₹0.
      expect(s.periods, isEmpty);
      expect(s.outstandingPrincipal, rs(-100000));
      expect(s.maxRepayable(_d(2026, 5, 1)), Money.zero);
    });
  });
}
