import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/features/activity/application/activity_providers.dart';
import 'package:nordic_ledger/features/activity/presentation/screens/activity_screen.dart';
import 'package:nordic_ledger/features/activity/presentation/widgets/activity_changes_table.dart';
import 'package:nordic_ledger/features/activity/presentation/widgets/activity_detail_pane.dart';
import 'package:nordic_ledger/features/company/presentation/widgets/member_avatar.dart';

import 'activity_test_support.dart';

/// Two unread entries by Bala, one own entry (never counts) and one Bala
/// entry from before the 7-day first-visit window.
Future<void> seedMixed(FakeFirebaseFirestore db) async {
  await seedActivity(db, 'p1', occurredAt: istTs(21, 9, 30));
  await seedBorrowerEdit(db, 'e1', at: istTs(20, 17, 5));
  await seedActivity(
    db,
    'own',
    actorUid: kAshaUid,
    actorName: 'Asha Rao',
    occurredAt: istTs(21, 8),
  );
  await seedActivity(db, 'old', occurredAt: istTs(10, 12));
}

void main() {
  for (final width in <double>[400, 1280]) {
    final label = width < 600 ? 'compact' : 'expanded';

    group('bell @$label', () {
      testWidgets('owner sees the bell; badge counts others since 7 days', (
        WidgetTester tester,
      ) async {
        await pumpActivityApp(tester, width: width, seed: seedMixed);
        expect(bell(), findsOneWidget);
        expect(badgeText(tester), '2');
        expect(find.bySemanticsLabel('Activity, 2 unread'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('collector sees no bell and /activity redirects home', (
        WidgetTester tester,
      ) async {
        await pumpActivityApp(
          tester,
          width: width,
          role: 'collector',
          seed: seedMixed,
        );
        expect(bell(), findsNothing);
        appContainer(tester).read(appRouterProvider).go(AppRoutes.activity);
        await settle(tester);
        expect(find.byType(ActivityScreen), findsNothing);
        expect(find.text('Dashboard'), findsWidgets);
        // No badge listener is opened for a collector.
        expect(appContainer(tester).read(unreadActivityCountProvider), 0);
      });

      testWidgets('opening Activity clears the badge', (
        WidgetTester tester,
      ) async {
        final h = await pumpActivityApp(tester, width: width, seed: seedMixed);
        expect(badgeText(tester), '2');
        await openActivity(tester);
        expect(find.byType(ActivityScreen), findsOneWidget);
        // Unread dots stay for this visit.
        expect(
          find.byKey(const ValueKey<String>('activity_unread_count')),
          findsOneWidget,
        );
        await tester.pageBack();
        await settle(tester);
        expect(badgeText(tester), isNull);
        final settings = await tester.runAsync(
          () => h.db.doc('user_settings/$kAshaUid').get(),
        );
        final seen = settings!.data()!['lastSeenActivityAt'] as Map;
        expect(seen['a'], isNotNull);
      });
    });

    group('Activity screen @$label', () {
      testWidgets('day groups, type labels, before → after detail', (
        WidgetTester tester,
      ) async {
        await pumpActivityApp(tester, width: width, seed: seedMixed);
        await openActivity(tester);
        expect(find.text('Today'), findsOneWidget);
        expect(find.text('Yesterday'), findsOneWidget);
        expect(find.text('Payment'), findsWidgets);
        expect(find.text('Borrower edited'), findsOneWidget);
        expect(
          find.textContaining('Recorded ₹2,500 UPI payment on Loan #24'),
          findsWidgets,
        );
        expect(find.text('2 fields updated'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('activity_tile_e1')),
        );
        await settle(tester);
        expect(find.byType(ActivityDetailPane), findsOneWidget);
        expect(find.byType(ActivityChangesTable), findsOneWidget);
        expect(find.text('Gandhi Nagar'), findsOneWidget);
        expect(find.text('Anna Nagar'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('activity_open_borrower')),
          findsOneWidget,
        );
        if (width >= 840) {
          // 40/60 split: the list stays beside the detail.
          expect(
            find.byKey(const ValueKey<String>('activity_list')),
            findsOneWidget,
          );
        } else {
          expect(
            find.byKey(const ValueKey<String>('activity_list')),
            findsNothing,
          );
        }
        // F3 (emulator 2026-12-03): the detail keeps the page margin.
        final avatar = tester.getTopLeft(
          find.descendant(
            of: find.byType(ActivityDetailPane),
            matching: find.byType(MemberAvatar),
          ),
        );
        expect(avatar.dx, greaterThanOrEqualTo(16));
        final table = tester.getTopLeft(find.byType(ActivityChangesTable));
        expect(table.dx, greaterThanOrEqualTo(16));
        if (width < 600) {
          final right = tester.getTopRight(find.byType(ActivityChangesTable));
          expect(right.dx, lessThanOrEqualTo(width - 16));
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('reason and offline pill', (WidgetTester tester) async {
        await pumpActivityApp(
          tester,
          width: width,
          seed: (db) async {
            await seedActivity(
              db,
              'x1',
              type: 'loanCancelled',
              occurredAt: istTs(21, 8),
              amountPaise: null,
              mode: null,
              reason: 'Duplicate entry',
            );
            await seedActivity(
              db,
              'o1',
              occurredAt: istTs(21, 7),
              recordedAt: istTs(21, 9, 40),
            );
          },
        );
        await openActivity(tester);
        expect(find.text('Loan cancelled'), findsOneWidget);
        expect(find.text('Reason: Duplicate entry'), findsOneWidget);
        expect(find.text('Recorded offline · synced 09:40'), findsOneWidget);
        await tester.tap(
          find.byKey(const ValueKey<String>('activity_tile_x1')),
        );
        await settle(tester);
        expect(
          find.byKey(const ValueKey<String>('activity_detail_reason')),
          findsOneWidget,
        );
      });

      testWidgets('category and person filters combine', (
        WidgetTester tester,
      ) async {
        await pumpActivityApp(
          tester,
          width: width,
          seed: (db) async {
            await seedActivity(db, 'pb', occurredAt: istTs(21, 9));
            await seedActivity(
              db,
              'pc',
              actorUid: kColeUid,
              actorName: 'Cole',
              actorRole: 'collector',
              occurredAt: istTs(21, 8),
            );
            await seedBorrowerEdit(
              db,
              'ec',
              at: istTs(21, 7),
              actorUid: kColeUid,
            );
          },
        );
        await openActivity(tester);
        Finder tile(String id) =>
            find.byKey(ValueKey<String>('activity_tile_$id'));
        expect(tile('pb'), findsOneWidget);
        expect(tile('pc'), findsOneWidget);
        expect(tile('ec'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey<String>('activity_cat_money')),
        );
        await settle(tester);
        expect(tile('pb'), findsOneWidget);
        expect(tile('pc'), findsOneWidget);
        expect(tile('ec'), findsNothing);

        await tester.tap(
          find.byKey(const ValueKey<String>('activity_person_filter')),
        );
        await settle(tester);
        await tester.tap(
          find.byKey(const ValueKey<String>('activity_person_$kColeUid')),
        );
        await settle(tester);
        expect(tile('pb'), findsNothing);
        expect(tile('pc'), findsOneWidget);
        expect(tile('ec'), findsNothing);

        await tester.tap(
          find.byKey(const ValueKey<String>('activity_cat_all')),
        );
        await settle(tester);
        expect(tile('pc'), findsOneWidget);
        expect(tile('ec'), findsOneWidget);
        expect(tile('pb'), findsNothing);
      });

      testWidgets('date filter: Today hides yesterday', (
        WidgetTester tester,
      ) async {
        await pumpActivityApp(tester, width: width, seed: seedMixed);
        await openActivity(tester);
        await tester.tap(
          find.byKey(const ValueKey<String>('activity_date_filter')),
        );
        await settle(tester);
        await tester.tap(
          find.byKey(const ValueKey<String>('activity_date_today')),
        );
        await settle(tester);
        expect(
          find.byKey(const ValueKey<String>('activity_tile_p1')),
          findsOne,
        );
        expect(
          find.byKey(const ValueKey<String>('activity_tile_e1')),
          findsNothing,
        );
      });

      testWidgets('30 per page, "Load older", then the end note', (
        WidgetTester tester,
      ) async {
        await pumpActivityApp(
          tester,
          width: width,
          seed: (db) async {
            for (var i = 0; i < 35; i++) {
              await seedActivity(
                db,
                'n${i.toString().padLeft(2, '0')}',
                occurredAt: istTs(21, 9, 59 - i),
              );
            }
          },
        );
        await openActivity(tester);
        final c = appContainer(tester);
        expect(c.read(activityFeedProvider).value!.count, 30);
        final older = find.byKey(const ValueKey<String>('activity_load_older'));
        final list = find
            .descendant(
              of: find.byKey(const ValueKey<String>('activity_list')),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(older, 300, scrollable: list);
        await tester.tap(older);
        await settle(tester);
        expect(c.read(activityFeedProvider).value!.count, 35);
        final end = find.byKey(const ValueKey<String>('activity_end_note'));
        await tester.scrollUntilVisible(end, 300, scrollable: list);
        expect(end, findsOneWidget);
        expect(older, findsNothing);
        expect(find.textContaining('recorded from 21 Nov 2026'), findsOne);
      });

      testWidgets('survives 1.3x text scale', (WidgetTester tester) async {
        await pumpActivityApp(
          tester,
          width: width,
          textScale: 1.3,
          seed: seedMixed,
        );
        await openActivity(tester);
        await tester.tap(
          find.byKey(const ValueKey<String>('activity_tile_e1')),
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('badge shows 99+ and honours lastSeenActivityAt', (
    WidgetTester tester,
  ) async {
    final h = await pumpActivityApp(
      tester,
      seed: (db) async {
        for (var i = 0; i < 105; i++) {
          await seedActivity(db, 'm$i', occurredAt: istTs(21, 9, i % 60));
        }
      },
    );
    expect(badgeText(tester), '99+');
    await tester.runAsync(
      () => h.db.doc('user_settings/$kAshaUid').set(<String, Object?>{
        'lastSeenActivityAt': <String, Object?>{'a': istTs(21, 9, 30)},
      }, SetOptions(merge: true)),
    );
    await settle(tester);
    // Recorded 09:31–09:59 (minutes 31..59, plus the 60–104 repeats).
    final expected = <int>[
      for (var i = 0; i < 105; i++) i % 60,
    ].where((int m) => m > 30).length;
    expect(badgeText(tester), '$expected');
  });
}
