// Tester (Sprint 11c): extra Record Payment and interest-detail cases not
// covered by the team's s11c tests.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../contracts/interest_widget_harness.dart';
import '../contracts/loan_detail_test_helpers.dart';
import 'payment_widget_harness.dart' show openSplit;

// Reference loan on Mon 28 Dec 2026: payoff ₹10,192.
final CivilDate kToday = day(2026, 12, 28);

Finder _inKey(String key, String text) => find.descendant(
  of: find.byKey(k(key)),
  matching: find.text(text),
  matchRoot: true,
);

Future<void> _tap(WidgetTester t, String key) async {
  final f = find.byKey(k(key));
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await pumpFrames(t);
}

VoidCallback? _confirm(WidgetTester t) =>
    t.widget<FilledButton>(find.byKey(k('pay_confirm'))).onPressed;

void main() {
  group('Record Payment (interest)', () {
    testWidgets('typing exactly the payoff closes the loan in Firestore', (
      WidgetTester t,
    ) async {
      final db = await pumpInterest(
        t,
        contract: interestLoan(),
        today: kToday,
        txs: referenceTxs(),
        initial: '/contracts/c1/pay',
      );
      await typeInto(t, 'pay_amount', '10192');
      await openSplit(t);
      expect(find.byKey(k('split_closes')), findsOneWidget);
      expect(_inKey('split_principal_after', '₹0'), findsOneWidget);
      expect(_confirm(t), isNotNull);
      await _tap(t, 'pay_confirm');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await pumpFrames(t);

      final c = await t.runAsync(() => rawDoc(db, 'contracts/c1'));
      expect(c!['status'], 'closed');
      final txs = await t.runAsync(() => rawAll(db, 'transactions'));
      final pays = txs!.where((m) => m['type'] == 'payment').toList();
      expect(pays.where((m) => m['amountPaise'] == 1019200), hasLength(1));
      expect(find.byKey(k('receipt_panel')), findsOneWidget);
      expect(find.textContaining('Loan #01 closed.'), findsOneWidget);
    });

    testWidgets('₹1 over the payoff, and ₹0, cannot be confirmed', (
      WidgetTester t,
    ) async {
      await pumpInterest(
        t,
        contract: interestLoan(),
        today: kToday,
        txs: referenceTxs(),
        initial: '/contracts/c1/pay',
      );
      await typeInto(t, 'pay_amount', '10193');
      expect(_confirm(t), isNull);
      expect(find.textContaining('₹10,192 (payoff)'), findsOneWidget);
      await typeInto(t, 'pay_amount', '0');
      expect(_confirm(t), isNull);
    });

    testWidgets('deferred interest is listed in the split on Close loan', (
      WidgetTester t,
    ) async {
      // 21 Dec deferred to closing: payoff = ₹9,800 + ₹196 deferred +
      // ₹196 current = ₹10,192; interest due now is only the ₹196 current.
      await pumpInterest(
        t,
        contract: interestLoan(),
        today: kToday,
        txs: referenceTxs(),
        events: <ContractEvent>[
          ownerEvent(
            'd1',
            ContractEventType.interestDefer,
            day(2026, 12, 22),
            period: day(2026, 12, 21),
          ),
        ],
        initial: '/contracts/c1/pay',
      );
      expect(find.text('Interest due now ₹196'), findsOneWidget);
      expect(find.byKey(k('split_deferred')), findsNothing);
      await _tap(t, 'chip_close');
      expect(find.text('Full balance ₹10,192'), findsOneWidget);
      await openSplit(t);
      expect(_inKey('split_deferred', '₹196'), findsOneWidget);
      expect(_inKey('split_principal_after', '₹0'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a closed interest loan refuses a new payment', (
      WidgetTester t,
    ) async {
      await pumpInterest(
        t,
        contract: interestLoan(status: ContractStatus.closed),
        today: kToday,
        txs: referenceTxs(),
      );
      expect(t.takeException(), isNull);
      // No record button on a closed interest loan.
      expect(find.byKey(k('record_repayment')), findsNothing);
    });

    testWidgets('sheet fits 360dp at 1.3× text', (WidgetTester t) async {
      await pumpInterest(
        t,
        contract: interestLoan(),
        today: kToday,
        txs: referenceTxs(),
        initial: '/contracts/c1/pay',
        width: 360,
        textScale: 1.3,
      );
      await _tap(t, 'chip_close');
      expect(t.takeException(), isNull);
    });
  });

  group('Interest detail', () {
    testWidgets('reference loan and the 7-status loan fit 360dp at 1.3×', (
      WidgetTester t,
    ) async {
      await pumpInterest(
        t,
        contract: interestLoan(),
        today: kToday,
        txs: referenceTxs(),
        width: 360,
        textScale: 1.3,
      );
      expect(t.takeException(), isNull);
      await pumpInterest(
        t,
        contract: interestLoan(),
        today: day(2027, 1, 12),
        height: 8000,
        txs: referenceTxs(),
        width: 360,
        textScale: 1.3,
        events: <ContractEvent>[
          ownerEvent(
            'w1',
            ContractEventType.interestWaive,
            day(2026, 12, 22),
            period: day(2026, 12, 21),
          ),
          ownerEvent(
            'c1e',
            ContractEventType.interestCapitalise,
            day(2026, 12, 29),
            period: day(2026, 12, 28),
          ),
          ownerEvent(
            'd1',
            ContractEventType.interestDefer,
            day(2027, 1, 5),
            period: day(2027, 1, 4),
          ),
        ],
      );
      expect(t.takeException(), isNull);
      await openLoanTab(t, 'Schedule');
      expect(t.takeException(), isNull);
      // Each status pill carries a label and an icon, not colour only.
      for (var i = 1; i <= 7; i++) {
        final pill = find.byKey(k('period_status_$i'));
        expect(pill, findsOneWidget);
        expect(
          find.descendant(of: pill, matching: find.byType(Text)),
          findsWidgets,
        );
        expect(
          find.descendant(of: pill, matching: find.byType(Icon)),
          findsOneWidget,
          reason: 'period $i icon',
        );
      }
    });

    testWidgets('waive: whitespace-only reason is not accepted', (
      WidgetTester t,
    ) async {
      final fake = FakeEventActions();
      await pumpInterest(
        t,
        contract: interestLoan(),
        today: kToday,
        txs: referenceTxs(),
        actions: fake,
      );
      // Overflow › "Interest actions": one overdue period opens its sheet.
      await _tap(t, 'action_bar_overflow');
      await _tap(t, 'menu_interest_actions');
      await _tap(t, 'owner_action_waive');
      await typeInto(t, 'owner_action_note', '   ');
      expect(
        t.widget<FilledButton>(find.byKey(k('owner_action_confirm'))).onPressed,
        isNull,
      );
      expect(fake.calls, isEmpty);
    });

    testWidgets('rate change mid-period offers only future period starts', (
      WidgetTester t,
    ) async {
      // Wed 30 Dec: the running period is due 4 Jan and keeps its rate
      // (fix pass attempt 2), so neither 28 Dec nor 4 Jan is offered and
      // "next period" is Mon 11 Jan.
      await pumpInterest(
        t,
        contract: interestLoan(),
        today: day(2026, 12, 30),
        txs: referenceTxs(),
        actions: FakeEventActions(),
      );
      await _tap(t, 'action_bar_overflow');
      await _tap(t, 'menu_change_rate');
      final sheet = find.byKey(k('rate_change_sheet'));
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.textContaining('28 Dec')),
        findsNothing,
      );
      expect(
        find.descendant(of: sheet, matching: find.textContaining('21 Dec')),
        findsNothing,
      );
      expect(
        find.descendant(of: sheet, matching: find.textContaining('4 Jan')),
        findsNothing,
      );
      expect(find.text('Mon, 11 Jan · next period'), findsOneWidget);
    });

    testWidgets('collector on the payment sheet: no settle-for-less', (
      WidgetTester t,
    ) async {
      await pumpInterest(
        t,
        contract: interestLoan(),
        today: kToday,
        txs: referenceTxs(),
        role: Role.collector,
        initial: '/contracts/c1/pay',
      );
      expect(find.byKey(k('chip_close')), findsOneWidget);
      await _tap(t, 'chip_close');
      expect(find.byKey(k('waive_toggle'), skipOffstage: false), findsNothing);
      expect(_confirm(t), isNotNull);
    });
  });
}
