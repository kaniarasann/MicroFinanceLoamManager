import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';

// All reminder kinds share one cap (Android allows about 500 pending
// alarms per app). The soonest are kept, ids and order are unchanged.

PlannedNotification _n(int id, CivilDate date, DigestTime time) =>
    PlannedNotification(
      id: id,
      kind: NotificationKind.digest,
      date: date,
      time: time,
      title: 't$id',
      body: 'b$id',
    );

void main() {
  const day1 = CivilDate(2026, 12, 21);
  const day2 = CivilDate(2026, 12, 22);
  const eight = DigestTime(8, 0);
  const nine = DigestTime(9, 0);

  test('a plan within the cap is returned as is', () {
    final plan = <PlannedNotification>[_n(1, day1, eight), _n(2, day2, nine)];
    expect(identical(capNotificationPlan(plan, max: 2), plan), isTrue);
  });

  test('keeps the soonest by date, then time, then id, in plan order', () {
    final plan = <PlannedNotification>[
      _n(3000, day2, eight), // lender, later day: dropped
      _n(100, day1, nine),
      _n(2000, day1, eight),
      _n(1000, day1, eight),
    ];
    final kept = capNotificationPlan(plan, max: 3);
    expect(kept.map((PlannedNotification n) => n.id), <int>[100, 2000, 1000]);

    final tie = capNotificationPlan(plan, max: 1);
    expect(tie.single.id, 1000); // same date and time: lower id wins
  });

  test('the default cap is 450, under the alarm limit', () {
    expect(maxScheduledNotifications, 450);
    final plan = <PlannedNotification>[
      for (var i = 0; i < 1328; i++) _n(i, day1.addDays(i ~/ 100), eight),
    ];
    final kept = capNotificationPlan(plan);
    expect(kept, hasLength(450));
    expect(kept.last.id, 449);
    expect(<int>{for (final n in kept) n.id}, hasLength(450));
  });
}
