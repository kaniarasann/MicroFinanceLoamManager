import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/lender_interest.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/vault/application/lender_view.dart';

import '../../domain/vault/vault_fixtures.dart';

// The lender screens' labels over `replayLender` (Task 11).

CivilDate _d(int y, int m, int d) => CivilDate(y, m, d);
Money _rs(int r) => Money.fromRupees(r);

VaultLender _lender({
  List<LenderRate> rates = const <LenderRate>[
    LenderRate(from: CivilDate(2026, 4, 1), rateBps: 150),
  ],
  int dueDay = 1,
}) => VaultLender(
  id: 'l1',
  name: 'Ramesh Capital',
  nameLower: 'ramesh capital',
  interestType: LenderInterestType.monthlyOnOutstanding,
  dueDay: dueDay,
  rates: rates,
  activityId: 'a',
  recordedBy: 'u',
  recordedByName: 'Ravi',
  clientRecordedAt: vt0,
  deviceId: 'd',
);

VaultEntry _e(VaultEntryType t, int rupees, CivilDate on, {String? id}) =>
    entry(t, _rs(rupees), on, id: id, lenderId: 'l1');

LenderState _replay(List<VaultEntry> e, CivilDate asOf, {VaultLender? l}) =>
    replayLender(l ?? _lender(), e, asOf: asOf, startOn: _d(2026, 4, 1));

void main() {
  final received = _e(VaultEntryType.lenderReceived, 1000000, _d(2026, 4, 1));

  test('labels', () {
    expect(
      lenderInterestTypeLabel(LenderInterestType.flatOnOriginal),
      'Flat on original',
    );
    expect(lenderRateLabel(150), '1.5% a month');
    expect(
      <String>[
        for (final d in <int>[1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 31])
          ordinalDay(d),
      ],
      <String>[
        '1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '22nd', //
        '23rd', '31st',
      ],
    );
    final l = _lender(
      dueDay: 20,
      rates: const <LenderRate>[
        LenderRate(from: CivilDate(2026, 4, 1), rateBps: 150),
        LenderRate(from: CivilDate(2027, 1, 20), rateBps: 200),
      ],
    );
    expect(
      lenderTermsLine(l, _d(2026, 12, 17)),
      'Monthly on outstanding · 1.5% a month · due on the 20th',
    );
    expect(
      lenderScheduledRateLine(l, _d(2026, 12, 17)),
      '2% a month from 20 Jan 2027',
    );
    expect(lenderScheduledRateLine(_lender(), _d(2026, 12, 17)), isNull);
  });

  group('lenderBadge', () {
    test('overdue: unpaid from an earlier due date', () {
      final b = lenderBadge(_replay(<VaultEntry>[received], _d(2026, 5, 2)));
      expect(b.label, 'Interest overdue · ₹15,000');
      expect(b.kind, LenderBadgeKind.overdue);
    });
    test('due today', () {
      final b = lenderBadge(_replay(<VaultEntry>[received], _d(2026, 5, 1)));
      expect(b.label, 'Interest due today · ₹15,000');
      expect(b.kind, LenderBadgeKind.upcoming);
    });
    test('paid in advance', () {
      final b = lenderBadge(
        _replay(<VaultEntry>[
          received,
          _e(VaultEntryType.lenderInterestPaid, 20000, _d(2026, 4, 20)),
        ], _d(2026, 4, 25)),
      );
      expect(b.label, 'Paid in advance ₹20,000');
      expect(b.kind, LenderBadgeKind.collected);
    });
    test('next due', () {
      final b = lenderBadge(_replay(<VaultEntry>[received], _d(2026, 4, 25)));
      expect(b.label, 'Interest due 1 May · ₹15,000');
      expect(b.kind, LenderBadgeKind.upcoming);
    });
    test('nothing at work', () {
      final b = lenderBadge(_replay(const <VaultEntry>[], _d(2026, 4, 25)));
      expect(b.label, 'No principal outstanding');
      expect(b.kind, LenderBadgeKind.neutral);
    });
  });

  test('period status labels and totals', () {
    final s = _replay(<VaultEntry>[
      received,
      _e(VaultEntryType.lenderInterestPaid, 5000, _d(2026, 5, 2)),
    ], _d(2026, 6, 10));
    final labels = s.periodRows.map(lenderPeriodStatusLabel).toList();
    expect(labels, <String>['Part paid · ₹10,000 left', 'Due', 'Accruing']);
    final paid = _replay(<VaultEntry>[
      received,
      _e(VaultEntryType.lenderInterestPaid, 15000, _d(2026, 5, 2)),
    ], _d(2026, 5, 10));
    expect(lenderPeriodStatusLabel(paid.periodRows.first), 'Paid');

    final t = lenderTotals(<LenderState>[
      s,
      paid,
    ], FinancialYear.of(_d(2026, 6, 10)));
    expect(t.count, 2);
    expect(t.outstanding, _rs(2000000));
    expect(t.interestDue, _rs(25000));
    expect(t.interestPaidInFy, _rs(20000));
  });
}
