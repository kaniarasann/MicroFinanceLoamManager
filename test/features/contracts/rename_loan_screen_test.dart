import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'cancel_loan_screen_test.dart' show contractDoc, mistakeSeed;
import 'contract_widget_harness.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await pumpFrames(tester);
  }
}

void main() {
  for (final w in <double>[400, 1024]) {
    for (final scale in <double>[1, 1.3]) {
      testWidgets('owner renames a loan, then clears the name @$w ×$scale', (
        WidgetTester tester,
      ) async {
        final db = await pumpContracts(
          tester,
          initial: '/contracts/c7',
          width: w,
          textScale: scale,
          seed: mistakeSeed(),
        );
        await tester.tap(find.byKey(k('action_bar_overflow')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(k('menu_rename_loan')));
        await tester.pumpAndSettle();
        expect(find.byKey(k('rename_loan_dialog')), findsOneWidget);
        expect(
          find.textContaining('Leave empty to use "Loan #07 · ₹30,000"'),
          findsOneWidget,
        );
        final save = find.byKey(k('rename_loan_save'));
        // Nothing typed yet: unchanged, Save stays off.
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        await tester.enterText(find.byKey(k('loan_name_field')), 'Shop stock');
        await tester.pump();
        await tester.tap(save);
        await _settle(tester);
        expect(find.byKey(k('rename_loan_dialog')), findsNothing);
        expect(tester.takeException(), isNull);
        var raw = await contractDoc(tester, db);
        expect(raw['name'], 'Shop stock');
        expect(raw['renamedByName'], isNotNull);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await pumpFrames(tester);
        expect(find.textContaining('Shop stock'), findsWidgets);

        // Cleared: back to the default name.
        await tester.tap(find.byKey(k('action_bar_overflow')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(k('menu_rename_loan')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(k('loan_name_field')), '');
        await tester.pump();
        await tester.tap(save);
        await _settle(tester);
        raw = await contractDoc(tester, db);
        expect(raw.containsKey('name'), isFalse);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a collector gets no Rename loan', (WidgetTester tester) async {
    await pumpContracts(
      tester,
      initial: '/contracts/c7',
      width: 400,
      role: Role.collector,
      seed: mistakeSeed(),
    );
    expect(find.byKey(k('menu_rename_loan')), findsNothing);
    if (find.byKey(k('action_bar_overflow')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(k('action_bar_overflow')));
      await tester.pumpAndSettle();
      expect(find.byKey(k('menu_rename_loan')), findsNothing);
    }
  });
}
