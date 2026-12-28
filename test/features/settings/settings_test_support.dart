import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/app.dart';
import 'package:nordic_ledger/features/settings/presentation/screens/settings_screen.dart';

import '../auth/auth_fakes.dart';
import '../onboarding/onboarding_test_support.dart';

export '../auth/auth_fakes.dart';

/// Signs Asha in (MPIN 2468) as [role] of "A Co" (`a`), optionally with a
/// co-owner and a collector, pumps the real app at [width] and unlocks.
/// [openSettings] then opens More › App settings; [openMore] (instead)
/// stops on the More hub. [vaultEnabled] marks
/// the company's Vault as set up (the company doc flag only).
Future<AuthHarness> pumpSettingsApp(
  WidgetTester tester, {
  double width = 400,
  double height = 1400,
  double textScale = 1,
  String role = 'owner',
  List<String> owners = const <String>[kAshaUid],
  List<String> otherMembers = const <String>[],
  bool biometricAvailable = false,
  bool openSettings = true,
  bool openMore = false,
  List<Override> extraOverrides = const <Override>[],
  bool withCompany = true,
  bool vaultEnabled = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final h = AuthHarness(
    signedIn: kAsha,
    biometricAvailable: biometricAvailable,
  );
  await tester.runAsync(() async {
    await h.mpin.setMpin(kAsha.uid, '2468');
    if (!withCompany) {
      await h.db.doc('users/${kAsha.uid}').set(<String, Object?>{
        'displayName': 'Asha Rao',
      });
      await h.db.doc('user_settings/${kAsha.uid}').set(<String, Object?>{
        'activeCompanyId': null,
      });
      return;
    }
    await OnboardingFixtures.company(
      h.db,
      cid: 'a',
      name: 'A Co',
      owners: owners,
    );
    if (vaultEnabled) {
      await h.db.doc('companies/a').update(<String, Object?>{
        'vaultEnabled': true,
      });
    }
    await OnboardingFixtures.membership(
      h.db,
      uid: kAsha.uid,
      cid: 'a',
      name: 'A Co',
      role: role,
    );
    for (final uid in otherMembers) {
      await OnboardingFixtures.membership(
        h.db,
        uid: uid,
        cid: 'a',
        name: 'A Co',
        role: owners.contains(uid) ? 'owner' : 'collector',
      );
    }
    await h.db.doc('users/${kAsha.uid}').set(<String, Object?>{
      'displayName': 'Asha Rao',
      'email': 'asha@example.com',
    });
    await h.db.doc('user_settings/${kAsha.uid}').set(<String, Object?>{
      'activeCompanyId': 'a',
      'schemaVersion': 1,
    });
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[...h.overrides, ...extraOverrides],
      child: const App(),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  for (final d in '2468'.split('')) {
    await tester.tap(find.byKey(ValueKey<String>('pin_key_$d')));
    await tester.pump();
  }
  await settle(tester);
  if (openMore) {
    await openMoreTab(tester);
  } else if (openSettings) {
    await openAppSettings(tester);
  }
  return h;
}

/// From the shell: the More tab, then its "App settings" row
/// (`/settings/app`, the old Settings tab content).
Future<void> openAppSettings(WidgetTester tester) async {
  await tester.tap(find.text('More').last);
  await settle(tester);
  final row = find.byKey(const ValueKey<String>('more_app_settings'));
  await tester.ensureVisible(row);
  await tester.pump();
  await tester.tap(row);
  await settle(tester);
}

/// From App settings: back to the shell, the Today tab, then App settings
/// again (re-reads anything read when the page opens).
Future<void> reopenAppSettings(WidgetTester tester) async {
  await tester.pageBack();
  await settle(tester);
  await tester.tap(find.text('Today').last);
  await settle(tester);
  await openAppSettings(tester);
}

const String kAshaUid = 'uid-asha';

Future<void> settle(WidgetTester tester, [int frames = 4]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Scrolls the Settings page until [key] is visible, then taps it.
Future<void> tapSetting(WidgetTester tester, String key) async {
  final f = find.byKey(ValueKey<String>(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

/// From the shell: the More tab (the hub of rows that replaced Settings).
Future<void> openMoreTab(WidgetTester tester) async {
  await tester.tap(find.text('More').last);
  await settle(tester);
}

/// More › Company settings (owner) › [row]: `more_company_rename`,
/// `more_company_join` or `more_company_register`.
Future<void> tapCompanySetting(WidgetTester tester, String row) async {
  await tapSetting(tester, 'more_company_settings');
  await tester.tap(find.byKey(ValueKey<String>(row)));
  await settle(tester);
}

/// Taps the More hub's [row], first leaving App settings (if it is open)
/// and switching to the More tab (if the row is not on screen).
Future<void> tapMoreRow(WidgetTester tester, String row) async {
  if (find.byType(SettingsScreen).evaluate().isNotEmpty) {
    await tester.pageBack();
    await settle(tester);
  }
  if (find.byKey(ValueKey<String>(row)).evaluate().isEmpty) {
    await openMoreTab(tester);
  }
  await tapSetting(tester, row);
}
