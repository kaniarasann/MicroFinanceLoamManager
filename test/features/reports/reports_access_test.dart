import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/app.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/domain/models/enums.dart';
import 'package:nordic_ledger/features/reports/presentation/screens/reports_screen.dart';

import '../settings/settings_test_support.dart';

void main() {
  group('reportsRedirect', () {
    test('only an owner stays on /reports', () {
      expect(reportsRedirect(Role.owner), isNull);
      expect(reportsRedirect(Role.collector), AppRoutes.home);
      expect(reportsRedirect(null), AppRoutes.home);
    });

    test('/reports is inside the company shell', () {
      expect(AppRoutes.inCompanyShell(AppRoutes.reports), isTrue);
      expect(AppRoutes.isNotificationTarget(AppRoutes.reports), isFalse);
    });
  });

  group('in the app', () {
    testWidgets('an owner opens Reports from Settings', (
      WidgetTester tester,
    ) async {
      await pumpSettingsApp(tester);
      expect(
        find.byKey(const ValueKey<String>('settings_reports')),
        findsOneWidget,
      );
      await tapSetting(tester, 'settings_reports');
      expect(find.byType(ReportsScreen), findsOneWidget);
      expect(find.text('Date range'), findsOneWidget);
    });

    testWidgets('a collector has no Reports tile and /reports goes home', (
      WidgetTester tester,
    ) async {
      await pumpSettingsApp(tester, role: 'collector');
      expect(
        find.byKey(const ValueKey<String>('settings_reports')),
        findsNothing,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      container.read(appRouterProvider).go(AppRoutes.reports);
      await settle(tester);
      expect(find.byType(ReportsScreen), findsNothing);
      expect(
        container
            .read(appRouterProvider)
            .routerDelegate
            .currentConfiguration
            .uri
            .path,
        AppRoutes.home,
      );
    });
  });
}
