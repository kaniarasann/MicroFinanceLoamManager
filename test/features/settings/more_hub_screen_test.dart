import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/app.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/core/widgets/adaptive_scaffold.dart';
import 'package:nordic_ledger/features/activity/application/activity_providers.dart';
import 'package:nordic_ledger/features/activity/presentation/screens/activity_screen.dart';
import 'package:nordic_ledger/features/auth/application/session_controller.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/company/presentation/members_screen.dart';
import 'package:nordic_ledger/features/company/presentation/widgets/company_switcher_sheet.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/home_screen.dart';
import 'package:nordic_ledger/features/onboarding/presentation/screens/join_company_screen.dart';
import 'package:nordic_ledger/features/onboarding/presentation/screens/register_company_screen.dart';
import 'package:nordic_ledger/features/reports/presentation/screens/reports_screen.dart';
import 'package:nordic_ledger/features/settings/presentation/screens/change_mpin_screen.dart';
import 'package:nordic_ledger/features/settings/presentation/screens/delete_account_screen.dart';
import 'package:nordic_ledger/features/settings/presentation/screens/legal_screen.dart';
import 'package:nordic_ledger/features/settings/presentation/screens/more_hub_screen.dart';
import 'package:nordic_ledger/features/settings/presentation/screens/settings_screen.dart';
import 'package:nordic_ledger/features/vault/application/vault_providers.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_home_screen.dart';

import 'settings_test_support.dart';

Finder key(String k) => find.byKey(ValueKey<String>(k));

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(App)));

void _go(WidgetTester tester, String location) =>
    _container(tester).read(appRouterProvider).go(location);

/// Pumps the app as [role] and opens the More tab.
Future<AuthHarness> pumpMore(
  WidgetTester tester, {
  String role = 'owner',
  double width = 400,
  double height = 1400,
  double textScale = 1,
  bool vaultEnabled = false,
}) async {
  final h = await pumpSettingsApp(
    tester,
    role: role,
    width: width,
    height: height,
    textScale: textScale,
    vaultEnabled: vaultEnabled,
    openSettings: false,
  );
  await tester.tap(find.text('More').last);
  await settle(tester);
  expect(find.byType(MoreHubScreen), findsOneWidget);
  return h;
}

/// Index of the shell's selected destination (bar or rail).
int _selected(WidgetTester tester) {
  final bar = find.byType(NavigationBar);
  if (bar.evaluate().isNotEmpty) {
    return tester.widget<NavigationBar>(bar).selectedIndex;
  }
  return tester
      .widget<NavigationRail>(find.byType(NavigationRail))
      .selectedIndex!;
}

const List<String> _business = <String>[
  'more_vault',
  'more_reports',
  'more_activity',
];

const List<String> _everyone = <String>[
  'settings_profile',
  'more_sync',
  'more_members',
  'more_switch_company',
  'more_notifications',
  'more_app_settings',
  'more_change_mpin',
  'more_legal',
  'more_sign_out',
  'more_delete_account',
];

void main() {
  group('shell', () {
    test('destinations are Today · Calendar · Borrowers · More', () {
      expect(
        HomeScreen.destinations.map((AdaptiveDestination d) => d.label),
        <String>['Today', 'Calendar', 'Borrowers', 'More'],
      );
    });

    test('tab=more and the tab=settings alias select More', () {
      expect(HomeScreen.indexForTab('more'), HomeScreen.moreIndex);
      expect(HomeScreen.indexForTab('settings'), HomeScreen.moreIndex);
      expect(HomeScreen.indexForTab('dashboard'), HomeScreen.dashboardIndex);
      expect(HomeScreen.indexForTab('today'), HomeScreen.dashboardIndex);
      expect(HomeScreen.indexForTab('nope'), isNull);
      expect(AppRoutes.more, '/home?tab=more');
      expect(AppRoutes.settings, '/home?tab=settings');
    });

    test('/settings/app is in the company shell, guarded like Members', () {
      expect(AppRoutes.inCompanyShell(AppRoutes.appSettings), isTrue);
      expect(
        AppRoutes.appSettingsAt(SettingsScreen.notificationsSection),
        '/settings/app?section=notifications',
      );
      for (final path in <String>[AppRoutes.appSettings, AppRoutes.members]) {
        final uri = Uri.parse(path);
        expect(
          appRedirect(
            stage: AuthStage.unlocked,
            company: CompanyGate.ready,
            uri: uri,
          ),
          isNull,
        );
        expect(
          appRedirect(
            stage: AuthStage.unlocked,
            company: CompanyGate.none,
            uri: uri,
          ),
          AppRoutes.onboardingRegister,
        );
        expect(
          appRedirect(
            stage: AuthStage.locked,
            company: CompanyGate.ready,
            uri: uri,
          ),
          AppRoutes.mpin,
        );
      }
      // Notifications still never open the More hub or App settings.
      expect(AppRoutes.isNotificationTarget(AppRoutes.settings), isFalse);
      expect(AppRoutes.isNotificationTarget(AppRoutes.more), isFalse);
      expect(AppRoutes.isNotificationTarget(AppRoutes.appSettings), isFalse);
      expect(AppRoutes.isNotificationTarget(AppRoutes.dueToday), isTrue);
    });

    testWidgets('deep links: tab=settings and tab=more land on More; '
        '/settings/app renders SettingsScreen', (WidgetTester tester) async {
      await pumpSettingsApp(tester, openSettings: false);
      expect(find.byType(DashboardScreen), findsOneWidget);

      _go(tester, AppRoutes.settings);
      await settle(tester);
      expect(find.byType(MoreHubScreen), findsOneWidget);
      expect(_selected(tester), HomeScreen.moreIndex);

      _go(tester, AppRoutes.homeTab('dashboard'));
      await settle(tester);
      expect(find.byType(DashboardScreen), findsOneWidget);
      _go(tester, AppRoutes.more);
      await settle(tester);
      expect(find.byType(MoreHubScreen), findsOneWidget);
      expect(_selected(tester), HomeScreen.moreIndex);

      _go(tester, AppRoutes.appSettings);
      await settle(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('App settings'), findsOneWidget);
    });

    testWidgets('a collector deep-linked to /settings/app stays there', (
      WidgetTester tester,
    ) async {
      await pumpSettingsApp(tester, role: 'collector', openSettings: false);
      _go(tester, AppRoutes.appSettings);
      await settle(tester);
      expect(find.byType(SettingsScreen), findsOneWidget);
    });
  });

  group('roles', () {
    testWidgets('an owner sees Business: Vault, Reports, Activity', (
      WidgetTester tester,
    ) async {
      await pumpMore(tester);
      expect(find.text('Business'), findsOneWidget);
      for (final k in <String>[..._business, ..._everyone]) {
        expect(key(k), findsOneWidget, reason: k);
      }
      expect(key('more_company_settings'), findsOneWidget);
      expect(find.text('Members & invites'), findsOneWidget);
      expect(find.text('Set up Vault'), findsOneWidget);
      // Stitch: the current company sits at the row's end.
      expect(
        find.descendant(
          of: key('more_switch_company'),
          matching: find.text('A Co'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('an owner with a Vault sees "Vault"', (
      WidgetTester tester,
    ) async {
      await pumpMore(tester, vaultEnabled: true);
      expect(
        find.descendant(of: key('more_vault'), matching: find.text('Vault')),
        findsOneWidget,
      );
    });

    testWidgets('a collector: no Business, read-only Members, no Company '
        'settings, and no owner-only provider attached', (
      WidgetTester tester,
    ) async {
      await pumpMore(tester, role: 'collector');
      expect(find.text('Business'), findsNothing);
      for (final k in _business) {
        expect(key(k), findsNothing, reason: k);
      }
      expect(key('more_company_settings'), findsNothing);
      for (final k in _everyone) {
        expect(key(k), findsOneWidget, reason: k);
      }
      expect(find.text('Members'), findsOneWidget);
      expect(find.text('View only'), findsOneWidget);
      expect(find.text('Members & invites'), findsNothing);

      final c = _container(tester);
      expect(c.read(vaultReadableProvider), isFalse);
      expect(c.exists(vaultSettingsProvider), isFalse);
      expect(c.exists(vaultEntriesProvider), isFalse);
      expect(c.exists(unreadActivityEntriesProvider), isFalse);

      // Join and Register stay reachable through Switch company.
      await tapSetting(tester, 'more_switch_company');
      expect(find.byType(CompanySwitcherSheet), findsOneWidget);
      expect(find.text('Join another company'), findsOneWidget);
      expect(find.text('Register a new company'), findsOneWidget);
    });
  });

  group('every row opens the right place', () {
    final pushes = <(String, Type)>[
      ('more_vault', VaultHomeScreen),
      ('more_reports', ReportsScreen),
      ('more_activity', ActivityScreen),
      ('more_members', MembersScreen),
      ('more_app_settings', SettingsScreen),
      ('more_change_mpin', ChangeMpinScreen),
      ('more_delete_account', DeleteAccountScreen),
    ];
    for (final (String row, Type type) in pushes) {
      testWidgets('$row → $type', (WidgetTester tester) async {
        await pumpMore(tester);
        await tapSetting(tester, row);
        expect(find.byType(type), findsOneWidget);
        expect(find.byType(BackButton), findsOneWidget);
      });
    }

    for (final (String row, String section) in <(String, String)>[
      ('more_notifications', SettingsScreen.notificationsSection),
      ('more_sync', SettingsScreen.syncSection),
    ]) {
      testWidgets('$row → /settings/app at $section', (
        WidgetTester tester,
      ) async {
        await pumpMore(tester, height: 700);
        await tapSetting(tester, row);
        final s = tester.widget<SettingsScreen>(find.byType(SettingsScreen));
        expect(s.section, section);
        if (section == SettingsScreen.notificationsSection) {
          final scroll = tester.state<ScrollableState>(
            find
                .descendant(
                  of: key('settings'),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          expect(scroll.position.pixels, greaterThan(0));
          expect(key('notif_digest').hitTestable(), findsOneWidget);
        }
      });
    }

    testWidgets('Company settings sheet: rename, join, register', (
      WidgetTester tester,
    ) async {
      await pumpMore(tester);
      await tapSetting(tester, 'more_company_settings');
      expect(key('more_company_sheet'), findsOneWidget);
      await tester.tap(key('more_company_rename'));
      await settle(tester);
      expect(find.text('Cancel'), findsWidgets);
      await tester.tap(find.text('Cancel').last);
      await settle(tester);

      await tapSetting(tester, 'more_company_settings');
      await tester.tap(key('more_company_join'));
      await settle(tester);
      expect(find.byType(JoinCompanyScreen), findsOneWidget);
      await tester.pageBack();
      await settle(tester);

      await tapSetting(tester, 'more_company_settings');
      await tester.tap(key('more_company_register'));
      await settle(tester);
      expect(find.byType(RegisterCompanyScreen), findsOneWidget);
    });

    testWidgets('Switch company opens the switcher', (
      WidgetTester tester,
    ) async {
      await pumpMore(tester);
      await tapSetting(tester, 'more_switch_company');
      expect(find.byType(CompanySwitcherSheet), findsOneWidget);
    });

    testWidgets('Legal sheet: privacy, terms and the version', (
      WidgetTester tester,
    ) async {
      await pumpMore(tester);
      await tapSetting(tester, 'more_legal');
      expect(key('more_legal_sheet'), findsOneWidget);
      expect(key('more_version'), findsOneWidget);
      await tester.tap(key('more_privacy'));
      await settle(tester);
      expect(find.byType(LegalScreen), findsOneWidget);
      await tester.pageBack();
      await settle(tester);
      await tapSetting(tester, 'more_legal');
      await tester.tap(key('more_terms'));
      await settle(tester);
      expect(find.byType(LegalScreen), findsOneWidget);
    });

    testWidgets('Sign out asks first, then signs out', (
      WidgetTester tester,
    ) async {
      final h = await pumpMore(tester);
      await tapSetting(tester, 'more_sign_out');
      expect(key('sign_out_dialog'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(h.repo.signOutCalls, 0);
      await tapSetting(tester, 'more_sign_out');
      await tester.tap(key('sign_out_confirm'));
      await settle(tester);
      expect(h.repo.signOutCalls, 1);
    });
  });

  group('layout', () {
    // E2E 21 Dec 2026: the rows' icon badges touched the card border, and the
    // Switch company chevron sat left of the others.
    for (final width in <double>[360, 1280]) {
      testWidgets('rows are inset 16dp; chevrons line up @${width.toInt()}', (
        WidgetTester tester,
      ) async {
        await pumpMore(tester, width: width, height: 1600);
        Finder chevron(String row) => find.descendant(
          of: key(row),
          matching: find.byIcon(Icons.chevron_right),
        );
        final right = tester.getTopRight(chevron('more_reports')).dx;
        expect(tester.getTopRight(chevron('more_switch_company')).dx, right);
        expect(tester.getTopRight(chevron('more_members')).dx, right);
        // 16dp between the row's edges and its chevron / icon badge.
        final row = tester.getRect(key('more_reports'));
        expect(row.right - right, 16);
        final badge = find.descendant(
          of: key('more_reports'),
          matching: find.byIcon(Icons.bar_chart),
        );
        expect(tester.getCenter(badge).dx - row.left, 16 + 20);
      });
    }

    for (final role in <String>['owner', 'collector']) {
      for (final (double width, double scale) in <(double, double)>[
        (360, 1),
        (1280, 1),
        (360, 1.3),
        (1280, 1.3),
      ]) {
        testWidgets('$role @${width.toInt()} ×$scale: no overflow', (
          WidgetTester tester,
        ) async {
          await pumpMore(
            tester,
            role: role,
            width: width,
            height: 800,
            textScale: scale,
          );
          final scroll = tester.state<ScrollableState>(
            find
                .descendant(
                  of: key('more_hub'),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          scroll.position.jumpTo(scroll.position.maxScrollExtent);
          await tester.pump();
          expect(key('more_delete_account'), findsOneWidget);
          expect(tester.takeException(), isNull);
          // Rows are at least 48dp tall (touch targets).
          expect(
            tester.getSize(key('more_delete_account')).height,
            greaterThanOrEqualTo(48),
          );
          if (width >= 840) {
            expect(
              tester.getSize(key('more_delete_account')).width,
              lessThanOrEqualTo(840),
            );
          }
        });
      }
    }
  });
}
