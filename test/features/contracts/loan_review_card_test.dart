import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/loan_review_card.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('title, rows, an empty value and Edit', (
    WidgetTester tester,
  ) async {
    var edits = 0;
    await pumpThemed(
      tester,
      LoanReviewCard(
        title: 'Loan',
        rows: const <(String, String?)>[
          ('Sanctioned', '₹50,000'),
          ('Guarantor', null),
          ('Notes', ''),
        ],
        onEdit: () => edits++,
      ),
      width: 360,
    );
    expect(find.text('Loan'), findsOneWidget);
    expect(find.text('₹50,000'), findsOneWidget);
    expect(find.text('—'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey<String>('review_edit_loan')));
    expect(edits, 1);
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('review_edit_loan')))
          .height,
      greaterThanOrEqualTo(48),
    );
  });

  testWidgets('no Edit without a callback', (WidgetTester tester) async {
    await pumpThemed(
      tester,
      const LoanReviewCard(
        title: 'Borrower',
        rows: <(String, String?)>[('Name', 'Priya Menon')],
      ),
      width: 360,
    );
    expect(
      find.byKey(const ValueKey<String>('review_edit_borrower')),
      findsNothing,
    );
  });

  testWidgets('long values wrap at 1.3x on 360 wide', (
    WidgetTester tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpThemed(
      tester,
      LoanReviewCard(
        title: 'Schedule',
        rows: const <(String, String?)>[
          (
            'Repays',
            '20 weekly installments of ₹2,500 every Monday, from 5 Jan 2027',
          ),
          ('Paid out from', 'HDFC Bank current account ending 4321'),
        ],
        onEdit: () {},
      ),
      width: 360,
    );
    expect(tester.takeException(), isNull);
  });
}
