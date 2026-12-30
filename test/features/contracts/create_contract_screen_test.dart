import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/presentation/screens/onboard_contract_screen.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/loan_review_card.dart';

import '../../helpers/step_flow_driver.dart';
import 'contract_test_support.dart';
import 'contract_widget_harness.dart';
import 'loan_detail_test_helpers.dart';

LedgerSeed _oneBorrower() => LedgerSeed()..borrowers.add(anita());

const String _flow = 'new_loan';

Finder _page(String id) => find.byKey(k('${_flow}_page_$id'));

/// A Review card holding both [label] and [value].
Finder _reviewRow(String label, String value) => find.byWidgetPredicate(
  (Widget w) =>
      w is LoanReviewCard &&
      w.rows.any(((String, String?) r) => r.$1 == label && r.$2 == value),
);

void main() {
  // Today: Tue 7 Nov 2023 (fixtureClock).
  const newLoan = '/contracts/new?borrowerId=b1';

  for (final width in <double>[400, 1200]) {
    final w = width.toInt();

    testWidgets('live net / effective %: flat then percent @$w', (
      WidgetTester tester,
    ) async {
      await pumpContracts(
        tester,
        initial: newLoan,
        width: width,
        seed: _oneBorrower(),
      );
      expect(find.text('Anita Sharma'), findsOneWidget);
      expect(find.text('Add loan'), findsOneWidget);
      await goToStep(tester, _flow, 'amount');

      await typeInto(tester, 'sanctioned_field', '100000');
      await typeInto(tester, 'upfront_flat_field', '7000');
      expect(find.text('₹93,000'), findsOneWidget);
      expect(find.text('₹7,000'), findsOneWidget);
      expect(find.text('7.0% effective'), findsOneWidget);
      expect(
        find.textContaining('repays the full sanctioned ₹1,00,000'),
        findsOneWidget,
      );

      await tester.tap(find.text('Percentage %'));
      await tester.pump();
      await typeInto(tester, 'upfront_pct_field', '7.5');
      expect(find.text('₹7,500'), findsOneWidget);
      expect(find.text('₹92,500'), findsOneWidget);
      expect(find.text('7.5% effective'), findsOneWidget);
      expect(find.text('Outflow ₹92,500'), findsOneWidget);
    });

    testWidgets('weekday / day pickers per frequency @$w', (
      WidgetTester tester,
    ) async {
      await pumpContracts(
        tester,
        initial: newLoan,
        width: width,
        seed: _oneBorrower(),
      );
      await goToStep(tester, _flow, 'amount');
      await typeInto(tester, 'sanctioned_field', '10000');
      await goToStep(tester, _flow, 'schedule');
      // Weekly by default, today's weekday (Tue) pre-selected.
      expect(find.byKey(k('weekday_picker')), findsOneWidget);
      expect(
        tester.widget<ChoiceChip>(find.byKey(k('weekday_2'))).selected,
        isTrue,
      );
      expect(find.textContaining('Tue, 14 Nov 2023'), findsOneWidget);
      await tester.tap(find.byKey(k('weekday_5')));
      await tester.pump();
      expect(find.textContaining('Fri, 10 Nov 2023'), findsOneWidget);

      await tester.tap(find.text('Monthly'));
      await tester.pump();
      expect(find.byKey(k('weekday_picker')), findsNothing);
      expect(find.byKey(k('month_day_picker')), findsOneWidget);
      expect(find.text('Day 7'), findsOneWidget); // today's day
      expect(find.textContaining('Thu, 7 Dec 2023'), findsOneWidget);

      await tester.tap(find.text('Daily'));
      await tester.pump();
      expect(find.byKey(k('month_day_picker')), findsNothing);
      expect(find.byKey(k('daily_note')), findsOneWidget);
      expect(find.textContaining('Wed, 8 Nov 2023'), findsOneWidget);
    });

    testWidgets('no overflow at 1.3x @$w', (WidgetTester tester) async {
      await pumpContracts(
        tester,
        initial: newLoan,
        width: width,
        height: 900,
        textScale: 1.3,
        seed: _oneBorrower(),
      );
      await goToStep(tester, _flow, 'amount');
      await typeInto(tester, 'sanctioned_field', '100000');
      await goToStep(tester, _flow, 'schedule');
      await typeInto(tester, 'installment_field', '10000');
      await goToStep(tester, _flow, 'review');
      expect(tester.takeException(), isNull);
      expect(find.text('Create & disburse ₹1,00,000'), findsOneWidget);
    });
  }

  testWidgets('a new loan from a profile skips the borrower page', (
    WidgetTester tester,
  ) async {
    await pumpContracts(tester, initial: newLoan, seed: _oneBorrower());
    expect(_page('type'), findsOneWidget);
    expect(stepCounter(tester), 'Step 1 of 6');
    await tapNext(tester);
    expect(_page('kind'), findsOneWidget);
    expect(stepCounter(tester), 'Step 2 of 6');
  });

  testWidgets('without a borrower id the borrower page shows and blocks', (
    WidgetTester tester,
  ) async {
    await pumpContracts(
      tester,
      initial: '/contracts/new',
      seed: _oneBorrower(),
    );
    expect(stepCounter(tester), 'Step 1 of 7');
    await tapNext(tester);
    expect(_page('borrower'), findsOneWidget);
    await tapNext(tester);
    expect(_page('borrower'), findsOneWidget);
    expect(find.text('Choose a borrower.'), findsOneWidget);
  });

  testWidgets('a preset borrower that does not resolve shows the borrower '
      'page', (WidgetTester tester) async {
    await pumpContracts(
      tester,
      initial: '/contracts/new?borrowerId=gone',
      seed: _oneBorrower(),
    );
    await tapNext(tester);
    expect(_page('borrower'), findsOneWidget);
    await tapNext(tester);
    expect(find.text('Choose a borrower.'), findsOneWidget);
  });

  testWidgets('upfront ↔ interest keeps both drafts', (
    WidgetTester tester,
  ) async {
    await pumpContracts(tester, initial: newLoan, seed: _oneBorrower());
    await goToStep(tester, _flow, 'amount');
    await typeInto(tester, 'sanctioned_field', '50000');
    await typeInto(tester, 'upfront_flat_field', '5000');
    await tester.tap(find.byKey(k('step_flow_back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(k('kind_interest')));
    await tester.pump();
    await tapNext(tester);
    expect(find.byKey(k('interest_rate_field')), findsOneWidget);
    await typeInto(tester, 'interest_rate_field', '2');
    await tester.tap(find.byKey(k('step_flow_back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(k('kind_upfront')));
    await tester.pump();
    await tapNext(tester);
    expect(find.text('₹45,000'), findsWidgets); // 50,000 − 5,000 kept
    expect(find.text('Outflow ₹45,000'), findsOneWidget);
  });

  testWidgets('cycles, maturity and every preview row', (
    WidgetTester tester,
  ) async {
    await pumpContracts(tester, initial: newLoan, seed: _oneBorrower());
    await goToStep(tester, _flow, 'amount');
    await typeInto(tester, 'sanctioned_field', '100000');
    await goToStep(tester, _flow, 'schedule');
    expect(find.byKey(k('schedule_preview')), findsNothing);
    await typeInto(tester, 'installment_field', '30000');
    expect(find.text('4 cycles'), findsOneWidget);
    expect(find.byKey(k('preview_row_1')), findsOneWidget);
    expect(find.byKey(k('preview_row_3')), findsOneWidget);
    expect(find.byKey(k('preview_row_4')), findsOneWidget);
    expect(find.byKey(k('preview_row_5')), findsNothing);
    expect(find.text('₹30,000'), findsNWidgets(3));
    expect(find.byKey(k('preview_more')), findsNothing);
    expect(find.text('Maturity 5 Dec 2023'), findsOneWidget);
    expect(
      find.text('Outflow ₹1,00,000 · 3 × ₹30,000 + last ₹10,000'),
      findsOneWidget,
    );
    expect(
      find.text('4 instalments: 3 × ₹30,000 + last ₹10,000'),
      findsOneWidget,
    );
  });

  testWidgets('inline errors from validateContractTerms', (
    WidgetTester tester,
  ) async {
    await pumpContracts(tester, initial: newLoan, seed: _oneBorrower());
    await goToStep(tester, _flow, 'amount');
    await tapNext(tester);
    expect(_page('amount'), findsOneWidget);
    expect(
      find.text('Sanctioned amount must be more than ₹0.'),
      findsOneWidget,
    );
    await typeInto(tester, 'sanctioned_field', '10000');
    await typeInto(tester, 'upfront_flat_field', '10000');
    expect(
      find.text('Upfront interest must be less than the sanctioned amount.'),
      findsOneWidget,
    );
    await typeInto(tester, 'upfront_flat_field', '0');
    await tapNext(tester);
    expect(_page('schedule'), findsOneWidget);
    await tapNext(tester);
    expect(
      find.text('Installment amount must be more than ₹0.'),
      findsOneWidget,
    );
    await typeInto(tester, 'installment_field', '20000');
    expect(
      find.text('Installment amount cannot exceed the sanctioned amount.'),
      findsOneWidget,
    );
  });

  testWidgets('review edit round-trip', (WidgetTester tester) async {
    await pumpContracts(tester, initial: newLoan, seed: _oneBorrower());
    await goToStep(tester, _flow, 'amount');
    await typeInto(tester, 'sanctioned_field', '100000');
    await goToStep(tester, _flow, 'schedule');
    await typeInto(tester, 'installment_field', '10000');
    await goToStep(tester, _flow, 'review');
    expect(find.byKey(k('review_net')), findsOneWidget);
    expect(find.text('Create & disburse ₹1,00,000'), findsOneWidget);

    await tester.ensureVisible(find.byKey(k('review_edit_loan')));
    await tester.tap(find.byKey(k('review_edit_loan')));
    await tester.pumpAndSettle();
    expect(_page('amount'), findsOneWidget);
    await typeInto(tester, 'upfront_flat_field', '4000');
    await tapNext(tester);
    expect(_page('review'), findsOneWidget);
    expect(find.text('Create & disburse ₹96,000'), findsOneWidget);
    expect(find.text('Outflow ₹96,000 · 10 × ₹10,000'), findsOneWidget);
  });

  testWidgets('review edit walks to a page that became invalid', (
    WidgetTester tester,
  ) async {
    await pumpContracts(tester, initial: newLoan, seed: _oneBorrower());
    await goToStep(tester, _flow, 'amount');
    await typeInto(tester, 'sanctioned_field', '100000');
    await goToStep(tester, _flow, 'schedule');
    await typeInto(tester, 'installment_field', '50000');
    await goToStep(tester, _flow, 'review');
    await tester.ensureVisible(find.byKey(k('review_edit_loan')));
    await tester.tap(find.byKey(k('review_edit_loan')));
    await tester.pumpAndSettle();
    await typeInto(tester, 'sanctioned_field', '20000');
    await tapNext(tester);
    // The ₹50,000 installment now exceeds the ₹20,000 sanctioned.
    expect(_page('schedule'), findsOneWidget);
    expect(
      find.text('Installment amount cannot exceed the sanctioned amount.'),
      findsOneWidget,
    );
  });

  testWidgets('switching to existing after typing asks first', (
    WidgetTester tester,
  ) async {
    await pumpContracts(tester, initial: newLoan, seed: _oneBorrower());
    await goToStep(tester, _flow, 'amount');
    await typeInto(tester, 'sanctioned_field', '100000');
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(k('step_flow_back')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(k('loan_type_existing')));
    await tester.pumpAndSettle();
    expect(find.text('Switch to Existing loan?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(_page('type'), findsOneWidget);
    await tester.tap(find.byKey(k('loan_type_existing')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(k('switch_loan_type_confirm')));
    await pumpFrames(tester);
    expect(find.byType(OnboardContractScreen), findsOneWidget);
  });

  testWidgets('a backdated start date moves the disbursement and the '
      'schedule', (WidgetTester tester) async {
    final db = await pumpContracts(
      tester,
      initial: newLoan,
      seed: _oneBorrower(),
    );
    await goToStep(tester, _flow, 'amount');
    await typeInto(tester, 'sanctioned_field', '100000');
    await goToStep(tester, _flow, 'schedule');
    // Start: Mon 6 Nov 2023 (yesterday) → Monday collections.
    await tester.tap(find.byKey(k('disbursed_on_field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('6'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await typeInto(tester, 'installment_field', '10000');
    expect(find.textContaining('Mon, 13 Nov 2023'), findsWidgets);
    await submitFlow(tester, _flow, k('create_contract_submit'));
    await pumpFrames(tester);
    final c = (await tester.runAsync(
      () => db.collection('companies/$kCid/contracts').get(),
    ))!.docs.single.data();
    expect(c['disbursedOn'], '2023-11-06');
    expect(c['firstDueDate'], '2023-11-13');
  });

  testWidgets('Review names the payout date: today, or the backdated day', (
    WidgetTester tester,
  ) async {
    await pumpContracts(tester, initial: newLoan, seed: _oneBorrower());
    await goToStep(tester, _flow, 'amount');
    await typeInto(tester, 'sanctioned_field', '100000');
    await goToStep(tester, _flow, 'schedule');
    await typeInto(tester, 'installment_field', '10000');
    await showStep(tester, 'review');
    expect(find.text('Paid out today'), findsOneWidget);
    expect(_reviewRow('Loan start date', '7 Nov 2023'), findsOneWidget);

    await showStep(tester, 'schedule');
    await tester.tap(find.byKey(k('disbursed_on_field')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.text('6'),
      ),
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await showStep(tester, 'review');
    expect(find.text('Paid out today'), findsNothing);
    expect(find.text('Paid out on 6 Nov 2023'), findsOneWidget);
    expect(_reviewRow('Loan start date', '6 Nov 2023'), findsOneWidget);
  });

  testWidgets('create & disburse: one batch, then the contract page', (
    WidgetTester tester,
  ) async {
    final db = await pumpContracts(
      tester,
      initial: newLoan,
      seed: _oneBorrower(),
    );
    await goToStep(tester, _flow, 'amount');
    await typeInto(tester, 'sanctioned_field', '100000');
    await typeInto(tester, 'upfront_flat_field', '7000');
    await goToStep(tester, _flow, 'schedule');
    await typeInto(tester, 'installment_field', '10000');
    await goToStep(tester, _flow, 'details');
    await tester.tap(find.byKey(k('purpose_Shop stock')));
    await tester.pump();
    await submitFlow(tester, _flow, k('create_contract_submit'));
    await pumpFrames(tester);

    final contracts = await tester.runAsync(
      () => db.collection('companies/$kCid/contracts').get(),
    );
    expect(contracts!.docs, hasLength(1));
    final c = contracts.docs.single.data();
    expect(c['loanNo'], 4); // cached nextLoanNo 3 + 1
    expect(c['netDisbursedPaise'], 9300000);
    expect(c['firstDueDate'], '2023-11-14');
    expect(c['disbursedOn'], '2023-11-07');
    expect(c['purpose'], 'Shop stock');
    expect(find.text('Loan created · ₹93,000 disbursed'), findsOneWidget);
    expect(find.byKey(k('loan_summary_header')), findsOneWidget);
    await openLoanTab(tester, 'Schedule');
    expect(find.text('Installment 10'), findsOneWidget);
  });

  testWidgets('a collector is sent away', (WidgetTester tester) async {
    await pumpContracts(tester, initial: newLoan, role: Role.collector);
    await pumpFrames(tester);
    expect(find.text('Home'), findsOneWidget);
    expect(_page('type'), findsNothing);
    expect(find.text('Only owners can create loans.'), findsOneWidget);
  });
}
