import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/app.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/domain/models/enums.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_home_screen.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_set_up_screen.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_settings_screen.dart';

import '../settings/settings_test_support.dart';

Finder _key(String k) => find.byKey(ValueKey<String>(k));

String _path(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(App)),
).read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;

void _go(WidgetTester tester, String location) => ProviderScope.containerOf(
  tester.element(find.byType(App)),
).read(appRouterProvider).go(location);

void main() {
  group('vaultRedirect (A-1)', () {
    test('only an owner stays on a Vault route', () {
      expect(vaultRedirect(Role.owner), isNull);
      expect(vaultRedirect(Role.collector), AppRoutes.home);
      expect(vaultRedirect(null), AppRoutes.home);
    });

    test('Vault routes are inside the company shell and are never '
        'notification targets', () {
      expect(AppRoutes.vault, '/vault');
      expect(AppRoutes.vaultSetup, '/vault/setup');
      expect(AppRoutes.vaultSettings, '/vault/settings');
      for (final p in <String>[
        AppRoutes.vault,
        AppRoutes.vaultSetup,
        AppRoutes.vaultSettings,
      ]) {
        expect(AppRoutes.inCompanyShell(p), isTrue, reason: p);
        expect(AppRoutes.isNotificationTarget(p), isFalse, reason: p);
      }
      expect(AppRoutes.inCompanyShell('/vaults'), isFalse);
    });
  });

  group('in the app', () {
    testWidgets('an owner: the dashboard entry and the More hub row open '
        'the Vault, which offers set-up', (WidgetTester tester) async {
      await pumpSettingsApp(tester, openSettings: false);
      // The Vault card lives in Today › Business overview (closed on
      // compact).
      await tester.ensureVisible(find.text('Business overview'));
      await tester.tap(find.text('Business overview'));
      await settle(tester);
      expect(_key('vault_card_set_up'), findsOneWidget);
      expect(find.text('Set up Vault'), findsWidgets);

      await tester.tap(find.text('More').last);
      await settle(tester);
      expect(_key('more_vault'), findsOneWidget);
      await tapSetting(tester, 'more_vault');
      expect(find.byType(VaultHomeScreen), findsOneWidget);
      expect(_key('vault_set_up_prompt'), findsOneWidget);
      await tester.tap(_key('vault_set_up'));
      await settle(tester);
      expect(find.byType(VaultSetUpScreen), findsOneWidget);
    });

    for (final width in <double>[400, 1024]) {
      testWidgets('a collector at ${width.toInt()}dp: no dashboard entry, '
          'no More or Settings tile, and Vault deep links go home', (
        WidgetTester tester,
      ) async {
        await pumpSettingsApp(
          tester,
          role: 'collector',
          width: width,
          openSettings: false,
        );
        expect(_key('vault_card_set_up'), findsNothing);
        expect(_key('vault_card'), findsNothing);
        await tester.tap(find.text('More').last);
        await settle(tester);
        expect(_key('more_vault'), findsNothing);
        await openAppSettings(tester);
        expect(_key('settings_vault'), findsNothing);
        for (final location in <String>[
          AppRoutes.vault,
          AppRoutes.vaultSetup,
          AppRoutes.vaultSettings,
        ]) {
          _go(tester, location);
          await settle(tester);
          expect(find.byType(VaultHomeScreen), findsNothing);
          expect(find.byType(VaultSetUpScreen), findsNothing);
          expect(find.byType(VaultSettingsScreen), findsNothing);
          expect(_path(tester), AppRoutes.home);
        }
      });
    }
  });
}
