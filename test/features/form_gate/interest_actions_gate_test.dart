// Sprint 1 Task 1 (A-1 … A-4): "error visible ⇔ save blocked" on the owner
// interest actions (waive / capitalise / defer) and the rate change sheet.
// Both sheets validate against the ContractView they were opened with, so
// the post-write snapshot cannot repaint them: these are regression guards.
import 'package:flutter_test/flutter_test.dart';

import '../contracts/interest_widget_harness.dart';
import '../contracts/loan_detail_test_helpers.dart';
import 'form_gate_support.dart';

Future<SlowAckFirestore> _reference(WidgetTester t) async {
  final db = SlowAckFirestore();
  await pumpInterest(
    t,
    contract: interestLoan(),
    today: day(2026, 12, 28),
    txs: referenceTxs(),
    firestore: db,
  );
  return db;
}

Future<void> _tap(WidgetTester t, String key) async {
  await tapSave(t, key);
  await pumpFrames(t);
}

void main() {
  group('owner interest actions', () {
    testWidgets('blocked: waive with the reason cleared', (
      WidgetTester t,
    ) async {
      final db = await _reference(t);
      await openLoanTab(t, 'Schedule');
      await _tap(t, 'period_actions_3');
      await _tap(t, 'owner_action_waive');
      await typeInto(t, 'owner_action_note', 'x');
      await typeInto(t, 'owner_action_note', '');
      expect(saveEnabled(t, 'owner_action_confirm'), isFalse);
      await expectBlocked(t, db, 'owner_action_confirm');
    });

    for (final action in <String>['waive', 'capitalise', 'defer']) {
      testWidgets('clean save: $action, no red error while saving', (
        WidgetTester t,
      ) async {
        final db = await _reference(t);
        await openLoanTab(t, 'Schedule');
        await _tap(t, 'period_actions_3');
        await _tap(t, 'owner_action_$action');
        await typeInto(t, 'owner_action_note', 'Festival');
        await expectCleanSave(t, db, 'owner_action_confirm');
      });
    }
  });

  group('rate change', () {
    Future<SlowAckFirestore> open(WidgetTester t) async {
      final db = await _reference(t);
      await _tap(t, 'action_bar_overflow');
      await _tap(t, 'menu_change_rate');
      return db;
    }

    for (final (rate, why) in <(String, String)>[
      ('2', 'same as the current rate'),
      ('60', 'above 50%'),
    ]) {
      testWidgets('blocked: $why', (WidgetTester t) async {
        final db = await open(t);
        await typeInto(t, 'rate_new', rate);
        expect(saveEnabled(t, 'rate_confirm'), isFalse);
        await expectBlocked(t, db, 'rate_confirm');
      });
    }

    testWidgets('clean save: 1.5%, no red error while saving', (
      WidgetTester t,
    ) async {
      final db = await open(t);
      await typeInto(t, 'rate_new', '1.5');
      await expectCleanSave(t, db, 'rate_confirm');
    });
  });
}
