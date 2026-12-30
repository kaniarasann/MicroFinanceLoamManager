import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/loan_review_card.dart';

import '../../helpers/step_flow_driver.dart';
import 'contract_test_support.dart';
import 'contract_widget_harness.dart';

// Today: Tue 7 Nov 2023 (fixtureClock). Weekly defaults to Tuesdays, so the
// first due date is Tue 14 Nov 2023.
const String _newLoan = '/contracts/new?borrowerId=b1';

LedgerSeed _oneBorrower() => LedgerSeed()..borrowers.add(anita());

/// (width, text scale) variants: compact at 1.3× and expanded at 1×.
const List<(double, double)> _variants = <(double, double)>[
  (400, 1),
  (400, 1.3),
  (1200, 1),
];

Future<FakeFirebaseFirestore> _pumpInterest(
  WidgetTester tester, {
  double width = 400,
  double textScale = 1,
}) async {
  final db = await pumpContracts(
    tester,
    initial: _newLoan,
    width: width,
    textScale: textScale,
    seed: _oneBorrower(),
  );
  await _tapKind(tester, 'Interest per period');
  return db;
}

/// Picks the interest kind on its page, then shows the amount page.
Future<void> _tapKind(WidgetTester tester, String label) async {
  await showStep(tester, 'kind');
  await tester.tap(
    find.descendant(
      of: find.byKey(k('contract_kind_choice')),
      matching: find.text(label),
    ),
  );
  await tester.pump();
  await showStep(tester, 'amount');
}

/// Walks to the Review and taps Create & disburse.
Future<void> _submit(WidgetTester tester) async {
  await showStep(tester, 'review');
  await _tapKey(tester, 'create_contract_submit');
}

/// A Review card holding both [label] and [value].
Finder _reviewRow(String label, String value) => find.byWidgetPredicate(
  (Widget w) =>
      w is LoanReviewCard &&
      w.rows.any(((String, String?) r) => r.$1 == label && r.$2 == value),
);

/// A Review card with a row labelled [label].
Finder _reviewLabel(String label) => find.byWidgetPredicate(
  (Widget w) =>
      w is LoanReviewCard && w.rows.any(((String, String?) r) => r.$1 == label),
);

/// [text] inside the upfront schedule preview card.
Finder _inPreview(String text) => find.descendant(
  of: find.byKey(k('schedule_preview')),
  matching: find.text(text),
);

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(k(key)));
  await tester.tap(find.byKey(k(key)));
  await tester.pump();
}

Future<Map<String, dynamic>> _onlyContract(
  WidgetTester tester,
  FakeFirebaseFirestore db,
) async {
  final snap = await tester.runAsync(
    () => db.collection('companies/$kCid/contracts').get(),
  );
  expect(snap!.docs, hasLength(1));
  return snap.docs.single.data();
}

String _split(int seq, WidgetTester tester) =>
    tester.widget<Text>(find.byKey(k('interest_preview_split_$seq'))).data!;

void main() {
  testWidgets('interest Review: the input labels and the repayment terms', (
    WidgetTester tester,
  ) async {
    await _pumpInterest(tester);
    await typeInto(tester, 'sanctioned_field', '10000');
    await typeInto(tester, 'interest_rate_field', '2');
    await typeInto(tester, 'upfront_flat_field', '200');
    await showStep(tester, 'review');
    expect(_reviewRow('Principal', '₹10,000'), findsOneWidget);
    expect(_reviewRow('Processing fee', '₹200'), findsOneWidget);
    expect(_reviewRow('Repayment style', 'Open-ended'), findsOneWidget);
    expect(_reviewLabel('Principal per period'), findsNothing);
    expect(_reviewLabel('Sanctioned'), findsNothing);
    expect(_reviewLabel('Fee'), findsNothing);
    expect(_reviewLabel('Interest'), findsNothing); // the kind sits on page 2

    await showStep(tester, 'amount');
    await tester.ensureVisible(find.text('Fixed principal + interest'));
    await tester.tap(find.text('Fixed principal + interest'));
    await tester.pump();
    await typeInto(tester, 'principal_per_period_field', '1000');
    await showStep(tester, 'review');
    expect(
      _reviewRow('Repayment style', 'Fixed principal + interest'),
      findsOneWidget,
    );
    expect(_reviewRow('Principal per period', '₹1,000'), findsOneWidget);
  });

  for (final (width, scale) in _variants) {
    final tag = '@${width.toInt()} ×$scale';

    testWidgets('open-ended ₹10,000 at 2% weekly: helper, preview, create '
        '$tag', (WidgetTester tester) async {
      final db = await _pumpInterest(tester, width: width, textScale: scale);
      expect(find.byKey(k('installment_field')), findsNothing);
      expect(find.byKey(k('interest_rate_field')), findsOneWidget);

      await typeInto(tester, 'sanctioned_field', '10000');
      await typeInto(tester, 'interest_rate_field', '2.00');
      expect(
        find.text('₹200 interest due every week · principal repaid any time'),
        findsOneWidget,
      );
      expect(find.text('Net cash handover ₹10,000'), findsOneWidget);

      await showStep(tester, 'schedule');
      // The 3-period preview: Tue 14, 21, 28 Nov; ₹200 interest each.
      expect(find.byKey(k('interest_preview')), findsOneWidget);
      for (var i = 1; i <= 3; i++) {
        expect(_split(i, tester), '₹200 interest · ₹0 principal');
      }
      expect(find.byKey(k('interest_preview_row_4')), findsNothing);
      expect(find.text('Tue, 14 Nov'), findsOneWidget);
      expect(find.text('Tue, 28 Nov'), findsOneWidget);
      expect(find.text('2% per period · Processing fee ₹0'), findsOneWidget);
      expect(find.text('Principal repaid any time'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _submit(tester);
      await pumpFrames(tester);

      final c = await _onlyContract(tester, db);
      expect(c['kind'], 'interest');
      expect(c['interestRateBps'], 200);
      expect(c['repaymentStyle'], 'openEnded');
      expect(c['frequency'], 'weekly');
      expect(c['preferredWeekday'], 2);
      expect(c['firstDueDate'], '2023-11-14');
      expect(c['netDisbursedPaise'], 1000000);
      expect(c['loanNo'], 4);
      expect(find.text('Loan created · ₹10,000 disbursed'), findsOneWidget);
    });

    testWidgets('fixed ₹1,000 per period with a ₹200 fee $tag', (
      WidgetTester tester,
    ) async {
      final db = await _pumpInterest(tester, width: width, textScale: scale);
      await typeInto(tester, 'sanctioned_field', '10000');
      await typeInto(tester, 'interest_rate_field', '2');
      await tester.ensureVisible(find.text('Fixed principal + interest'));
      await tester.tap(find.text('Fixed principal + interest'));
      await tester.pump();
      await typeInto(tester, 'principal_per_period_field', '1000');
      // 10 Tuesdays from 14 Nov 2023: the last is 16 Jan 2024.
      expect(find.text('10 periods · last due 16 Jan 2024'), findsOneWidget);
      await typeInto(tester, 'upfront_flat_field', '200');
      expect(find.text('Net cash handover ₹9,800'), findsOneWidget);

      await showStep(tester, 'schedule');
      expect(find.text('10 periods · last due 16 Jan 2024'), findsOneWidget);

      expect(_split(1, tester), '₹200 interest · ₹1,000 principal');
      expect(_split(2, tester), '₹180 interest · ₹1,000 principal');
      expect(_split(3, tester), '₹160 interest · ₹1,000 principal');
      expect(find.text('₹1,200'), findsOneWidget);
      expect(find.text('₹1,180'), findsOneWidget);
      expect(find.text('₹1,160'), findsOneWidget);
      expect(find.text('2% per period · Processing fee ₹200'), findsOneWidget);
      expect(find.text('Outflow ₹9,800 · first due ₹1,200'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _submit(tester);
      await pumpFrames(tester);
      final c = await _onlyContract(tester, db);
      expect(c['kind'], 'interest');
      expect(c['repaymentStyle'], 'fixedPrincipal');
      expect(c['principalPerPeriodPaise'], 100000);
      expect(c['upfrontInput'], 20000);
      expect(c['netDisbursedPaise'], 980000);
      expect(find.text('Loan created · ₹9,800 disbursed'), findsOneWidget);
    });
  }

  testWidgets('interest form: inline validation errors, nothing written', (
    WidgetTester tester,
  ) async {
    final db = await _pumpInterest(tester);
    // Save on the Review jumps back to the first page with an error.
    await _submit(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(k('new_loan_page_amount')), findsOneWidget);
    expect(find.text('Principal must be more than ₹0.'), findsOneWidget);
    expect(
      find.text('Enter a rate between 0.01% and 50% per period.'),
      findsOneWidget,
    );
    expect(find.byKey(k('interest_preview')), findsNothing);

    await typeInto(tester, 'sanctioned_field', '10000');
    await typeInto(tester, 'interest_rate_field', '60');
    expect(
      find.text('Enter a rate between 0.01% and 50% per period.'),
      findsOneWidget,
    );
    await typeInto(tester, 'interest_rate_field', '2');
    await tester.ensureVisible(find.text('Fixed principal + interest'));
    await tester.tap(find.text('Fixed principal + interest'));
    await tester.pump();
    expect(
      find.text('Principal per period must be more than ₹0.'),
      findsOneWidget,
    );
    await typeInto(tester, 'principal_per_period_field', '20000');
    expect(
      find.text('Principal per period cannot exceed the principal.'),
      findsOneWidget,
    );
    await typeInto(tester, 'upfront_flat_field', '10000');
    expect(
      find.text('Processing fee must be less than the principal.'),
      findsOneWidget,
    );
    await _submit(tester);
    await pumpFrames(tester);
    final snap = await tester.runAsync(
      () => db.collection('companies/$kCid/contracts').get(),
    );
    expect(snap!.docs, isEmpty);
  });

  testWidgets('interest helper follows the frequency (semi-monthly, custom)', (
    WidgetTester tester,
  ) async {
    await _pumpInterest(tester);
    await typeInto(tester, 'sanctioned_field', '10000');
    await typeInto(tester, 'interest_rate_field', '2');
    await showStep(tester, 'schedule');
    await _tapKey(tester, 'frequency_semiMonthly');
    // 1st and 16th: 16 Nov, 1 Dec, 16 Dec.
    expect(find.text('Thu, 16 Nov'), findsOneWidget);
    expect(find.text('Fri, 1 Dec'), findsOneWidget);
    expect(find.text('Sat, 16 Dec'), findsOneWidget);
    await showStep(tester, 'amount');
    expect(
      find.text('₹200 interest due twice a month · principal repaid any time'),
      findsOneWidget,
    );

    await showStep(tester, 'schedule');
    await _tapKey(tester, 'frequency_custom');
    await showStep(tester, 'amount');
    expect(
      find.text('₹200 interest due every 2 weeks · principal repaid any time'),
      findsOneWidget,
    );
  });

  testWidgets('switching back to Upfront interest keeps today\'s form', (
    WidgetTester tester,
  ) async {
    await _pumpInterest(tester);
    await _tapKind(tester, 'Upfront interest');
    expect(find.byKey(k('interest_rate_field')), findsNothing);
    expect(find.text('Deduction method'), findsOneWidget);
    await showStep(tester, 'schedule');
    expect(find.byKey(k('installment_field')), findsOneWidget);
  });

  for (final (width, scale) in _variants) {
    final tag = '@${width.toInt()} ×$scale';

    testWidgets('upfront semi-monthly: day chips, preview, save $tag', (
      WidgetTester tester,
    ) async {
      final db = await pumpContracts(
        tester,
        initial: _newLoan,
        width: width,
        textScale: scale,
        seed: _oneBorrower(),
      );
      await showStep(tester, 'amount');
      await typeInto(tester, 'sanctioned_field', '100000');
      await showStep(tester, 'schedule');
      await _tapKey(tester, 'frequency_semiMonthly');
      expect(find.text('1st'), findsOneWidget);
      expect(find.text('16th'), findsOneWidget);
      await typeInto(tester, 'installment_field', '30000');
      // 1st & 16th after Tue 7 Nov: 16 Nov, 1 Dec, 16 Dec, then 1 Jan.
      expect(_inPreview('Thu, 16 Nov 2023'), findsOneWidget);
      expect(_inPreview('Fri, 1 Dec 2023'), findsOneWidget);
      expect(_inPreview('Sat, 16 Dec 2023'), findsOneWidget);
      expect(_inPreview('Mon, 1 Jan 2024'), findsOneWidget);

      // Move the 1st to the 5th: 16 Nov, 5 Dec, 16 Dec, then 5 Jan.
      await _tapKey(tester, 'semi_day_0');
      await tester.pumpAndSettle();
      // The other day of the pair cannot be picked.
      expect(
        tester.widget<ChoiceChip>(find.byKey(k('day_option_16'))).onSelected,
        isNull,
      );
      await tester.tap(find.byKey(k('day_option_5')));
      await tester.pumpAndSettle();
      expect(find.text('5th'), findsOneWidget);
      expect(_inPreview('Tue, 5 Dec 2023'), findsOneWidget);
      expect(_inPreview('Fri, 5 Jan 2024'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _submit(tester);
      await pumpFrames(tester);
      final c = await _onlyContract(tester, db);
      expect(c.containsKey('kind'), isFalse);
      expect(c['frequency'], 'semimonthly');
      expect(c['scheduleMonthDays'], <int>[5, 16]);
      expect(c['firstDueDate'], '2023-11-16');
      expect(c['baseInstallmentCount'], 4);
    });

    testWidgets('upfront custom: every N weeks on a weekday $tag', (
      WidgetTester tester,
    ) async {
      final db = await pumpContracts(
        tester,
        initial: _newLoan,
        width: width,
        textScale: scale,
        seed: _oneBorrower(),
      );
      await showStep(tester, 'amount');
      await typeInto(tester, 'sanctioned_field', '100000');
      await showStep(tester, 'schedule');
      await _tapKey(tester, 'frequency_custom');
      expect(find.byKey(k('every_n_weeks_picker')), findsOneWidget);
      expect(find.text('Every 2 weeks'), findsOneWidget); // default
      await _tapKey(tester, 'weekday_1');
      await typeInto(tester, 'installment_field', '30000');
      // Mondays every 2 weeks from Mon 13 Nov: 27 Nov, 11 Dec, 25 Dec.
      expect(_inPreview('Mon, 13 Nov 2023'), findsOneWidget);
      expect(_inPreview('Mon, 27 Nov 2023'), findsOneWidget);
      expect(_inPreview('Mon, 11 Dec 2023'), findsOneWidget);
      expect(_inPreview('Mon, 25 Dec 2023'), findsOneWidget);

      await _tapKey(tester, 'every_n_weeks_picker');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Every 3 weeks').last);
      await tester.pumpAndSettle();
      expect(_inPreview('Mon, 4 Dec 2023'), findsOneWidget);
      expect(_inPreview('Mon, 25 Dec 2023'), findsOneWidget);
      expect(_inPreview('Mon, 15 Jan 2024'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _submit(tester);
      await pumpFrames(tester);
      final c = await _onlyContract(tester, db);
      expect(c['frequency'], 'custom');
      expect(c['everyNWeeks'], 3);
      expect(c['preferredWeekday'], 1);
      expect(c['firstDueDate'], '2023-11-13');
      expect(c.containsKey('scheduleMonthDays'), isFalse);
    });
  }

  // Fix pass (attempt 2), device observation: typing "10000" into the
  // interest Principal the first time must give ₹10,000, never 1,00,000.
  // The field starts empty (the "0" is only a hint), also after switching
  // Upfront → Interest.
  testWidgets('interest Principal starts empty; typing 10000 gives 10,000', (
    WidgetTester tester,
  ) async {
    await pumpContracts(tester, initial: _newLoan, seed: _oneBorrower());
    await showStep(tester, 'amount');
    TextField principal() => tester.widget<TextField>(
      find.descendant(
        of: find.byKey(k('sanctioned_field')),
        matching: find.byType(TextField),
      ),
    );
    expect(principal().controller!.text, isEmpty);
    await _tapKind(tester, 'Interest per period');
    expect(principal().controller!.text, isEmpty);
    expect(principal().decoration!.hintText, '0');
    await tester.tap(find.byKey(k('sanctioned_field')));
    await tester.pump();
    // One key at a time, the way the keyboard sends it.
    for (final ch in '10000'.split('')) {
      await typeInto(
        tester,
        'sanctioned_field',
        '${principal().controller!.text}$ch',
      );
    }
    expect(principal().controller!.text, '10,000');
    // Back to Upfront and again to Interest keeps the same amount.
    await _tapKind(tester, 'Upfront interest');
    await _tapKind(tester, 'Interest per period');
    expect(principal().controller!.text, '10,000');
  });
}
