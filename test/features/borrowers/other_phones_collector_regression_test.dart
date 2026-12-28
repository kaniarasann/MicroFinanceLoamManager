// Full-regression tester (2026-12-17): a collector sees a borrower's extra
// numbers (and can pick one to call) but has no edit entry point.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/presentation/screens/borrower_profile_screen.dart';
import 'package:nordic_ledger/features/borrowers/presentation/screens/borrowers_screen.dart';

import 'borrower_test_support.dart';
import 'profile_test_helpers.dart';

Key k(String v) => ValueKey<String>(v);

void main() {
  for (final width in <double>[400, 1024]) {
    testWidgets('collector: extra numbers shown, Call picks one, no edit '
        'menu @${width.toInt()}', (WidgetTester tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 2400);
      addTearDown(tester.view.reset);
      final db = FakeFirebaseFirestore();
      final launches = LaunchLog();
      final seed = listFixture();
      seed.borrowers[0] = seed.borrowers[0].copyWith(
        otherPhones: const <BorrowerPhone>[
          BorrowerPhone(e164: '+919900112244', label: 'Shop'),
        ],
      );
      await tester.runAsync(() => seed.writeTo(db));
      final router = GoRouter(
        routes: <RouteBase>[
          GoRoute(
            path: '/',
            builder: (BuildContext c, GoRouterState s) =>
                const Scaffold(body: BorrowersScreen()),
          ),
          GoRoute(
            path: '/borrowers/:id',
            builder: (BuildContext c, GoRouterState s) =>
                BorrowerProfileScreen(borrowerId: s.pathParameters['id']!),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: borrowerOverrides(
            db,
            role: Role.collector,
            launches: launches,
          ),
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.tap(find.byKey(k('borrower_row_b1')));
      await tester.pumpAndSettle();

      await openProfileTab(tester, 'Details');
      expect(find.text('+91 99001 12244 · Shop'), findsOneWidget);
      // The ⋮ menu has no Edit borrower for a collector.
      await openProfileMenu(tester);
      expect(find.byKey(k('borrower_edit')), findsNothing);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await tapProfileAction(tester, 'borrower_call');
      await tester.pumpAndSettle();
      expect(find.byKey(k('number_picker')), findsOneWidget);
      await tester.tap(find.byKey(k('number_pick_1')));
      await tester.pumpAndSettle();
      expect(launches.launched.single.toString(), 'tel:+919900112244');
      expect(tester.takeException(), isNull);
    });
  }
}
