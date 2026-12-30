import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/presentation/screens/contract_detail_screen.dart';
import 'package:nordic_ledger/features/rollover/presentation/screens/rollover_screen.dart';

import '../../helpers/step_flow_driver.dart';
import '../contracts/contract_test_support.dart';
import '../payments/payment_widget_harness.dart';

// Stitch contract on 3 Dec 2023: ₹64,000 outstanding on Loan #04.
void main() {
  Text textOf(WidgetTester t, String key) => t.widget<Text>(
    find.descendant(of: find.byKey(k(key)), matching: find.byType(Text)),
  );

  for (final width in <double>[400, 1200]) {
    final w = width.toInt();
    testWidgets('closing card, settlement maths and footer @$w', (
      WidgetTester t,
    ) async {
      await pumpPayments(t, initial: '/contracts/c1/rollover', width: width);
      expect(find.byType(RolloverScreen), findsOneWidget);
      expect(find.byKey(k('closing_contract_card')), findsOneWidget);
      expect(textOf(t, 'closing_outstanding').data, '₹64,000');
      expect(
        find.textContaining(
          RegExp(
            r'^Loan #04 · ₹[0-9,]+ will close as Rolled over. '
            r'Full history is kept.$',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.text('The ₹64,000 still owed is settled from the new loan.'),
        findsOneWidget,
      );
      await tapNext(t);
      expect(currentStep('rollover'), 'terms');
      // Prefilled ₹1,00,000, no upfront yet → ₹36,000.
      expect(textOf(t, 'settle_net').data, '₹36,000');
      await typeInto(t, 'upfront_flat_field', '7000');
      expect(textOf(t, 'settle_upfront').data, '₹7,000');
      expect(textOf(t, 'settle_old').data, '₹64,000');
      expect(textOf(t, 'settle_net').data, '₹29,000');
      expect(find.text('Outflow ₹29,000 · 10 × ₹10,000'), findsOneWidget);
      await tapNext(t);
      expect(currentStep('rollover'), 'schedule');
      expect(find.byKey(k('schedule_preview')), findsOneWidget);
      // The form keeps the dialog width on every window.
      expect(
        t.getSize(find.byKey(k('rollover_page_schedule'))).width,
        lessThanOrEqualTo(560),
      );
    });
  }

  testWidgets('rollover pages and counter', (WidgetTester t) async {
    await pumpPayments(t, initial: '/contracts/c1/rollover');
    final counters = <String?>[stepCounter(t)];
    for (var i = 0; i < 3; i++) {
      await tapNext(t);
      counters.add(stepCounter(t));
    }
    expect(counters, <String>[
      'Step 1 of 4',
      'Step 2 of 4',
      'Step 3 of 4',
      'Review',
    ]);
    expect(find.text('Confirm rollover'), findsOneWidget);
  });

  testWidgets('a negative handover blocks the terms page', (
    WidgetTester t,
  ) async {
    await pumpPayments(t, initial: '/contracts/c1/rollover');
    await tapNext(t);
    await typeInto(t, 'sanctioned_field', '70000');
    await typeInto(t, 'upfront_flat_field', '7000');
    expect(textOf(t, 'settle_net').data, '−₹1,000');
    expect(find.byKey(k('settle_invalid')), findsOneWidget);
    // Shown at once, before any Next.
    expect(
      find.textContaining(
        'New loan must cover the old balance and upfront interest.',
      ),
      findsOneWidget,
    );
    await tapNext(t);
    expect(currentStep('rollover'), 'terms');
  });

  testWidgets('confirm rolls over and opens the new loan', (
    WidgetTester t,
  ) async {
    final db = await pumpPayments(t, initial: '/contracts/c1/rollover');
    await tapNext(t);
    await typeInto(t, 'upfront_flat_field', '7000');
    await submitFlow(t, 'rollover', k('rollover_confirm'));
    await settleWrites(t);
    await settleWrites(t);
    final old = await t.runAsync(
      () => db.doc('companies/$kCid/contracts/c1').get(),
    );
    expect(old!.data()!['status'], 'rolledOver');
    final newId = old.data()!['rolledOverToContractId'] as String;
    final fresh = await t.runAsync(
      () => db.doc('companies/$kCid/contracts/$newId').get(),
    );
    expect(fresh!.data()!['upfrontPaise'], 700000);
    expect(fresh.data()!['sanctionedPaise'], 10000000);
    final detail = t.widget<ContractDetailScreen>(
      find.byType(ContractDetailScreen).last,
    );
    expect(detail.contractId, newId);
    expect(find.byKey(k('rolled_over_from')), findsOneWidget);
    expect(find.text('Rolled over from Loan #04'), findsOneWidget);
  });

  testWidgets('a collector is sent back', (WidgetTester t) async {
    await pumpPayments(
      t,
      initial: '/contracts/c1/rollover',
      role: Role.collector,
    );
    await pumpFrames(t);
    expect(find.byKey(k('rollover_page_old')), findsNothing);
  });
}
