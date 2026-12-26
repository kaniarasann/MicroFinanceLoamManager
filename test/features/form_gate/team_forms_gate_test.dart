// Sprint 1 Task 1 (A-1 … A-4): "error visible ⇔ save blocked" on the
// Form-based forms: add / edit borrower, invite, register company and the
// company name dialog.
//
// Add borrower is the A-1 repro here: its "number already used by …"
// warning was derived from the live borrowers list with no self id, so
// once the new borrower landed in the local cache (before the server ack)
// the form flagged its own number in red while saving. FormGate now
// freezes the list while saving, and the form passes the new borrower's
// pre-generated id as its self id.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';

import '../borrowers/borrower_test_support.dart';
import '../borrowers/borrowers_screen_test.dart' as bs;
import '../company/members_screen_test.dart' as members;
import '../onboarding/onboarding_screens_test.dart' as onboarding;
import '../settings/settings_test_support.dart' as settings;
import 'form_gate_support.dart';

Key _k(String v) => ValueKey<String>(v);

Future<int> _count(WidgetTester t, FirebaseFirestore db, String path) async {
  final s = await t.runAsync(() => db.collection(path).get());
  return s!.docs.length;
}

void main() {
  group('add borrower', () {
    Future<SlowAckFirestore> open(WidgetTester t) async {
      final db = SlowAckFirestore();
      await bs.pumpBorrowers(t, width: 400, seed: listFixture(), firestore: db);
      await t.tap(find.byKey(_k('borrowers_add')));
      await t.pumpAndSettle();
      return db;
    }

    testWidgets('blocked: bad phone, Save writes nothing', (
      WidgetTester t,
    ) async {
      final db = await open(t);
      final before = await _count(t, db, 'companies/$kCid/borrowers');
      await t.enterText(find.byKey(_k('borrower_name')), 'Kamala Devi');
      await t.enterText(find.byKey(_k('borrower_phone')), '12345');
      // The first press reveals the error; the next one must still write
      // nothing.
      await tapSave(t, 'borrower_save');
      await expectBlocked(t, db, 'borrower_save');
      expect(await _count(t, db, 'companies/$kCid/borrowers'), before);
    });

    testWidgets('blocked: a number another borrower uses', (
      WidgetTester t,
    ) async {
      final db = await open(t);
      await t.enterText(find.byKey(_k('borrower_name')), 'Kamala Devi');
      await t.enterText(find.byKey(_k('borrower_phone')), '9900112233');
      await t.pump();
      expect(find.byKey(_k('borrower_phone_duplicate')), findsOneWidget);
      await expectBlocked(t, db, 'borrower_save');
    });
  });

  group('add borrower (A-1 repro)', () {
    testWidgets('clean save: no "already used" warning while saving', (
      WidgetTester t,
    ) async {
      final db = SlowAckFirestore();
      await bs.pumpBorrowers(t, width: 400, seed: listFixture(), firestore: db);
      await t.tap(find.byKey(_k('borrowers_add')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(_k('borrower_name')), 'Kamala Devi');
      await t.enterText(find.byKey(_k('borrower_phone')), '9876543210');
      await t.pump();
      // Before FormGate: key:borrower_phone_duplicate ("… already used by Kamala
      // Devi") is painted while the save is in flight.
      await expectCleanSave(t, db, 'borrower_save');
    });
  });

  group('edit borrower', () {
    testWidgets('clean save: keeps its own number, no red error', (
      WidgetTester t,
    ) async {
      final db = SlowAckFirestore();
      await bs.pumpBorrowers(
        t,
        width: 1200,
        seed: listFixture(),
        firestore: db,
      );
      await t.tap(find.byKey(_k('borrower_row_b1')));
      await pumpFramesFor(t);
      await t.tap(find.byKey(_k('borrower_menu')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(_k('borrower_edit')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(_k('borrower_locality')), 'Adyar');
      await t.pump();
      await expectCleanSave(t, db, 'borrower_save');
    });

    testWidgets('blocked: name cleared', (WidgetTester t) async {
      final db = SlowAckFirestore();
      await bs.pumpBorrowers(
        t,
        width: 1200,
        seed: listFixture(),
        firestore: db,
      );
      await t.tap(find.byKey(_k('borrower_row_b1')));
      await pumpFramesFor(t);
      await t.tap(find.byKey(_k('borrower_menu')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(_k('borrower_edit')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(_k('borrower_name')), '');
      await tapSave(t, 'borrower_save');
      await expectBlocked(t, db, 'borrower_save');
    });
  });

  group('invite', () {
    testWidgets('blocked: bad phone, nothing created or sent', (
      WidgetTester t,
    ) async {
      final (h, log) = await members.pumpMembers(t, width: 400);
      await t.enterText(find.byKey(_k('invite_name')), 'Arun');
      await t.enterText(find.byKey(_k('invite_phone')), '12345');
      await tapSave(t, 'invite_send_whatsapp');
      await expectBlocked(t, h.db, 'invite_send_whatsapp', cid: 'a');
      final all = await t.runAsync(() => h.db.collection('invites').get());
      expect(all!.docs, hasLength(1)); // only the seeded one
      expect(log.launched, isEmpty);
    });

    testWidgets('clean: a valid invite is created with no red error', (
      WidgetTester t,
    ) async {
      final (h, log) = await members.pumpMembers(t, width: 400);
      await t.enterText(find.byKey(_k('invite_name')), 'Arun');
      await t.enterText(find.byKey(_k('invite_phone')), '98450 12899');
      await t.pump();
      expect(visibleFieldErrors(t), isEmpty);
      await tapSave(t, 'invite_send_whatsapp');
      final painted = await errorsPaintedWhilePumping(t, frames: 10);
      expect(painted, isEmpty);
      final all = await t.runAsync(() => h.db.collection('invites').get());
      expect(all!.docs, hasLength(2));
      expect(log.launched, hasLength(1));
    });
  });

  group('register company', () {
    Future<void> fill(WidgetTester t, {required String mobile}) async {
      await t.enterText(find.byKey(_k('register_name')), 'Sri Lakshmi Finance');
      await t.enterText(find.byKey(_k('register_mobile')), mobile);
      await t.pump();
    }

    testWidgets('blocked: bad mobile, no company created', (
      WidgetTester t,
    ) async {
      final h = await onboarding.pumpOnboarding(
        t,
        initial: AppRoutes.onboardingRegister,
        width: 400,
      );
      await fill(t, mobile: '12345');
      await tapSave(t, 'register_submit');
      expect(visibleFieldErrors(t), isNotEmpty);
      await tapSave(t, 'register_submit');
      await errorsPaintedWhilePumping(t, frames: 5);
      final companies = await t.runAsync(
        () => h.db.collection('companies').get(),
      );
      expect(companies!.docs, isEmpty);
      expect(visibleFieldErrors(t), isNotEmpty);
    });

    testWidgets('clean: one company, no red error, goes home', (
      WidgetTester t,
    ) async {
      final h = await onboarding.pumpOnboarding(
        t,
        initial: AppRoutes.onboardingRegister,
        width: 400,
      );
      await fill(t, mobile: '9845012890');
      expect(visibleFieldErrors(t), isEmpty);
      await tapSave(t, 'register_submit');
      final painted = await errorsPaintedWhilePumping(t, frames: 10);
      await t.pumpAndSettle();
      expect(painted, isEmpty);
      expect(find.text('HOME'), findsOneWidget);
      final companies = await t.runAsync(
        () => h.db.collection('companies').get(),
      );
      expect(companies!.docs, hasLength(1));
    });
  });

  group('company name dialog', () {
    testWidgets('blocked: 1 character, nothing renamed', (
      WidgetTester t,
    ) async {
      final h = await settings.pumpSettingsApp(t, openMore: true);
      await settings.tapCompanySetting(t, 'more_company_rename');
      await t.enterText(find.byKey(_k('company_name_field')), 'A');
      await t.pump();
      await tapSave(t, 'company_name_save');
      await settings.settle(t);
      await expectBlocked(t, h.db, 'company_name_save', cid: 'a');
      final c = await t.runAsync(() => h.db.doc('companies/a').get());
      expect(c!.data()!['name'], 'A Co');
    });

    testWidgets('clean: renamed once, no red error while saving', (
      WidgetTester t,
    ) async {
      final h = await settings.pumpSettingsApp(t, openMore: true);
      await settings.tapCompanySetting(t, 'more_company_rename');
      await t.enterText(
        find.byKey(_k('company_name_field')),
        'Sri Lakshmi Finance',
      );
      await t.pump();
      expect(visibleFieldErrors(t), isEmpty);
      await tapSave(t, 'company_name_save');
      final painted = await errorsPaintedWhilePumping(t, frames: 10);
      expect(painted, isEmpty);
      final activity = await t.runAsync(
        () => h.db.collection('companies/a/activity').get(),
      );
      expect(activity!.docs, hasLength(1));
    });
  });
}

Future<void> pumpFramesFor(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}
