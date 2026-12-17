import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:nordic_ledger/features/overdue/presentation/screens/overdue_screen.dart';

import 'dashboard_test_support.dart';

Key k(String v) => ValueKey<String>(v);

/// The aggregates fixture with b1 (Anita Sharma) holding two extra numbers.
LedgerSeed _withExtras() {
  final seed = aggregatesFixture();
  seed.borrowers[0] = seed.borrowers[0].copyWith(
    otherPhones: const <BorrowerPhone>[
      BorrowerPhone(e164: '+919900112244', label: 'Shop'),
      BorrowerPhone(e164: '+917012345670'),
    ],
  );
  return seed;
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(k(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in <double>[400, 1024]) {
    final w = width.toInt();

    testWidgets('Due today Call offers the borrower\'s numbers @$w', (
      WidgetTester tester,
    ) async {
      final launches = LaunchLog();
      await pumpLedgerScreen(
        tester,
        const DashboardScreen(),
        width: width,
        height: 2600,
        seed: _withExtras(),
        launches: launches,
      );
      await _tapKey(tester, 'due_call_c1_2');
      expect(find.byKey(k('number_picker')), findsOneWidget);
      // The main number is the one denormalised on the loan.
      expect(find.text('Main · +91 98123 45678'), findsOneWidget);
      expect(find.text('Shop · +91 99001 12244'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tapKey(tester, 'number_pick_1');
      expect(launches.launched.single.toString(), 'tel:+919900112244');
    });

    testWidgets('Overdue Call / WhatsApp offer the numbers @$w', (
      WidgetTester tester,
    ) async {
      final launches = LaunchLog();
      await pumpLedgerScreen(
        tester,
        const OverdueScreen(),
        width: width,
        height: 1600,
        seed: _withExtras(),
        launches: launches,
        wrapInScaffold: false,
      );
      if (find.byKey(k('overdue_call_c2')).evaluate().isEmpty) {
        // Expanded: the actions live in the detail pane of the selection.
        await tester.tap(find.text('Anita Sharma').first);
        await tester.pumpAndSettle();
      }
      await _tapKey(tester, 'overdue_call_c2');
      await _tapKey(tester, 'number_pick_2');
      expect(launches.launched.single.toString(), 'tel:+917012345670');
      await _tapKey(tester, 'overdue_whatsapp_c2');
      await _tapKey(tester, 'number_pick_0');
      expect(launches.launched.last.host, 'wa.me');
      expect(launches.launched.last.path, '/919812345678');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a borrower without extras is called directly', (
    WidgetTester tester,
  ) async {
    final launches = LaunchLog();
    await pumpLedgerScreen(
      tester,
      const DashboardScreen(),
      width: 400,
      height: 2600,
      seed: aggregatesFixture(),
      launches: launches,
    );
    await _tapKey(tester, 'due_call_c1_2');
    expect(find.byKey(k('number_picker')), findsNothing);
    expect(launches.launched.single.toString(), 'tel:+919812345678');
  });
}
