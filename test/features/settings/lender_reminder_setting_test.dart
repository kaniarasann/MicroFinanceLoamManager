import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'settings_test_support.dart';

// Task 12 (D-5): the lender reminder toggle is shown to owners with a
// Vault only.

Finder _key(String k) => find.byKey(ValueKey<String>(k));

void main() {
  testWidgets('owner without a Vault: no lender reminder toggle', (
    WidgetTester tester,
  ) async {
    await pumpSettingsApp(tester);
    expect(_key('notif_overdue'), findsOneWidget);
    expect(_key('notif_lender'), findsNothing);
  });

  for (final (double width, double scale) in <(double, double)>[
    (360, 1.3),
    (1024, 1.3),
  ]) {
    testWidgets('owner with a Vault: the toggle shows (on by default) and '
        'writes user_settings.notifications @${width.toInt()} ×$scale', (
      WidgetTester tester,
    ) async {
      final h = await pumpSettingsApp(
        tester,
        width: width,
        textScale: scale,
        vaultEnabled: true,
      );
      await tester.ensureVisible(_key('notif_lender'));
      await tester.pump();
      expect(find.text('Lender interest reminders'), findsOneWidget);
      expect(find.textContaining('Lenders are never messaged'), findsOneWidget);
      expect(find.textContaining('SMS'), findsNothing);
      Switch sw() => tester.widget<Switch>(
        find.descendant(
          of: _key('notif_lender'),
          matching: find.byType(Switch),
        ),
      );
      expect(sw().value, isTrue);
      expect(tester.takeException(), isNull);

      await tapSetting(tester, 'notif_lender');
      final doc = await tester.runAsync(
        () => h.db.doc('user_settings/${kAsha.uid}').get(),
      );
      final n = doc!.data()!['notifications'] as Map<String, dynamic>;
      expect(n['lenderReminderEnabled'], isFalse);
      expect(n['digestEnabled'], isTrue);
      expect(sw().value, isFalse);
    });
  }

  testWidgets('a collector never sees the lender reminder toggle', (
    WidgetTester tester,
  ) async {
    await pumpSettingsApp(
      tester,
      role: 'collector',
      owners: const <String>['uid-owner'],
      otherMembers: const <String>['uid-owner'],
      vaultEnabled: true,
    );
    expect(_key('notif_overdue'), findsOneWidget);
    expect(_key('notif_lender'), findsNothing);
  });
}
