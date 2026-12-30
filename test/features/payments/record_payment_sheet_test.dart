import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/payments/presentation/screens/record_payment_sheet.dart';
import 'package:nordic_ledger/features/rollover/presentation/screens/rollover_screen.dart';

import '../contracts/contract_test_support.dart';
import 'payment_widget_harness.dart';

// Stitch contract on 3 Dec 2023: ₹36,000 of ₹1,00,000 paid; inst 4 has
// ₹4,000 left, inst 5 ₹10,000 → Due ₹4,000, Advance ₹14,000.
void main() {
  String confirmLabel(WidgetTester tester) {
    final b = tester.widget<FilledButton>(find.byKey(k('pay_confirm')));
    return ((b.child! as Text).data)!;
  }

  for (final width in <double>[400, 1200]) {
    final w = width.toInt();

    testWidgets('header, due, chips and the sticky Save @$w', (
      WidgetTester t,
    ) async {
      await pumpPayments(t, width: width);
      expect(find.byKey(k('record_payment_sheet')), findsOneWidget);
      expect(find.text('Record payment'), findsWidgets);
      expect(find.textContaining('Anita Sharma · Loan'), findsOneWidget);
      expect(find.text('Outstanding ₹64,000'), findsOneWidget);
      expect(find.text('Due ₹4,000'), findsOneWidget);
      expect(find.text('Full balance ₹64,000'), findsOneWidget);
      expect(find.text('Advance ₹14,000'), findsOneWidget);
      // The short-payment helper only shows for a short amount.
      expect(find.byKey(k('short_helper')), findsNothing);
      await typeInto(t, 'pay_amount', '1000');
      expect(
        find.text('Short amounts are added to the end of the schedule.'),
        findsOneWidget,
      );
      await tapKey(t, 'chip_full');
      expect(confirmLabel(t), 'Save ₹4,000');
      expect(find.text('After this: ₹60,000 outstanding'), findsOneWidget);
      // More options: collapsed on a phone (fields kept offstage), open
      // in the roomy dialog.
      expect(find.byKey(k('more_options')), findsOneWidget);
      expect(
        find.byKey(k('pay_reference')),
        width < 600 ? findsNothing : findsOneWidget,
      );
      expect(
        find.byKey(k('pay_reference'), skipOffstage: false),
        findsOneWidget,
      );
      // Compact = bottom sheet, wider = dialog.
      expect(find.byType(Dialog), width < 600 ? findsNothing : findsOneWidget);
      expect(
        find.byType(BottomSheet),
        width < 600 ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('Advance chip fills ₹14,000; Partial focuses the field', (
    WidgetTester t,
  ) async {
    await pumpPayments(t);
    await tapKey(t, 'chip_advance');
    expect(confirmLabel(t), 'Save ₹14,000');
    expect(find.text('After this: ₹50,000 outstanding'), findsOneWidget);
    await tapKey(t, 'chip_partial');
    final field = t.widget<TextField>(
      find.descendant(
        of: find.byKey(k('pay_amount')),
        matching: find.byType(TextField),
      ),
    );
    expect(field.focusNode!.hasFocus, isTrue);
  });

  testWidgets('validation: ₹0 and above outstanding disable confirm', (
    WidgetTester t,
  ) async {
    await pumpPayments(t);
    await typeInto(t, 'pay_amount', '64001');
    expect(
      find.text('Amount cannot exceed the outstanding ₹64,000.'),
      findsOneWidget,
    );
    expect(
      t.widget<FilledButton>(find.byKey(k('pay_confirm'))).onPressed,
      isNull,
    );
    await typeInto(t, 'pay_amount', '0');
    expect(find.text('Amount must be more than ₹0.'), findsOneWidget);
    await typeInto(t, 'pay_amount', '64000');
    expect(
      find.text('After this: ₹0 outstanding · closes the loan'),
      findsOneWidget,
    );
    expect(
      t.widget<FilledButton>(find.byKey(k('pay_confirm'))).onPressed,
      isNotNull,
    );
  });

  String moreSummary(WidgetTester t) => t
      .widget<Text>(
        find
            .descendant(
              of: find.byKey(k('more_options')),
              matching: find.textContaining(' · '),
            )
            .first,
      )
      .data!;

  testWidgets('mode cards change the More options summary', (
    WidgetTester t,
  ) async {
    await pumpPayments(t);
    // Owner, 2026-12-30: Cash is the default mode.
    expect(moreSummary(t), 'Today · Cash');
    await tapKey(t, 'mode_upi');
    expect(moreSummary(t), 'Today · UPI');
    await tapKey(t, 'mode_bank');
    expect(moreSummary(t), 'Today · Bank');
    expect(confirmLabel(t), 'Save ₹4,000');
  });

  testWidgets('rollover entry points: owner yes, collector no', (
    WidgetTester t,
  ) async {
    await pumpPayments(t, role: Role.collector);
    expect(find.byKey(k('pay_tab_toggle')), findsNothing);
    expect(find.byKey(k('rollover_card')), findsNothing);
  });

  testWidgets('owner: More options › Roll over opens the rollover screen', (
    WidgetTester t,
  ) async {
    await pumpPayments(t);
    expect(find.byKey(k('rollover_card'), skipOffstage: false), findsOneWidget);
    await openMoreOptions(t);
    expect(find.byKey(k('rollover_card')), findsOneWidget);
    await tapKey(t, 'rollover_card');
    await t.pump(const Duration(seconds: 1));
    await pumpFrames(t);
    expect(find.byType(RolloverScreen), findsOneWidget);
    expect(find.byType(RecordPaymentSheet), findsNothing);
  });

  // D3: amount entry and Save without scrolling on a 360×640 phone; Save
  // stays visible at 1.3× text because the bar is sticky.
  for (final scale in <double>[1, 1.3]) {
    testWidgets('360×640 ×$scale: amount and Save visible without scrolling', (
      WidgetTester t,
    ) async {
      await pumpPayments(t, width: 360, height: 640, textScale: scale);
      expect(t.takeException(), isNull);
      const screen = Rect.fromLTWH(0, 0, 360, 640);
      bool onScreen(String key) {
        final r = t.getRect(find.byKey(k(key)));
        return screen.contains(r.topLeft) &&
            screen.contains(r.bottomRight - const Offset(0.1, 0.1));
      }

      expect(onScreen('pay_confirm'), isTrue);
      if (scale == 1) {
        expect(onScreen('pay_amount'), isTrue);
        expect(onScreen('chip_full'), isTrue);
      }
      // Nothing was scrolled to get here.
      final body = t.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(k('record_payment_body')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(body.position.pixels, 0);
      // Save is hit-testable where it is drawn (not under the body).
      await t.tap(find.byKey(k('pay_confirm')));
      await settleWrites(t);
      expect(find.byKey(k('receipt_panel')), findsOneWidget);
    });

    testWidgets('360dp ×$scale: More options open, no overflow', (
      WidgetTester t,
    ) async {
      await pumpPayments(t, width: 360, height: 640, textScale: scale);
      await openMoreOptions(t);
      await tapKey(t, 'chip_close');
      await tapKey(t, 'waive_toggle');
      await t.drag(
        find.byKey(k('record_payment_body')),
        const Offset(0, -2000),
      );
      await pumpFrames(t);
      expect(t.takeException(), isNull);
      expect(find.byKey(k('pay_confirm')), findsOneWidget);
    });
  }

  // IA §7.3 rule: an error inside the collapsed More options opens it
  // before the first error is revealed.
  testWidgets('a waiver reason error auto-expands More options on Save', (
    WidgetTester t,
  ) async {
    await pumpPayments(t);
    await tapKey(t, 'chip_close');
    await tapKey(t, 'waive_toggle'); // opens More options
    await typeInto(t, 'pay_amount', '60000');
    // Collapse it again: the reason field is now offstage.
    await t.tap(
      find
          .descendant(
            of: find.byKey(k('more_options')),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await pumpFrames(t);
    expect(isHiddenOffstage('waive_reason'), isTrue);
    expect(find.text('Enter a reason for the waiver.'), findsNothing);
    // Save is blocked (same FormGate validation)…
    expect(
      t.widget<FilledButton>(find.byKey(k('pay_confirm'))).onPressed,
      isNull,
    );
    // …and a tap on it opens the section and shows the error.
    await t.tap(find.byKey(k('pay_confirm')));
    await pumpFrames(t);
    expect(find.byKey(k('waive_reason')), findsOneWidget);
    expect(find.text('Enter a reason for the waiver.'), findsOneWidget);
    // The revealed field has the focus.
    final reason = t.widget<EditableText>(
      find.descendant(
        of: find.byKey(k('waive_reason')),
        matching: find.byType(EditableText),
      ),
    );
    expect(reason.focusNode.hasFocus, isTrue);
    // Nothing was written: still the form.
    expect(find.byKey(k('receipt_panel')), findsNothing);
    await typeInto(t, 'waive_reason', 'Early closure');
    expect(
      t.widget<FilledButton>(find.byKey(k('pay_confirm'))).onPressed,
      isNotNull,
    );
    expect(confirmLabel(t), 'Save & close loan');
  });

  // Attempt 2: at 360×640 the reveal waits for More options to finish
  // opening, so the reason field lands fully inside the body viewport.
  testWidgets('360×640: the auto-expanded reason field is scrolled fully '
      'on screen above Save', (WidgetTester t) async {
    await pumpPayments(t, width: 360, height: 640);
    await tapKey(t, 'chip_close');
    await tapKey(t, 'waive_toggle');
    await typeInto(t, 'pay_amount', '60000');
    final header = find
        .descendant(
          of: find.byKey(k('more_options')),
          matching: find.byType(InkWell),
        )
        .first;
    await t.ensureVisible(header);
    await t.pump();
    await t.tap(header);
    await pumpFrames(t);
    expect(isHiddenOffstage('waive_reason'), isTrue);
    await t.tap(find.byKey(k('pay_confirm')), warnIfMissed: false);
    await t.pumpAndSettle();
    final viewport = t.getRect(find.byKey(k('record_payment_body')));
    final field = t.getRect(find.byKey(k('waive_reason')));
    final saveTop = t.getRect(find.byKey(k('pay_confirm'))).top;
    expect(field.top, greaterThanOrEqualTo(viewport.top));
    expect(field.bottom, lessThanOrEqualTo(viewport.bottom));
    expect(field.bottom, lessThanOrEqualTo(saveTop));
    expect(find.text('Enter a reason for the waiver.'), findsOneWidget);
    expect(find.byKey(k('receipt_panel')), findsNothing);
  });

  testWidgets('an amount error stays on top: Save tap keeps More options '
      'closed', (WidgetTester t) async {
    await pumpPayments(t);
    await typeInto(t, 'pay_amount', '64001');
    await t.tap(find.byKey(k('pay_confirm')));
    await pumpFrames(t);
    expect(
      find.text('Amount cannot exceed the outstanding ₹64,000.'),
      findsOneWidget,
    );
    expect(find.byKey(k('pay_reference')), findsNothing);
  });

  testWidgets('confirm writes the payment, then offers the receipt', (
    WidgetTester t,
  ) async {
    final db = await pumpPayments(t);
    await tapKey(t, 'pay_confirm');
    await settleWrites(t);
    expect(find.byKey(k('receipt_panel')), findsOneWidget);
    expect(find.text('Saved'), findsOneWidget);
    expect(
      find.text(
        'Received ₹4,000 from Anita Sharma for Loan #04 on 3 Dec 2023 via '
        'Cash. Balance: ₹60,000. — Sri Lakshmi Finance',
      ),
      findsOneWidget,
    );
    await tapKey(t, 'receipt_whatsapp');
    await settleWrites(t);
    expect(launchedUris.single.host, 'wa.me');
    expect(launchedUris.single.path, '/919812345678');
    final payments = await t.runAsync(
      () => db
          .collection('companies/$kCid/transactions')
          .where('type', isEqualTo: 'payment')
          .get(),
    );
    expect(payments!.docs, hasLength(5));
  });
}
