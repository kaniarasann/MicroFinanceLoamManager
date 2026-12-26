import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../../domain/ledger/ledger_fixtures.dart' show d;
import 'borrower_test_support.dart';
import 'borrowers_screen_test.dart' show k, pumpBorrowers, pumpFrames;
import 'profile_test_helpers.dart';

/// The list fixture plus Loan #09 for Anita (b1), cancelled as entered by
/// mistake (nothing paid; its docs are inactive).
LedgerSeed withCancelled() {
  final seed = listFixture();
  final c9 =
      contractFor(
        'b1',
        'c9',
        loanNo: 9,
        sanctionedRs: 20000,
        installmentRs: 2000,
        firstDue: d(2023, 10, 31),
        status: ContractStatus.cancelled,
      ).copyWith(
        cancelledBy: kOwnerUid,
        cancelledByName: 'Ravi',
        cancelledReason: 'Entered by mistake',
      );
  seed.contracts.add(c9);
  seed.transactions.add(
    txFor(c9, 't-c9-disb', 20000, d(2023, 10, 24), type: TxType.disbursement),
  );
  return seed;
}

Future<void> openAnita(WidgetTester tester) async {
  await tester.tap(find.byKey(k('borrower_row_b1')));
  await tester.pumpAndSettle();
  await pumpFrames(tester);
}

void main() {
  for (final w in <double>[400, 1024]) {
    testWidgets('Cancelled (N) section lists the cancelled loan only; Active, '
        'Closed and the figures ignore it @$w', (WidgetTester tester) async {
      await pumpBorrowers(tester, width: w, seed: withCancelled());
      await openAnita(tester);
      expect(find.text('Active (2)'), findsOneWidget);
      expect(find.text('Closed loans (1)'), findsOneWidget);
      expect(find.text('Cancelled (1)'), findsOneWidget);
      expect(find.textContaining(RegExp('^Loan #09 · ₹')), findsNothing);

      // Attempt 2: the Ledger leaves the cancelled loan's entries out.
      await expandProfileSection(tester, 'ledger_section');
      expect(find.byKey(k('ledger_t-c2-rev')), findsOneWidget);
      expect(find.byKey(k('ledger_t-c9-disb')), findsNothing);
      expect(find.byKey(k('ledger_t-c1-disb')), findsOneWidget);
      await expandProfileSection(tester, 'ledger_section'); // close again

      await expandProfileSection(tester, 'closed_section');
      expect(find.textContaining(RegExp('^Loan #09 · ₹')), findsNothing);
      expect(find.byKey(k('closed_card_c3')), findsOneWidget);
      await expandProfileSection(tester, 'closed_section'); // close again

      await expandProfileSection(tester, 'cancelled_section');
      expect(find.byKey(k('cancelled_card_c9')), findsOneWidget);
      expect(find.textContaining(RegExp('^Loan #09 · ₹')), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Reason: Entered by mistake'), findsOneWidget);
      expect(find.text('Sanctioned ₹20,000'), findsOneWidget);
      expect(find.byKey(k('closed_card_c3')), findsNothing);

      // Lifetime lent (Details) leaves the ₹20,000 cancelled loan out.
      await openProfileTab(tester, 'Details');
      expect(find.text('₹1,80,000'), findsOneWidget);
      await openProfileTab(tester, 'Loans');

      await tester.ensureVisible(find.byKey(k('cancelled_card_c9')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(k('cancelled_card_c9')));
      await tester.pumpAndSettle();
      expect(find.byKey(k('contract_detail_c9')), findsOneWidget);
    });
  }

  testWidgets('no cancelled loan: no Cancelled section', (
    WidgetTester tester,
  ) async {
    await pumpBorrowers(tester, width: 400, seed: listFixture());
    await openAnita(tester);
    expect(find.textContaining('Cancelled ('), findsNothing);
    expect(find.byKey(k('cancelled_section')), findsNothing);
    expect(find.text('Closed loans (1)'), findsOneWidget);
  });

  testWidgets('the sections survive 360dp at text scale 1.3× (labels are '
      'not cut)', (WidgetTester tester) async {
    await pumpBorrowers(
      tester,
      width: 360,
      seed: withCancelled(),
      textScale: 1.3,
    );
    await openAnita(tester);
    expect(tester.takeException(), isNull);
    final title = find.text('Cancelled (1)');
    expect(title, findsOneWidget);
    // The title renders in full (not ellipsised).
    final text = tester.renderObject<RenderParagraph>(title);
    expect(text.didExceedMaxLines, isFalse);
    await expandProfileSection(tester, 'cancelled_section');
    expect(find.byKey(k('cancelled_card_c9')), findsOneWidget);
    final header = tester.getSize(
      find.ancestor(of: title, matching: find.byType(InkWell)).first,
    );
    expect(header.height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });
}
