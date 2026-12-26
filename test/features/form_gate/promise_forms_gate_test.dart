import 'package:flutter_test/flutter_test.dart';

import '../../domain/ledger/promise_fixtures.dart';
import '../contracts/contract_test_support.dart';
import '../contracts/loan_detail_test_helpers.dart';
import '../payments/payment_widget_harness.dart';
import 'form_gate_support.dart';

// A-2 (Sprint 4 Task 8): the promise form and the withdraw dialog. An error
// on screen blocks Save (no promise, no activity); a valid form saves on
// the first press with no red error at any moment, even while the server
// ack is pending (the promise is already in the local cache and the live
// loan then has an open promise).
//
// The Stitch loan (c1) on Sun 3 Dec 2023: ₹14,000 overdue, nothing due
// today. The promised-date error cannot be produced from the UI (the chips
// only offer today .. today + 7); `validatePromise` and the repository
// tests cover it.

Future<SlowAckFirestore> _openSheet(
  WidgetTester t, {
  double width = 360,
}) async {
  final db = SlowAckFirestore();
  await pumpPayments(t, initial: '/contracts/c1', width: width, firestore: db);
  await tapLoanAction(t, 'promise_to_pay');
  await pumpFrames(t);
  expect(find.byKey(k('promise_sheet')), findsOneWidget);
  return db;
}

Future<SlowAckFirestore> _openWithdraw(WidgetTester t) async {
  final db = SlowAckFirestore();
  final seed = stitchSeed();
  seed.promises.add(
    promiseDoc(
      'pr1',
      contractId: 'c1',
      amount: rs(14000),
      recordedOn: kStitchToday,
      promisedOn: d(2023, 12, 5),
      loanNo: 4,
    ),
  );
  await pumpPayments(t, initial: '/contracts/c1', seed: seed, firestore: db);
  await tapKey(t, 'promise_withdraw');
  await pumpFrames(t);
  expect(find.byKey(k('withdraw_promise_dialog')), findsOneWidget);
  return db;
}

void main() {
  group('promise form (A-2)', () {
    testWidgets('no reason: Save reveals "Add a reason." and writes nothing', (
      WidgetTester t,
    ) async {
      final db = await _openSheet(t);
      expect(visibleFieldErrors(t), isEmpty);
      await tapSave(t, 'promise_save');
      expect(find.byKey(k('promise_reason_error')), findsOneWidget);
      expect(find.text('Add a reason.'), findsOneWidget);
      await expectBlocked(t, db, 'promise_save');
      final promises = await t.runAsync(
        () => db.collection('companies/$kCid/promises').get(),
      );
      expect(promises!.docs, isEmpty);
    });

    testWidgets('empty amount blocks', (WidgetTester t) async {
      final db = await _openSheet(t);
      await tapKey(t, 'promise_reason_notHome');
      await typeInto(t, 'promise_amount', '');
      expect(find.text('Amount must be more than ₹0.'), findsOneWidget);
      await expectBlocked(t, db, 'promise_save');
    });

    testWidgets('amount above overdue + due today blocks', (
      WidgetTester t,
    ) async {
      final db = await _openSheet(t);
      await tapKey(t, 'promise_reason_notHome');
      await typeInto(t, 'promise_amount', '15000');
      expect(find.text("Amount is more than what's due."), findsOneWidget);
      await expectBlocked(t, db, 'promise_save');
    });

    testWidgets('"Other" without text blocks', (WidgetTester t) async {
      final db = await _openSheet(t);
      await tapKey(t, 'promise_reason_other');
      expect(find.text('Add a reason.'), findsOneWidget);
      expect(find.byKey(k('promise_reason_error')), findsNothing);
      await expectBlocked(t, db, 'promise_save');
    });

    testWidgets('reason text over 200 characters blocks', (
      WidgetTester t,
    ) async {
      final db = await _openSheet(t);
      await tapKey(t, 'promise_reason_travelling');
      await typeInto(t, 'promise_reason_text', 'a' * 201);
      expect(
        find.text('Keep the reason within 200 characters.'),
        findsOneWidget,
      );
      await expectBlocked(t, db, 'promise_save');
    });

    testWidgets('fixing the error lets the same sheet save once', (
      WidgetTester t,
    ) async {
      final db = await _openSheet(t);
      await tapSave(t, 'promise_save');
      expect(visibleFieldErrors(t), isNotEmpty);
      await tapKey(t, 'promise_reason_sickEmergency');
      expect(visibleFieldErrors(t), isEmpty);
      await expectCleanSave(t, db, 'promise_save');
    });

    testWidgets('while the ack is pending the form stays (frozen): no '
        '"already open" note from its own queued promise', (
      WidgetTester t,
    ) async {
      final db = await _openSheet(t);
      await tapKey(t, 'promise_reason_notHome');
      db.slowAck = true;
      await tapSave(t, 'promise_save');
      // The promise is in the local cache from here on; the sheet closes
      // after the 2 s grace.
      for (var i = 0; i < 15; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await t.pump(const Duration(milliseconds: 100));
        expect(find.byKey(k('promise_blocked_note')), findsNothing);
        expect(find.byKey(k('promise_sheet_loading')), findsNothing);
        expect(find.byKey(k('promise_sheet')), findsOneWidget);
      }
      expect(await activityCount(t, db), 1);
      // Past the grace: queued, the sheet closes.
      await errorsPaintedWhilePumping(t, frames: 10);
      expect(find.byKey(k('promise_sheet')), findsNothing);
    });

    for (final width in <double>[360, 1024]) {
      testWidgets('clean save: no red flash while the ack is pending '
          '@${width.toInt()}', (WidgetTester t) async {
        final db = await _openSheet(t, width: width);
        await tapKey(t, 'promise_reason_notHome');
        await expectCleanSave(t, db, 'promise_save');
        expect(find.text('Saved · will sync'), findsOneWidget);
        expect(find.byKey(k('promise_sheet')), findsNothing);
      });
    }
  });

  group('withdraw promise (A-2)', () {
    testWidgets('a note over 200 characters blocks', (WidgetTester t) async {
      final db = await _openWithdraw(t);
      await typeInto(t, 'withdraw_promise_note', 'a' * 201);
      expect(find.text('Keep the note within 200 characters.'), findsOneWidget);
      await expectBlocked(t, db, 'withdraw_promise_confirm');
    });

    testWidgets('clean withdraw: no red flash while the ack is pending', (
      WidgetTester t,
    ) async {
      final db = await _openWithdraw(t);
      await expectCleanSave(t, db, 'withdraw_promise_confirm');
      expect(find.text('Saved · will sync'), findsOneWidget);
    });
  });
}
