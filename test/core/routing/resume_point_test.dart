import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/app.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/core/routing/resume_point.dart';
import 'package:nordic_ledger/core/routing/resume_providers.dart';
import 'package:nordic_ledger/features/auth/application/session_controller.dart';
import 'package:nordic_ledger/features/auth/presentation/screens/mpin_unlock_screen.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/home_screen.dart';
import 'package:nordic_ledger/features/overdue/presentation/screens/overdue_screen.dart';

import '../../features/notifications/deep_link_test.dart'
    show pumpLocked, unlock;

Uri u(String s) => Uri.parse(s);

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(App)));

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Locks the session as the auto-lock does after a long background.
Future<void> autoLock(WidgetTester tester) async {
  containerOf(tester).read(sessionControllerProvider.notifier).lock();
  await settle(tester);
}

int selectedTab(WidgetTester tester) =>
    tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

void main() {
  group('resumePointFor', () {
    test('keeps a company screen with the stack pushed on it', () {
      expect(
        resumePointFor(
          companyId: 'a',
          base: u('/home'),
          pushed: <Uri>[u('/contracts/c1'), u('/contracts/c1/pay')],
          homeTab: 'borrowers',
        ),
        const ResumePoint(
          companyId: 'a',
          base: '/home?tab=borrowers',
          pushed: <String>['/contracts/c1', '/contracts/c1/pay'],
        ),
      );
    });

    test('the current tab replaces a stale ?tab= on /home', () {
      expect(
        resumePointFor(
          companyId: 'a',
          base: u('/home?tab=today'),
          homeTab: 'more',
        )?.base,
        '/home?tab=more',
      );
    });

    test('a base other than /home keeps its own query', () {
      expect(
        resumePointFor(
          companyId: 'a',
          base: u('/borrowers/b1?x=1'),
          homeTab: 'more',
        )?.base,
        '/borrowers/b1?x=1',
      );
    });

    test('nothing without a company or outside the company screens', () {
      expect(resumePointFor(companyId: null, base: u('/home')), isNull);
      expect(resumePointFor(companyId: '', base: u('/home')), isNull);
      for (final base in <String>[
        AppRoutes.mpin,
        AppRoutes.splash,
        AppRoutes.signIn,
        AppRoutes.onboardingJoin,
        AppRoutes.onboardingRegister,
      ]) {
        expect(
          resumePointFor(companyId: 'a', base: u(base)),
          isNull,
          reason: base,
        );
      }
    });

    test('the stack ends at the first non-company screen', () {
      expect(
        resumePointFor(
          companyId: 'a',
          base: u('/home'),
          pushed: <Uri>[
            u('/overdue'),
            u(AppRoutes.onboardingJoin),
            u('/contracts/c1'),
          ],
        )?.pushed,
        <String>['/overdue'],
      );
    });

    test('equality and hash cover every field', () {
      const a = ResumePoint(
        companyId: 'a',
        base: '/home',
        pushed: <String>['/x'],
      );
      const b = ResumePoint(
        companyId: 'a',
        base: '/home',
        pushed: <String>['/x'],
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.toString(), contains('/home'));
      expect(a == const ResumePoint(companyId: 'b', base: '/home'), isFalse);
    });
  });

  group('resumableIn', () {
    const p = ResumePoint(companyId: 'a', base: '/overdue');
    test('only in the company it was saved for', () {
      expect(resumableIn(p, 'a'), p);
      expect(resumableIn(p, 'b'), isNull);
      expect(resumableIn(p, null), isNull);
      expect(resumableIn(null, 'a'), isNull);
    });
  });

  group('appRedirect with resumeTo', () {
    String? go(String path, {String? resumeTo}) => appRedirect(
      stage: AuthStage.unlocked,
      company: CompanyGate.ready,
      uri: u(path),
      resumeTo: resumeTo,
    );

    test('the unlock goes to the saved screen instead of /home', () {
      expect(go(AppRoutes.mpin, resumeTo: '/overdue'), '/overdue');
      expect(go(AppRoutes.splash, resumeTo: '/overdue'), '/overdue');
      expect(go(AppRoutes.mpin), AppRoutes.home);
    });

    test('a company screen or onboarding stays put', () {
      expect(go('/home', resumeTo: '/overdue'), isNull);
      expect(go(AppRoutes.onboardingJoin, resumeTo: '/overdue'), isNull);
    });

    test('an unknown location still goes home', () {
      expect(go('/nowhere', resumeTo: '/overdue'), AppRoutes.home);
    });

    test('while locked the MPIN screen wins', () {
      expect(
        appRedirect(
          stage: AuthStage.locked,
          company: CompanyGate.ready,
          uri: u('/home'),
          resumeTo: '/overdue',
        ),
        AppRoutes.mpin,
      );
    });
  });

  group('unlock after an auto-lock', () {
    testWidgets('returns to the pushed screen, and Back to the tab under it', (
      WidgetTester tester,
    ) async {
      await pumpLocked(tester);
      await unlock(tester);
      await tester.tap(find.text('More'));
      await settle(tester);
      final router = containerOf(tester).read(appRouterProvider);
      // Not awaited: completes when the page pops.
      // ignore: unawaited_futures
      router.push<void>(AppRoutes.overdue);
      await settle(tester);
      expect(find.byType(OverdueScreen), findsOneWidget);

      await autoLock(tester);
      expect(find.byType(MpinUnlockScreen), findsOneWidget);
      expect(find.byType(OverdueScreen), findsNothing);

      await unlock(tester);
      expect(find.byType(OverdueScreen), findsOneWidget);
      expect(containerOf(tester).read(resumePointStoreProvider), isNull);

      await tester.pageBack();
      await settle(tester);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(selectedTab(tester), HomeScreen.moreIndex);
    });

    testWidgets('returns to the tab that was open', (
      WidgetTester tester,
    ) async {
      await pumpLocked(tester);
      await unlock(tester);
      await tester.tap(find.text('Calendar'));
      await settle(tester);

      await autoLock(tester);
      await unlock(tester);
      expect(selectedTab(tester), HomeScreen.calendarIndex);
    });

    testWidgets('a notification tapped while locked wins', (
      WidgetTester tester,
    ) async {
      final h = await pumpLocked(tester);
      await unlock(tester);
      await tester.tap(find.text('Calendar'));
      await settle(tester);

      await autoLock(tester);
      h.notifications.tap(AppRoutes.overdue);
      await settle(tester);
      await unlock(tester);
      await settle(tester);
      expect(find.byType(OverdueScreen), findsOneWidget);
      expect(containerOf(tester).read(resumePointStoreProvider), isNull);

      await tester.pageBack();
      await settle(tester);
      // The notification opens over Today, not over the saved Calendar.
      expect(selectedTab(tester), HomeScreen.dashboardIndex);
    });

    testWidgets('a cold start saves nothing: the unlock opens Today', (
      WidgetTester tester,
    ) async {
      await pumpLocked(tester);
      expect(containerOf(tester).read(resumePointStoreProvider), isNull);
      await unlock(tester);
      expect(selectedTab(tester), HomeScreen.dashboardIndex);
    });

    testWidgets('signing out drops the saved screen', (
      WidgetTester tester,
    ) async {
      await pumpLocked(tester);
      await unlock(tester);
      await tester.tap(find.text('Calendar'));
      await settle(tester);
      await autoLock(tester);
      final c = containerOf(tester);
      expect(c.read(resumePointStoreProvider)?.base, '/home?tab=calendar');

      await c.read(sessionControllerProvider.notifier).signOut();
      await settle(tester);
      expect(c.read(resumePointStoreProvider), isNull);
    });

    testWidgets('a point saved for another company is not restored', (
      WidgetTester tester,
    ) async {
      await pumpLocked(tester);
      await unlock(tester);
      await tester.tap(find.text('Calendar'));
      await settle(tester);
      await autoLock(tester);
      final c = containerOf(tester);
      // As if the company changed while locked.
      c
          .read(resumePointStoreProvider.notifier)
          .save(const ResumePoint(companyId: 'other', base: '/overdue'));
      await unlock(tester);
      expect(find.byType(OverdueScreen), findsNothing);
      expect(selectedTab(tester), HomeScreen.dashboardIndex);
      expect(c.read(resumePointStoreProvider), isNull);
      expect(GoRouter.of(tester.element(find.byType(HomeScreen))), isNotNull);
    });
  });
}
