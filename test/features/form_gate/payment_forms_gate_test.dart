// Sprint 1 Task 1 (A-1 … A-4): "error visible ⇔ save blocked" on Record
// payment (upfront and interest sheets, waiver mode) and reversal.
//
// The "(A-1 repro)" groups reproduce the reported bug: before FormGate the
// save went through, but while the server ack was pending the sheet
// re-validated the typed amount against the contract snapshot that already
// held the new payment, and painted "Amount cannot exceed the outstanding
// ₹0." (or the payoff / waiver equivalent) in red. FormGate freezes the
// validation context while saving (Sprint 1 Task 2).
import 'package:flutter_test/flutter_test.dart';

import '../contracts/interest_widget_harness.dart' as ih;
import '../contracts/loan_detail_test_helpers.dart';
import '../payments/payment_widget_harness.dart';
import 'form_gate_support.dart';

Future<SlowAckFirestore> _upfront(WidgetTester t, {String? initial}) async {
  final db = SlowAckFirestore();
  await pumpPayments(
    t,
    firestore: db,
    initial: initial ?? '/contracts/c1/pay',
    height: initial == null ? 2400 : 6000,
  );
  return db;
}

// The interest reference loan on Mon 28 Dec 2026: ₹392 interest due,
// principal ₹9,800, payoff ₹10,192.
Future<SlowAckFirestore> _interest(WidgetTester t) async {
  final db = SlowAckFirestore();
  await ih.pumpInterest(
    t,
    contract: ih.interestLoan(),
    today: ih.day(2026, 12, 28),
    txs: ih.referenceTxs(),
    initial: '/contracts/c1/pay',
    firestore: db,
  );
  return db;
}

void main() {
  // Stitch contract on 3 Dec 2023: outstanding ₹64,000, full due ₹4,000.
  group('record payment · upfront', () {
    testWidgets('blocked: above the outstanding', (WidgetTester t) async {
      final db = await _upfront(t);
      await typeInto(t, 'pay_amount', '64001');
      expect(
        find.text('Amount cannot exceed the outstanding ₹64,000.'),
        findsOneWidget,
      );
      await expectBlocked(t, db, 'pay_confirm');
    });

    testWidgets('clean save: Full due ₹4,000', (WidgetTester t) async {
      final db = await _upfront(t);
      await tapKey(t, 'chip_full');
      await expectCleanSave(t, db, 'pay_confirm');
    });
  });

  group('record payment · upfront (A-1 repro)', () {
    testWidgets('clean save: Close loan ₹64,000', (WidgetTester t) async {
      final db = await _upfront(t);
      await tapKey(t, 'chip_close');
      // Before FormGate: "Amount cannot exceed the outstanding ₹0." while saving.
      await expectCleanSave(t, db, 'pay_confirm');
    });

    testWidgets('clean save: partial ₹40,000', (WidgetTester t) async {
      final db = await _upfront(t);
      await typeInto(t, 'pay_amount', '40000');
      // Before FormGate: "Amount cannot exceed the outstanding ₹24,000." while saving.
      await expectCleanSave(t, db, 'pay_confirm');
    });
  });

  group('record payment · upfront waiver mode', () {
    Future<SlowAckFirestore> waiving(WidgetTester t) async {
      final db = await _upfront(t);
      await tapKey(t, 'chip_close');
      await tapKey(t, 'waive_toggle');
      await typeInto(t, 'pay_amount', '62000');
      return db;
    }

    testWidgets('blocked: the reason was cleared', (WidgetTester t) async {
      final db = await waiving(t);
      await typeInto(t, 'waive_reason', 'x');
      await typeInto(t, 'waive_reason', '');
      expect(find.text('Enter a reason for the waiver.'), findsOneWidget);
      await expectBlocked(t, db, 'pay_confirm');
    });

    testWidgets('blocked: cash at the outstanding is not a waiver', (
      WidgetTester t,
    ) async {
      final db = await waiving(t);
      await typeInto(t, 'waive_reason', 'Early closure discount');
      await typeInto(t, 'pay_amount', '64000');
      await expectBlocked(t, db, 'pay_confirm');
    });
  });

  group('record payment · upfront waiver mode (A-1 repro)', () {
    testWidgets('clean save: ₹62,000 + ₹2,000 waived', (WidgetTester t) async {
      final db = await _upfront(t);
      await tapKey(t, 'chip_close');
      await tapKey(t, 'waive_toggle');
      await typeInto(t, 'pay_amount', '62000');
      await typeInto(t, 'waive_reason', 'Early closure discount');
      // Before FormGate: "Cash must be less than the outstanding ₹2,000 to waive the
      // rest." and "Amount cannot exceed the outstanding ₹0." while saving.
      await expectCleanSave(t, db, 'pay_confirm');
    });
  });

  group('record payment · interest', () {
    testWidgets('blocked: above the payoff', (WidgetTester t) async {
      final db = await _interest(t);
      await typeInto(t, 'pay_amount', '10193');
      await expectBlocked(t, db, 'pay_confirm');
    });

    testWidgets('clean save: ₹500', (WidgetTester t) async {
      final db = await _interest(t);
      await typeInto(t, 'pay_amount', '500');
      await expectCleanSave(t, db, 'pay_confirm');
    });

    testWidgets('blocked: waiver without a reason', (WidgetTester t) async {
      final db = await _interest(t);
      await tapKey(t, 'chip_close');
      await tapKey(t, 'waive_toggle');
      await typeInto(t, 'pay_amount', '10000');
      await typeInto(t, 'waive_reason', 'x');
      await typeInto(t, 'waive_reason', '');
      await expectBlocked(t, db, 'pay_confirm');
    });
  });

  group('record payment · interest (A-1 repro)', () {
    testWidgets('clean save: Close loan (payoff)', (WidgetTester t) async {
      final db = await _interest(t);
      await tapKey(t, 'chip_close');
      // Before FormGate: "The most this loan can take on this date is ₹0 (payoff)."
      await expectCleanSave(t, db, 'pay_confirm');
    });

    testWidgets('clean save: settle for less', (WidgetTester t) async {
      final db = await _interest(t);
      await tapKey(t, 'chip_close');
      await tapKey(t, 'waive_toggle');
      await typeInto(t, 'pay_amount', '10000');
      await typeInto(t, 'waive_reason', 'Early closure');
      await expectCleanSave(t, db, 'pay_confirm');
    });
  });

  group('reversal', () {
    Future<SlowAckFirestore> open(WidgetTester t) async {
      final db = await _upfront(t, initial: '/contracts/c1');
      await openLoanTab(t, 'History');
      await tapKey(t, 'reverse_tx-4');
      await pumpFrames(t);
      return db;
    }

    testWidgets('blocked: no reason, Reverse writes nothing', (
      WidgetTester t,
    ) async {
      final db = await open(t);
      final before = await activityCount(t, db);
      expect(saveEnabled(t, 'reverse_confirm'), isFalse);
      await tapSave(t, 'reverse_confirm');
      await pumpFrames(t);
      expect(await activityCount(t, db), before);
      expect(find.byKey(k('reverse_dialog')), findsOneWidget);
    });

    testWidgets('clean save: one reversal, no red error while saving', (
      WidgetTester t,
    ) async {
      final db = await open(t);
      await t.enterText(find.byKey(k('reverse_reason')), 'Duplicate entry');
      await t.pump();
      await expectCleanSave(t, db, 'reverse_confirm');
    });
  });
}
