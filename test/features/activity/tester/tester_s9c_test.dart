import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/features/activity/application/activity_providers.dart';

import '../../onboarding/onboarding_test_support.dart';
import '../activity_test_support.dart';

/// Sprint 9c tester cases (independent of the dev suite).
void main() {
  testWidgets('T1 an entry done offline before my last visit but synced '
      'after it still badges', (WidgetTester tester) async {
    final h = await pumpActivityApp(tester);
    await tester.runAsync(() async {
      await h.db.doc('user_settings/$kAshaUid').set(<String, Object?>{
        'lastSeenActivityAt': <String, Object?>{'a': istTs(21, 9)},
      }, SetOptions(merge: true));
      // Happened at 07:00, reached the server at 09:30.
      await seedActivity(
        h.db,
        'late',
        occurredAt: istTs(21, 7),
        recordedAt: istTs(21, 9, 30),
      );
      // Happened and synced before the visit: not new.
      await seedActivity(h.db, 'seen', occurredAt: istTs(21, 8, 30));
    });
    await settle(tester);
    expect(badgeText(tester), '1');
  });

  testWidgets('T2 after opening the feed, a new entry from another owner '
      'badges again', (WidgetTester tester) async {
    final h = await pumpActivityApp(
      tester,
      seed: (db) => seedActivity(db, 'p1', occurredAt: istTs(21, 9)),
    );
    expect(badgeText(tester), '1');
    await openActivity(tester);
    await tester.pageBack();
    await settle(tester);
    expect(badgeText(tester), isNull);
    // Recorded after the visit (the fake stamps lastSeen with real time,
    // so use a far-future server time).
    await tester.runAsync(
      () => seedActivity(
        h.db,
        'p2',
        occurredAt: istTs(21, 10, 5),
        recordedAt: Timestamp.fromDate(DateTime.utc(2099)),
      ),
    );
    await settle(tester);
    expect(badgeText(tester), '1');
  });

  testWidgets('T3 a malformed entry is skipped; the feed still renders', (
    WidgetTester tester,
  ) async {
    await pumpActivityApp(
      tester,
      seed: (db) async {
        await seedActivity(db, 'good', occurredAt: istTs(21, 9));
        await db.doc('companies/a/activity/bad').set(<String, Object?>{
          'type': 'somethingNew',
          'occurredAt': istTs(21, 9, 30),
          'recordedAt': istTs(21, 9, 30),
        });
      },
    );
    await openActivity(tester);
    expect(
      find.byKey(const ValueKey<String>('activity_tile_good')),
      findsOneWidget,
    );
    expect(appContainer(tester).read(activityFeedProvider).value!.count, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('T4 empty feed and filtered-empty states', (
    WidgetTester tester,
  ) async {
    await pumpActivityApp(tester);
    expect(badgeText(tester), isNull);
    await openActivity(tester);
    expect(find.text('No activity yet'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('activity_cat_loans')));
    await settle(tester);
    expect(find.text('No activity matches these filters'), findsOneWidget);
  });

  testWidgets('T5 rename: whitespace-only rejected, exactly 80 accepted', (
    WidgetTester tester,
  ) async {
    final h = await pumpSettingsApp(tester, openMore: true);
    await tapCompanySetting(tester, 'more_company_rename');
    const field = ValueKey<String>('company_name_field');
    const save = ValueKey<String>('company_name_save');
    await tester.enterText(find.byKey(field), '    ');
    await tester.pump();
    await tester.tap(find.byKey(save));
    await settle(tester);
    expect(find.text('Enter your company name.'), findsOneWidget);
    final eighty = 'N' * 80;
    await tester.enterText(find.byKey(field), eighty);
    await tester.pump();
    await tester.tap(find.byKey(save));
    await settle(tester);
    final company = await tester.runAsync(() => h.db.doc('companies/a').get());
    expect(company!.data()!['name'], eighty);
  });

  testWidgets('T6 switcher falls back to the membership name when the '
      'company doc is unavailable', (WidgetTester tester) async {
    final h = await pumpSettingsApp(tester, openMore: true);
    await tester.runAsync(
      () => OnboardingFixtures.membership(
        h.db,
        uid: kAshaUid,
        cid: 'gone',
        name: 'Cached Co',
        joinedAt: DateTime.utc(2026, 11, 3),
        withMemberDoc: false,
      ),
    );
    await settle(tester);
    await tapSetting(tester, 'more_switch_company');
    final sheet = find.byKey(const ValueKey<String>('company_switcher'));
    expect(
      find.descendant(of: sheet, matching: find.text('Cached Co')),
      findsOneWidget,
    );
  });
}
