// Tester (Sprint 11c): extra create-screen cases not covered by the team's
// s11c_create_interest_screen_test.dart.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/step_flow_driver.dart';
import 'contract_test_support.dart';
import 'contract_widget_harness.dart';

// Today: Tue 7 Nov 2023 (fixtureClock).
const String _newLoan = '/contracts/new?borrowerId=b1';
const String _rateError = 'Enter a rate between 0.01% and 50% per period.';

LedgerSeed _oneBorrower() => LedgerSeed()..borrowers.add(anita());

Future<FakeFirebaseFirestore> _pump(
  WidgetTester tester, {
  double width = 400,
  double textScale = 1,
}) => pumpContracts(
  tester,
  initial: _newLoan,
  width: width,
  textScale: textScale,
  seed: _oneBorrower(),
);

/// Picks the interest kind on its page, then shows the amount page.
Future<void> _tapKind(WidgetTester tester, String label) async {
  await showStep(tester, 'kind');
  final f = find.descendant(
    of: find.byKey(k('contract_kind_choice')),
    matching: find.text(label),
  );
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pump();
  await showStep(tester, 'amount');
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(k(key)));
  await tester.tap(find.byKey(k(key)));
  await tester.pump();
}

String _fieldText(WidgetTester tester, String key) => tester
    .widget<EditableText>(
      find.descendant(
        of: find.byKey(k(key)),
        matching: find.byType(EditableText),
      ),
    )
    .controller
    .text;

void main() {
  testWidgets('Upfront → Interest → Upfront keeps the typed upfront form', (
    WidgetTester tester,
  ) async {
    await _pump(tester);
    await showStep(tester, 'amount');
    await typeInto(tester, 'sanctioned_field', '100000');
    await showStep(tester, 'schedule');
    await typeInto(tester, 'installment_field', '30000');
    final before = find
        .descendant(
          of: find.byKey(k('schedule_preview')),
          matching: find.byType(Text),
        )
        .evaluate()
        .map((Element e) => (e.widget as Text).data)
        .toList();
    expect(before, isNotEmpty);

    await _tapKind(tester, 'Interest per period');
    await showStep(tester, 'schedule');
    expect(find.byKey(k('installment_field')), findsNothing);
    await _tapKind(tester, 'Upfront interest');

    expect(_fieldText(tester, 'sanctioned_field'), contains('1,00,000'));
    await showStep(tester, 'schedule');
    expect(_fieldText(tester, 'installment_field'), contains('30,000'));
    final after = find
        .descendant(
          of: find.byKey(k('schedule_preview')),
          matching: find.byType(Text),
        )
        .evaluate()
        .map((Element e) => (e.widget as Text).data)
        .toList();
    expect(after, before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rate bounds: 0 and 50.01 rejected, 50 and 0.01 accepted, '
      'a 3rd decimal cannot be typed', (WidgetTester tester) async {
    await _pump(tester);
    await _tapKind(tester, 'Interest per period');
    await typeInto(tester, 'sanctioned_field', '10000');

    await typeInto(tester, 'interest_rate_field', '0');
    expect(find.text(_rateError), findsOneWidget);
    await showStep(tester, 'schedule');
    expect(find.byKey(k('interest_preview')), findsNothing);
    await showStep(tester, 'amount');

    await typeInto(tester, 'interest_rate_field', '50.01');
    expect(find.text(_rateError), findsOneWidget);
    await showStep(tester, 'schedule');
    expect(find.byKey(k('interest_preview')), findsNothing);
    await showStep(tester, 'amount');

    await typeInto(tester, 'interest_rate_field', '50');
    expect(find.text(_rateError), findsNothing);
    expect(
      find.text('₹5,000 interest due every week · principal repaid any time'),
      findsOneWidget,
    );

    await typeInto(tester, 'interest_rate_field', '0.01');
    expect(find.text(_rateError), findsNothing);
    // 0.01% of ₹10,000 = ₹1.
    expect(
      find.text('₹1 interest due every week · principal repaid any time'),
      findsOneWidget,
    );

    await typeInto(tester, 'interest_rate_field', '1.505');
    expect(_fieldText(tester, 'interest_rate_field'), '1.50');
  });

  testWidgets('fixed style: principal part > principal blocks the save', (
    WidgetTester tester,
  ) async {
    final db = await _pump(tester);
    await _tapKind(tester, 'Interest per period');
    await typeInto(tester, 'sanctioned_field', '10000');
    await typeInto(tester, 'interest_rate_field', '2');
    await tester.ensureVisible(find.text('Fixed principal + interest'));
    await tester.tap(find.text('Fixed principal + interest'));
    await tester.pump();
    await typeInto(tester, 'principal_per_period_field', '10001');
    expect(
      find.text('Principal per period cannot exceed the principal.'),
      findsOneWidget,
    );
    await showStep(tester, 'review');
    await _tapKey(tester, 'create_contract_submit');
    await pumpFrames(tester);
    final snap = await tester.runAsync(
      () => db.collection('companies/$kCid/contracts').get(),
    );
    expect(snap!.docs, isEmpty);
    // Save jumped back to the page with the error.
    await tester.pumpAndSettle();
    expect(find.byKey(k('new_loan_page_amount')), findsOneWidget);

    // Exactly the principal: one period.
    await typeInto(tester, 'principal_per_period_field', '10000');
    // Let the error text's fade-out finish.
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.text('Principal per period cannot exceed the principal.'),
      findsNothing,
    );
    expect(find.textContaining('1 period'), findsWidgets);
  });

  testWidgets('custom: Every week … Every 8 weeks, nothing above 8', (
    WidgetTester tester,
  ) async {
    await _pump(tester);
    await _tapKind(tester, 'Interest per period');
    await showStep(tester, 'schedule');
    await _tapKey(tester, 'frequency_custom');
    await _tapKey(tester, 'every_n_weeks_picker');
    await tester.pumpAndSettle();
    expect(find.text('Every week'), findsWidgets);
    expect(find.text('Every 8 weeks'), findsWidgets);
    expect(find.text('Every 9 weeks'), findsNothing);
    expect(find.text('Every 0 weeks'), findsNothing);
    await tester.tap(find.text('Every 8 weeks').last);
    await tester.pumpAndSettle();
    expect(find.text('Every 8 weeks'), findsOneWidget);
  });

  testWidgets('semi-monthly interest: pair is distinct; 31st falls on 30 Nov '
      'in the preview; saved with one loanCreated entry', (
    WidgetTester tester,
  ) async {
    final db = await _pump(tester);
    await _tapKind(tester, 'Interest per period');
    await typeInto(tester, 'sanctioned_field', '10000');
    await typeInto(tester, 'interest_rate_field', '2');
    await showStep(tester, 'schedule');
    await _tapKey(tester, 'frequency_semiMonthly');

    // Day 1 → 15 (16 is the other day and is disabled).
    await _tapKey(tester, 'semi_day_0');
    await tester.pumpAndSettle();
    expect(
      tester.widget<ChoiceChip>(find.byKey(k('day_option_16'))).onSelected,
      isNull,
    );
    await tester.tap(find.byKey(k('day_option_15')));
    await tester.pumpAndSettle();
    // Day 2 → 31 (15 now disabled).
    await _tapKey(tester, 'semi_day_1');
    await tester.pumpAndSettle();
    expect(
      tester.widget<ChoiceChip>(find.byKey(k('day_option_15'))).onSelected,
      isNull,
    );
    await tester.tap(find.byKey(k('day_option_31')));
    await tester.pumpAndSettle();

    expect(find.text('15th'), findsOneWidget);
    expect(find.text('31st'), findsOneWidget);
    expect(find.text('Wed, 15 Nov'), findsOneWidget);
    expect(find.text('Thu, 30 Nov'), findsOneWidget);
    expect(find.text('Fri, 15 Dec'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await showStep(tester, 'review');
    await _tapKey(tester, 'create_contract_submit');
    await pumpFrames(tester);
    final contracts = await tester.runAsync(
      () => db.collection('companies/$kCid/contracts').get(),
    );
    expect(contracts!.docs, hasLength(1));
    final c = contracts.docs.single.data();
    expect(c['kind'], 'interest');
    expect(c['frequency'], 'semimonthly');
    expect(c['scheduleMonthDays'], <int>[15, 31]);
    expect(c['firstDueDate'], '2023-11-15');

    final acts = await tester.runAsync(
      () => db
          .collection('companies/$kCid/activity')
          .where('type', isEqualTo: 'loanCreated')
          .get(),
    );
    expect(acts!.docs, hasLength(1));
    final meta = acts.docs.single.data()['meta'] as Map<String, dynamic>;
    expect(meta.toString(), contains('interest'));
    expect(meta.values, contains(200));
  });

  testWidgets('interest form fits 360dp at 1.3× text', (
    WidgetTester tester,
  ) async {
    await _pump(tester, width: 360, textScale: 1.3);
    await _tapKind(tester, 'Interest per period');
    await typeInto(tester, 'sanctioned_field', '10000');
    await typeInto(tester, 'interest_rate_field', '2');
    await tester.ensureVisible(find.text('Fixed principal + interest'));
    await tester.tap(find.text('Fixed principal + interest'));
    await tester.pump();
    await typeInto(tester, 'principal_per_period_field', '1000');
    expect(tester.takeException(), isNull);
    await showStep(tester, 'schedule');
    await _tapKey(tester, 'frequency_semiMonthly');
    expect(tester.takeException(), isNull);
    await showStep(tester, 'review');
    expect(tester.takeException(), isNull);
  });
}
