import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/widgets/status_pill.dart';

import '../../domain/ledger/ledger_fixtures.dart' show rs;
import '../../domain/ledger/promise_fixtures.dart';
import '../borrowers/borrowers_screen_test.dart' show pumpBorrowers;
import '../dashboard/dashboard_test_support.dart';
import '../overdue/overdue_screen_test.dart' show pumpOverdue;

// Sprint 4 Task 7 (B-4): with an open promise on c2 (Loan #05, Anita
// Sharma, ₹5,000 overdue since 31 Oct; today Tue 7 Nov 2023) the borrower
// list shows "Promised · 9 Nov" and the overdue tracker moves the loan into
// a separate labelled Promised group.

LedgerSeed _promised() {
  final seed = listFixture();
  seed.promises.add(
    promiseDoc(
      'pr1',
      contractId: 'c2',
      amount: rs(5000),
      recordedOn: kToday,
      promisedOn: d(2023, 11, 9),
      loanNo: 5,
    ),
  );
  return seed;
}

LedgerSeed _overduePromised() {
  final seed = aggregatesFixture();
  seed.promises.add(
    promiseDoc(
      'pr1',
      contractId: 'c2',
      amount: rs(5000),
      recordedOn: kToday,
      promisedOn: d(2023, 11, 9),
      loanNo: 5,
    ),
  );
  return seed;
}

void main() {
  for (final width in <double>[360, 1024]) {
    for (final scale in <double>[1, 1.3]) {
      final w = width.toInt();
      testWidgets('borrower list: Promised pill @$w ×$scale', (
        WidgetTester tester,
      ) async {
        await pumpBorrowers(
          tester,
          width: width,
          seed: _promised(),
          textScale: scale,
        );
        final pill = find.widgetWithText(StatusPill, 'Promised · 9 Nov');
        expect(pill, findsOneWidget);
        final p = tester.widget<StatusPill>(pill);
        expect(p.kind, StatusKind.upcoming);
        expect(p.icon, Icons.handshake_outlined);
        expect(find.text('Overdue 7d'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('overdue tracker: separate Promised group @$w ×$scale', (
        WidgetTester tester,
      ) async {
        await pumpOverdue(
          tester,
          width: width,
          seed: _overduePromised(),
          textScale: scale,
        );
        // Not counted as overdue …
        expect(find.byKey(k('overdue_loan_c2')), findsNothing);
        expect(find.text('All (0)'), findsOneWidget);
        expect(find.byKey(k('overdue_empty')), findsOneWidget);
        expect(find.text('Promised dues are listed below.'), findsOneWidget);
        // … and not hidden: its own labelled group with date and reason.
        await tester.ensureVisible(find.byKey(k('promised_group')));
        expect(find.text('Promised · 1'), findsOneWidget);
        final card = find.byKey(k('promised_loan_c2'));
        expect(card, findsOneWidget);
        expect(
          find.descendant(
            of: card,
            matching: find.text('Promised ₹5,000 for 9 Nov · Not at home'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: card,
            matching: find.widgetWithText(StatusPill, 'Promised · 9 Nov'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: card,
            matching: find.text('Scheduled 31 Oct 2023 · 7 days late'),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('no promise: the tracker has no Promised group (F-4)', (
    WidgetTester tester,
  ) async {
    await pumpOverdue(tester, width: 360);
    expect(find.byKey(k('promised_group')), findsNothing);
    expect(find.byKey(k('overdue_loan_c2')), findsOneWidget);
  });
}
