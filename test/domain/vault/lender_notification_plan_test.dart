import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/lender_interest.dart';
import 'package:nordic_ledger/domain/ledger/lender_notification_plan.dart';
import 'package:nordic_ledger/domain/ledger/notification_plan.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../ledger/ledger_fixtures.dart';
import 'vault_fixtures.dart';

CivilDate _d(int y, int m, int d) => CivilDate(y, m, d);

final CivilDate _start = _d(2026, 4, 1);

const NotificationPrefs _on = NotificationPrefs();

VaultLender _lender({
  String id = 'ramesh',
  String name = 'Ramesh Capital',
  int dueDay = 1,
}) => VaultLender(
  id: id,
  name: name,
  nameLower: name.toLowerCase(),
  interestType: LenderInterestType.monthlyOnOutstanding,
  dueDay: dueDay,
  rates: <LenderRate>[LenderRate(from: _start, rateBps: 150)],
  activityId: 'act-$id',
  recordedBy: 'uid-owner',
  recordedByName: 'Kani',
  clientRecordedAt: vt0,
  deviceId: 'dev',
);

VaultEntry _e(VaultEntryType t, int rupees, CivilDate on, String lid) =>
    entry(t, rs(rupees), on, accountId: hdfc, lenderId: lid);

/// ₹10,00,000 received on 1 Apr 2026 at 1.5% a month on the outstanding:
/// ₹15,000 falls due on each due date. [interestPaid] rupees paid on
/// 2 Apr, [repaid] rupees of principal repaid on [repaidOn].
LenderState _state(
  CivilDate asOf, {
  int interestPaid = 0,
  int repaid = 0,
  CivilDate? repaidOn,
  VaultLender? lender,
}) {
  final l = lender ?? _lender();
  return replayLender(
    l,
    <VaultEntry>[
      _e(VaultEntryType.lenderReceived, 1000000, _start, l.id),
      if (interestPaid > 0)
        _e(
          VaultEntryType.lenderInterestPaid,
          interestPaid,
          _d(2026, 4, 2),
          l.id,
        ),
      if (repaid > 0)
        _e(VaultEntryType.lenderPrincipalRepaid, repaid, repaidOn!, l.id),
    ],
    asOf: asOf,
    startOn: _start,
  );
}

List<PlannedNotification> _plan(
  CivilDate today,
  List<LenderState> lenders, {
  NotificationPrefs prefs = _on,
  int nowMinute = 7 * 60,
  int maxReminders = maxLenderReminders,
}) => planLenderNotifications(
  prefs: prefs,
  today: today,
  nowMinuteOfDay: nowMinute,
  lenders: lenders,
  companyName: 'Sri Lakshmi Finance',
  companyId: 'V1',
  maxReminders: maxReminders,
);

void main() {
  final dec1 = _d(2026, 12, 1);

  test('D-5: "Interest due to Ramesh Capital: ₹15,000 today" on the due '
      'date, at the digest time, tagged with the company and lender', () {
    // Paid ₹1,05,000 = May..Nov; December's ₹15,000 falls due today.
    final s = _state(dec1, interestPaid: 105000);
    expect(s.interestDue, rs(15000));
    final plan = _plan(dec1, <LenderState>[s]);
    expect(plan, <PlannedNotification>[
      PlannedNotification(
        id: lenderInterestIdBase,
        kind: NotificationKind.lenderInterest,
        date: dec1,
        time: DigestTime.fallback,
        title: 'Sri Lakshmi Finance',
        body: 'Interest due to Ramesh Capital: ₹15,000 today',
        companyId: 'V1',
        lenderId: 'ramesh',
      ),
    ]);
    expect(plan.single.id, 3000);
    // The next due (1 Jan) is outside the 14-day window.
    expect(s.nextDue!.dueOn, _d(2027, 1, 1));
  });

  test("today's reminder includes arrears (the whole interest due)", () {
    final plan = _plan(dec1, <LenderState>[_state(dec1, interestPaid: 75000)]);
    expect(plan.single.body, 'Interest due to Ramesh Capital: ₹45,000 today');
  });

  test("today's slot is skipped once the digest time has passed", () {
    final s = _state(dec1, interestPaid: 105000);
    expect(_plan(dec1, <LenderState>[s], nowMinute: 8 * 60), isEmpty);
    expect(_plan(dec1, <LenderState>[s], nowMinute: 8 * 60 - 1), hasLength(1));
  });

  test('follows the digest time setting', () {
    final s = _state(dec1, interestPaid: 105000);
    final plan = _plan(
      dec1,
      <LenderState>[s],
      prefs: const NotificationPrefs(digestTime: '18:30'),
      nowMinute: 9 * 60,
    );
    expect(plan.single.time, const DigestTime(18, 30));
  });

  test('the lender reminder setting off → none', () {
    final s = _state(dec1, interestPaid: 105000);
    expect(
      _plan(dec1, <LenderState>[
        s,
      ], prefs: const NotificationPrefs(lenderReminderEnabled: false)),
      isEmpty,
    );
  });

  test('the other collection settings do not turn it off', () {
    final s = _state(dec1, interestPaid: 105000);
    expect(
      _plan(
        dec1,
        <LenderState>[s],
        prefs: const NotificationPrefs(
          digestEnabled: false,
          overdueNudgeEnabled: false,
        ),
      ),
      hasLength(1),
    );
  });

  test('the next due date inside the window: what will be payable then', () {
    final today = _d(2026, 12, 20);
    // Paid through December's due.
    final s = _state(today, interestPaid: 120000);
    final plan = _plan(today, <LenderState>[s], nowMinute: 23 * 60);
    expect(plan.single.date, _d(2027, 1, 1));
    expect(plan.single.body, 'Interest due to Ramesh Capital: ₹15,000 today');
    expect(plan.single.lenderId, 'ramesh');
  });

  test('the next due date outside the window → none', () {
    final today = _d(2026, 12, 17); // window ends 30 Dec
    expect(
      _plan(today, <LenderState>[_state(today, interestPaid: 120000)]),
      isEmpty,
    );
    // 19 Dec: the window ends on 1 Jan, the due date itself.
    final edge = _d(2026, 12, 19);
    expect(
      _plan(edge, <LenderState>[
        _state(edge, interestPaid: 120000),
      ]).single.date,
      _d(2027, 1, 1),
    );
  });

  test('interest due but today is not a due date → no reminder today', () {
    final today = _d(2026, 12, 2);
    final s = _state(today, interestPaid: 105000);
    expect(s.interestDue, rs(15000));
    expect(_plan(today, <LenderState>[s]), isEmpty);
  });

  test('a due date with nothing unpaid → none; interest paid in advance → '
      'no upcoming reminder', () {
    expect(
      _plan(dec1, <LenderState>[_state(dec1, interestPaid: 120000)]),
      isEmpty,
    );
    final today = _d(2026, 12, 20);
    final ahead = _state(today, interestPaid: 135000);
    expect(ahead.nextDue!.payable, Money.zero);
    expect(_plan(today, <LenderState>[ahead]), isEmpty);
  });

  test('no outstanding principal and no interest due → none', () {
    final today = _d(2026, 6, 1);
    final s = _state(
      today,
      interestPaid: 15000,
      repaid: 1000000,
      repaidOn: _d(2026, 5, 1),
    );
    expect(s.outstandingPrincipal, Money.zero);
    expect(s.interestDue, Money.zero);
    expect(_plan(today, <LenderState>[s]), isEmpty);
  });

  test('fully repaid but interest still due on its due date → reminded', () {
    final may1 = _d(2026, 5, 1);
    final s = _state(may1, repaid: 1000000, repaidOn: may1);
    expect(s.outstandingPrincipal, Money.zero);
    expect(s.nextDue, isNull);
    expect(
      _plan(may1, <LenderState>[s]).single.body,
      'Interest due to Ramesh Capital: ₹15,000 today',
    );
  });

  test('a lender replayed for another day is skipped', () {
    final s = _state(_d(2026, 11, 30), interestPaid: 105000);
    expect(_plan(dec1, <LenderState>[s]), isEmpty);
  });

  test('no lenders → none', () {
    expect(_plan(dec1, const <LenderState>[]), isEmpty);
  });

  test('ordered by date, then by lender order; ids 3000 + n', () {
    final arun = _lender(id: 'arun', name: 'Arun Finance', dueDay: 5);
    final bala = _lender(id: 'bala', name: 'Bala Traders', dueDay: 5);
    final plan = _plan(dec1, <LenderState>[
      _state(dec1, lender: arun, interestPaid: 105000),
      _state(dec1, lender: bala, interestPaid: 105000),
      _state(dec1, interestPaid: 105000),
    ]);
    expect(
      <(int, String?, CivilDate)>[
        for (final n in plan) (n.id, n.lenderId, n.date),
      ],
      <(int, String?, CivilDate)>[
        (3000, 'ramesh', dec1),
        (3001, 'arun', _d(2026, 12, 5)),
        (3002, 'bala', _d(2026, 12, 5)),
      ],
    );
    expect(
      plan.every(
        (PlannedNotification n) => n.kind == NotificationKind.lenderInterest,
      ),
      isTrue,
    );
  });

  test('capped at maxReminders', () {
    final arun = _lender(id: 'arun', name: 'Arun Finance', dueDay: 5);
    final plan = _plan(dec1, <LenderState>[
      _state(dec1, lender: arun, interestPaid: 105000),
      _state(dec1, interestPaid: 105000),
    ], maxReminders: 1);
    expect(plan.single.lenderId, 'ramesh');
  });

  test('ids never collide with the collection plan', () {
    expect(lenderInterestIdBase, greaterThanOrEqualTo(promiseIdBase + 1000));
    expect(
      lenderInterestIdBase,
      greaterThanOrEqualTo(installmentIdBase + maxInstallmentReminders),
    );
  });

  test('the plan is unmodifiable', () {
    final plan = _plan(dec1, <LenderState>[_state(dec1, interestPaid: 105000)]);
    expect(() => plan.add(plan.first), throwsUnsupportedError);
  });
}
