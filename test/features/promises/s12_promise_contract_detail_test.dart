import 'package:flutter_test/flutter_test.dart';

import '../../domain/ledger/promise_fixtures.dart';
import '../contracts/contract_test_support.dart';
import '../contracts/loan_detail_test_helpers.dart';
import '../payments/payment_widget_harness.dart';

// Sprint 4 Task 7 (B-4): the Stitch loan (c1, Loan #04) on Sun 3 Dec 2023
// is ₹14,000 overdue. With an open promise for ₹14,000 by 5 Dec the loan
// detail shows the promise card (Task 8; Task 7 had a banner here) instead
// of the overdue banner, and its held rows read "Promised · 5 Dec".

LedgerSeed _seed({required int amountRs}) {
  final seed = stitchSeed();
  seed.promises.add(
    promiseDoc(
      'pr1',
      contractId: 'c1',
      amount: rs(amountRs),
      recordedOn: kStitchToday,
      promisedOn: d(2023, 12, 5),
      loanNo: 4,
    ),
  );
  return seed;
}

void main() {
  testWidgets('no promise: overdue banner, no promise banner (F-4)', (
    WidgetTester tester,
  ) async {
    await pumpPayments(tester, initial: '/contracts/c1');
    await pumpFrames(tester);
    expect(find.byKey(k('overdue_banner')), findsOneWidget);
    expect(find.byKey(k('promise_card')), findsNothing);
  });

  for (final width in <double>[360, 1024]) {
    for (final scale in <double>[1, 1.3]) {
      final w = width.toInt();
      testWidgets('full hold: Promised banner and rows @$w ×$scale', (
        WidgetTester tester,
      ) async {
        await pumpPayments(
          tester,
          initial: '/contracts/c1',
          width: width,
          seed: _seed(amountRs: 14000),
          textScale: scale,
        );
        await pumpFrames(tester);
        expect(find.byKey(k('overdue_banner')), findsNothing);
        final card = find.byKey(k('promise_card'));
        expect(card, findsOneWidget);
        expect(find.text('Promised ₹14,000 for 5 Dec'), findsOneWidget);
        // The held rows are on the Schedule tab.
        await openLoanTab(tester, 'Schedule');
        expect(
          find.descendant(
            of: find.byKey(k('row_4')),
            matching: find.textContaining('Promised · 5 Dec'),
          ),
          findsWidgets,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('partial hold: the rest stays overdue', (
    WidgetTester tester,
  ) async {
    await pumpPayments(
      tester,
      initial: '/contracts/c1',
      seed: _seed(amountRs: 4000),
    );
    await pumpFrames(tester);
    // Overdue ranks above the promise; the card is one tap away.
    expect(find.byKey(k('overdue_banner')), findsOneWidget);
    await expandNotices(tester);
    expect(find.byKey(k('promise_card')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(k('overdue_banner')),
        matching: find.textContaining('₹10,000 · '),
      ),
      findsOneWidget,
    );
  });
}
