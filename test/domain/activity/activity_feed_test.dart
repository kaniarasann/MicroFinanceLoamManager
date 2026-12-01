import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/activity/activity_feed.dart';
import 'package:nordic_ledger/domain/models/models.dart';

/// IST wall time → instant.
DateTime ist(int y, int m, int d, [int h = 0, int min = 0]) =>
    istInstantFromWall(DateTime(y, m, d, h, min));

ActivityEvent ev(
  String id, {
  DateTime? occurred,
  DateTime? recorded,
  String actor = 'b',
  ActivityType type = ActivityType.paymentRecorded,
  List<ActivityChange>? changes,
}) => ActivityEvent(
  id: id,
  type: type,
  categories: <ActivityCategory>[type.primaryCategory],
  actorUid: actor,
  actorName: 'Bala',
  actorRole: Role.owner,
  occurredAt: occurred ?? ist(2026, 12, 1, 10),
  recordedAt: recorded,
  deviceId: 'd',
  subjectKind: ActivitySubjectKind.contract,
  subjectId: 'c1',
  subjectLabel: 'Loan #01 · Meena',
  changes: changes,
);

void main() {
  const today = CivilDate(2026, 12, 1);

  group('IST conversion', () {
    test('istWall / istInstantFromWall round-trip, independent of zone', () {
      final i = ist(2026, 12, 1, 0, 15);
      expect(i, DateTime.utc(2026, 11, 30, 18, 45));
      expect(istWall(i).hour, 0);
      expect(istDayOf(i), today);
      // 23:59 IST is still the same civil day.
      expect(istDayOf(ist(2026, 12, 1, 23, 59)), today);
      expect(istStartOfDay(today), DateTime.utc(2026, 11, 30, 18, 30));
    });

    test('activityTimeLabel is 24-hour IST with leading zeros', () {
      expect(activityTimeLabel(ist(2026, 12, 1, 9, 5)), '09:05');
      expect(activityTimeLabel(ist(2026, 12, 1, 17, 45)), '17:45');
    });
  });

  test('day labels: Today, Yesterday, weekday date, other year', () {
    expect(activityDayLabel(today, today), 'Today');
    expect(activityDayLabel(const CivilDate(2026, 11, 30), today), 'Yesterday');
    expect(
      activityDayLabel(const CivilDate(2026, 11, 28), today),
      'Sat, 28 Nov',
    );
    expect(
      activityDayLabel(const CivilDate(2025, 11, 28), today),
      'Fri, 28 Nov 2025',
    );
  });

  test('counts, badge label and end note', () {
    expect(activityEventCount(1), '1 event');
    expect(activityEventCount(3), '3 events');
    expect(activityBadgeLabel(0), '');
    expect(activityBadgeLabel(-1), '');
    expect(activityBadgeLabel(12), '12');
    expect(activityBadgeLabel(99), '99');
    expect(activityBadgeLabel(100), '99+');
    expect(
      activityFeedEndNote(const CivilDate(2026, 11, 30)),
      'Activity is recorded from 30 Nov 2026. Use Reports for earlier loans '
      'and payments.',
    );
  });

  test('offline pill only when synced more than 5 minutes later', () {
    final at = ist(2026, 12, 1, 9);
    expect(activityOfflineLabel(ev('a', occurred: at)), isNull); // pending
    expect(
      activityOfflineLabel(
        ev('a', occurred: at, recorded: at.add(const Duration(minutes: 5))),
      ),
      isNull,
    );
    expect(
      activityOfflineLabel(
        ev('a', occurred: at, recorded: ist(2026, 12, 1, 14, 5)),
      ),
      'Recorded offline · synced 14:05',
    );
  });

  test('groupActivityByDay: newest first, IST days, de-duplicated', () {
    final days = groupActivityByDay(<ActivityEvent>[
      ev('y', occurred: ist(2026, 11, 30, 23, 50)),
      ev('t1', occurred: ist(2026, 12, 1, 0, 10)),
      ev('t2', occurred: ist(2026, 12, 1, 11, 42)),
      ev('t2', occurred: ist(2026, 12, 1, 11, 42)), // duplicate id
      ev('t0', occurred: ist(2026, 12, 1, 0, 10)), // same time: by id desc
    ]);
    expect(days.map((ActivityDay d) => d.day), <CivilDate>[
      today,
      const CivilDate(2026, 11, 30),
    ]);
    expect(days.first.events.map((ActivityEvent e) => e.id), <String>[
      't2',
      't1',
      't0',
    ]);
    expect(days.last.events.single.id, 'y');
    expect(groupActivityByDay(const <ActivityEvent>[]), isEmpty);
  });

  group('ActivityFilter', () {
    test('defaults and labels', () {
      const f = ActivityFilter();
      expect(f.isDefault, isTrue);
      expect(f.window(today), isNull);
      expect(f.withCategory(ActivityCategory.money).isDefault, isFalse);
      expect(f.withActor('u').isDefault, isFalse);
      expect(f.withRange(ActivityDateRange.today).isDefault, isFalse);
      expect(ActivityDateRange.values.map(activityDateRangeLabel), <String>[
        'Any date',
        'Today',
        '7 days',
        '30 days',
        'This month',
        'Custom',
      ]);
      expect(
        activityDateRangeLabel(
          ActivityDateRange.custom,
          from: const CivilDate(2026, 11, 3),
          to: const CivilDate(2026, 11, 9),
        ),
        '3 Nov – 9 Nov',
      );
      expect(
        <ActivityCategory?>[
          null,
          ...ActivityCategory.values,
        ].map(activityCategoryLabel),
        <String>[
          'All',
          'Loans',
          'Money',
          'Borrowers & schedule',
          'Team & company',
        ],
      );
    });

    test('filters combine and keep each other', () {
      final f = const ActivityFilter()
          .withCategory(ActivityCategory.loans)
          .withActor('u1')
          .withRange(ActivityDateRange.last7Days);
      expect(f.category, ActivityCategory.loans);
      expect(f.actorUid, 'u1');
      expect(f.range, ActivityDateRange.last7Days);
      final g = f.withCategory(null).withActor(null);
      expect(g.range, ActivityDateRange.last7Days);
      expect(g.category, isNull);
      expect(g.actorUid, isNull);
      expect(f, equals(f.withActor('u1')));
      expect(f.hashCode, f.withActor('u1').hashCode);
      expect(f == g, isFalse);
    });

    test('windows are IST half-open day ranges', () {
      ActivityWindow w(ActivityDateRange r) =>
          const ActivityFilter().withRange(r).window(today)!;
      final tomorrow = istStartOfDay(today.addDays(1));
      expect(
        w(ActivityDateRange.today),
        ActivityWindow(istStartOfDay(today), tomorrow),
      );
      expect(
        w(ActivityDateRange.last7Days).from,
        istStartOfDay(const CivilDate(2026, 11, 25)),
      );
      expect(
        w(ActivityDateRange.last30Days).from,
        istStartOfDay(const CivilDate(2026, 11, 2)),
      );
      expect(
        w(ActivityDateRange.thisMonth).from,
        istStartOfDay(const CivilDate(2026, 12, 1)),
      );
      expect(w(ActivityDateRange.thisMonth).to, tomorrow);
      final c = const ActivityFilter().withRange(
        ActivityDateRange.custom,
        from: const CivilDate(2026, 11, 9),
        to: const CivilDate(2026, 11, 3), // reversed: swapped
      );
      expect(c.customFrom, const CivilDate(2026, 11, 3));
      expect(
        c.window(today),
        ActivityWindow(
          istStartOfDay(const CivilDate(2026, 11, 3)),
          istStartOfDay(const CivilDate(2026, 11, 10)),
        ),
      );
      expect(c.window(today).hashCode, c.window(today).hashCode);
      expect(
        () => const ActivityFilter().withRange(ActivityDateRange.custom),
        throwsArgumentError,
      );
      // A preset clears the custom dates.
      expect(c.withRange(ActivityDateRange.today).customFrom, isNull);
    });
  });

  group('unread', () {
    final now = ist(2026, 12, 1, 10);
    final server = ist(2026, 12, 1, 8);
    final local = ist(2026, 12, 1, 9);

    test('since: the later of server and local; else 7 days back', () {
      expect(
        activityUnreadSince(server: server, local: local, now: now),
        local,
      );
      expect(
        activityUnreadSince(server: local, local: server, now: now),
        local,
      );
      expect(
        activityUnreadSince(server: server, local: null, now: now),
        server,
      );
      // Pending serverTimestamp reads back null: the local mark holds.
      expect(activityUnreadSince(server: null, local: local, now: now), local);
      expect(
        activityUnreadSince(server: null, local: null, now: now),
        now.subtract(const Duration(days: 7)),
      );
    });

    test('own, pending and older entries never count', () {
      final since = ist(2026, 12, 1, 9);
      final entries = <ActivityEvent>[
        ev('1', recorded: ist(2026, 12, 1, 9, 30)), // counts
        ev('2', recorded: ist(2026, 12, 1, 9, 45), actor: 'me'), // own
        ev('3'), // pending (own write)
        ev('4', recorded: ist(2026, 12, 1, 8, 59)), // before
        ev('5', recorded: since), // equal: not after
        // Happened before `since` but synced after: counts (offline).
        ev('6', occurred: ist(2026, 11, 28), recorded: ist(2026, 12, 1, 9, 50)),
      ];
      expect(countUnreadActivity(entries, uid: 'me', since: since), 2);
      expect(isActivityUnread(entries[0], uid: 'me', since: since), isTrue);
      expect(isActivityUnread(entries[1], uid: 'me', since: since), isFalse);
    });
  });

  test('every type has a label and a tone', () {
    final tones = <ActivityTone>{};
    for (final t in ActivityType.values) {
      expect(activityTypeLabel(t), isNotEmpty);
      tones.add(activityTone(t));
    }
    expect(tones, ActivityTone.values.toSet());
    expect(activityTone(ActivityType.paymentRecorded), ActivityTone.moneyIn);
    expect(activityTone(ActivityType.loanCancelled), ActivityTone.destructive);
    expect(
      activityTone(ActivityType.installmentRescheduled),
      ActivityTone.schedule,
    );
    expect(activityTone(ActivityType.borrowerEdited), ActivityTone.neutral);
    expect(
      activityTypeLabel(ActivityType.companySettingsChanged),
      'Company renamed',
    );
  });

  test('changes label', () {
    expect(activityChangesLabel(ev('a')), isNull);
    const c = ActivityChange(field: 'Locality', before: 'A', after: 'B');
    expect(
      activityChangesLabel(ev('a', changes: <ActivityChange>[c])),
      '1 field updated',
    );
    expect(
      activityChangesLabel(ev('a', changes: <ActivityChange>[c, c, c])),
      '3 fields updated',
    );
  });
}
