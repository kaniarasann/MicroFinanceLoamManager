import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'ledger_fixtures.dart';
import 'promise_fixtures.dart';

// Task 17: promise reminder ids (2000 + n) are capped so they never reach
// the lender interest range (3000+). Numbering is by promised date, then
// contract id, so the latest-due promises are the ones dropped.

final CivilDate _today = d(2023, 11, 7);

PromisedLoan _promised(String cid, CivilDate on) => PromisedLoan(
  contractId: cid,
  borrowerId: 'b-$cid',
  borrowerName: 'P $cid',
  borrowerPhoneE164: '+919811111111',
  loanNo: 5,
  frequency: Frequency.weekly,
  isInterest: false,
  promise: promiseDoc(
    'p-$cid',
    contractId: cid,
    amount: rs(1000),
    recordedOn: _today,
    promisedOn: on,
  ),
  promisedOn: on,
  held: rs(1000),
  heldOverdue: rs(1000),
  toCollect: rs(1000),
  heldOverdueRows: 1,
  daysOverdue: 3,
  oldestDueDate: d(2023, 11, 4),
);

List<PlannedNotification> _plan(
  List<PromisedLoan> promised, {
  int maxPromises = maxPromiseReminders,
}) => planCollectionNotifications(
  prefs: const NotificationPrefs(),
  today: _today,
  nowMinuteOfDay: 0,
  rows: const <DueRowItem>[],
  overdue: const <OverdueItem>[],
  promised: promised,
  companyName: 'Sri Lakshmi Finance',
  maxPromises: maxPromises,
);

List<PlannedNotification> _reminders(List<PlannedNotification> p) =>
    <PlannedNotification>[
      for (final n in p)
        if (n.kind == NotificationKind.promise) n,
    ];

void main() {
  test('the cap keeps promise ids below the lender range', () {
    expect(
      promiseIdBase + maxPromiseReminders,
      lessThanOrEqualTo(lenderInterestIdBase),
    );
  });

  test('1,200 promises: 900 reminders, ids 2000..2899, latest dropped', () {
    // 14 days × ~86 loans a day = 1,204 promised loans in the window.
    final promised = <PromisedLoan>[
      for (var i = 0; i < 1204; i++)
        _promised(
          'c${i.toString().padLeft(4, '0')}',
          _today.addDays(i % notificationWindowDays),
        ),
    ];
    final r = _reminders(_plan(promised));
    expect(r, hasLength(maxPromiseReminders));
    expect(r.first.id, promiseIdBase);
    expect(r.last.id, promiseIdBase + maxPromiseReminders - 1);
    expect(
      r.every((PlannedNotification n) => n.id < lenderInterestIdBase),
      isTrue,
    );
    // Kept = the 900 earliest by (date, contract id).
    final expected = <PromisedLoan>[...promised]
      ..sort((PromisedLoan a, PromisedLoan b) {
        final byDate = a.promisedOn.compareTo(b.promisedOn);
        return byDate != 0 ? byDate : a.contractId.compareTo(b.contractId);
      });
    expect(
      <String?>[for (final n in r) n.contractId],
      <String>[
        for (final l in expected.take(maxPromiseReminders)) l.contractId,
      ],
    );
    final lastKept = r.last.date;
    for (final l in expected.skip(maxPromiseReminders)) {
      expect(l.promisedOn.isBefore(lastKept), isFalse);
    }
  });

  test('numbering does not depend on the input order', () {
    final a = _promised('ca', _today.addDays(2));
    final b = _promised('cb', _today.addDays(2));
    final c = _promised('cc', _today.addDays(1));
    final one = _reminders(_plan(<PromisedLoan>[a, b, c]));
    final two = _reminders(_plan(<PromisedLoan>[b, c, a]));
    expect(one, two);
    expect(
      <String?>[for (final n in one) n.contractId],
      <String>['cc', 'ca', 'cb'],
    );
    expect(<int>[for (final n in one) n.id], <int>[2000, 2001, 2002]);
  });

  test('a smaller cap drops the latest-due ones', () {
    final r = _reminders(
      _plan(<PromisedLoan>[
        _promised('late', _today.addDays(5)),
        _promised('early', _today.addDays(1)),
        _promised('mid', _today.addDays(3)),
      ], maxPromises: 2),
    );
    expect(
      <String?>[for (final n in r) n.contractId],
      <String>['early', 'mid'],
    );
  });

  test('a cap past the lender range is rejected', () {
    expect(
      () => _plan(const <PromisedLoan>[], maxPromises: 1001),
      throwsA(isA<AssertionError>()),
    );
  });
}
