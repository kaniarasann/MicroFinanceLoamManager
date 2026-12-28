import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/active_contract_card.dart';

import '../../domain/ledger/interest_fixtures.dart';
import '../../domain/ledger/ledger_fixtures.dart' as up;

/// Sprint 11d (Task 50 C): the borrower profile's Active-tab card shows
/// Principal / Outstanding / Interest collected and the next period's due
/// for an interest loan, never cycles; upfront cards are unchanged.
void main() {
  // ₹10,000 at 2% a week, first due Tue 15 Dec; ₹400 paid on 8 Dec
  // (₹200 interest + ₹200 principal); 1.5% from 22 Dec.
  final today = day(2026, 12, 8);
  final loan = interestLoan(
    weekday: 2,
    firstDue: day(2026, 12, 15),
    disbursedOn: today,
  );
  final interest = projectAny(
    contract: loan,
    installments: const <Installment>[],
    transactions: <LedgerTransaction>[
      itx('tx-d', 10000, today, type: TxType.disbursement),
      itx('p1', 400, today),
    ],
    events: <ContractEvent>[
      iev(
        'r1',
        ContractEventType.rateChange,
        noonIst(today),
        from: day(2026, 12, 22),
        before: 200,
        after: 150,
      ),
    ],
    today: today,
  );

  final upfrontLoan = up.makeContract(
    id: 'u1',
    loanNo: 2,
    sanctioned: r(10000),
    installment: r(1000),
    firstDue: day(2026, 12, 15),
    weekday: 2,
  );
  final upfront = projectAny(
    contract: upfrontLoan,
    installments: up.scheduleFor(upfrontLoan),
    transactions: const <LedgerTransaction>[],
    today: today,
  );

  Future<void> pump(WidgetTester t, ContractProjection p, double width) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              ActiveContractCard(projection: p, onOpen: () {}, onRecord: () {}),
            ],
          ),
        ),
      ),
    );
    await t.pump();
  }

  Finder inKey(String key, String text) => find.descendant(
    of: find.byKey(ValueKey<String>(key)),
    matching: find.text(text),
    matchRoot: true,
  );

  for (final width in <double>[400, 1280]) {
    testWidgets('interest loan card: principal, outstanding, interest '
        'collected, next due; no cycles @${width.toInt()}', (
      WidgetTester t,
    ) async {
      await pump(t, interest, width);
      expect(t.takeException(), isNull);
      const fig = 'interest_figures_c1';
      expect(inKey(fig, 'Principal'), findsOne);
      expect(inKey(fig, '₹10,000'), findsOne);
      expect(inKey(fig, 'Outstanding'), findsOne);
      expect(inKey(fig, '₹9,800'), findsOne);
      expect(inKey(fig, 'Interest collected'), findsOne);
      expect(inKey(fig, '₹200'), findsOne);
      expect(inKey('interest_next_c1', 'Next due 22 Dec ₹147'), findsOne);
      expect(find.textContaining('cycles'), findsNothing);
      expect(find.textContaining('cleared'), findsNothing);
      expect(find.text('Sanctioned'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('upfront card unchanged @${width.toInt()}', (
      WidgetTester t,
    ) async {
      await pump(t, upfront, width);
      expect(t.takeException(), isNull);
      expect(find.text('Sanctioned'), findsOne);
      expect(find.text('Paid'), findsOne);
      expect(find.text('Remaining'), findsOne);
      expect(find.text('0% cleared'), findsOne);
      expect(find.textContaining('· 0/10 cycles'), findsOne);
      expect(find.byType(LinearProgressIndicator), findsOne);
      expect(find.textContaining('Next ₹1,000 · '), findsOne);
      expect(find.text('Record ₹1,000'), findsOne);
      expect(
        find.byKey(const ValueKey<String>('interest_figures_u1')),
        findsNothing,
      );
    });
  }
}
