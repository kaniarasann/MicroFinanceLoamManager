import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_widget_harness.dart';

/// Sprint 11d (Task 50 C, extra finding 1): the rate sheet's header shows
/// the rate in effect for the running period, plus the next scheduled
/// change; the preview still compares against the rate that would
/// otherwise apply on the chosen date.
void main() {
  // ₹10,000 at 2% a week, first due Tue 15 Dec; ₹400 paid on 8 Dec, so
  // principal is ₹9,800. 1.5% is scheduled from 22 Dec.
  final today = day(2026, 12, 8);
  final loan = interestLoan(
    weekday: 2,
    firstDue: day(2026, 12, 15),
    disbursedOn: today,
  );
  final txs = <LedgerTransaction>[
    itx('tx-d', 10000, today, type: TxType.disbursement),
    itx('p1', 400, today),
  ];

  Finder inKey(String key, String text) => find.descendant(
    of: find.byKey(k(key)),
    matching: find.text(text),
    matchRoot: true,
  );

  Future<void> tap(WidgetTester t, String key) async {
    final f = find.byKey(k(key));
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await pumpFrames(t);
  }

  for (final width in <double>[400, 1200]) {
    testWidgets('header: running 2.00% · 1.50% from 22 Dec; preview vs the '
        'chosen date\'s rate @${width.toInt()}', (WidgetTester t) async {
      await pumpInterest(
        t,
        contract: loan,
        today: today,
        txs: txs,
        width: width,
        actions: FakeEventActions(),
        events: <ContractEvent>[
          ownerEvent(
            'r1',
            ContractEventType.rateChange,
            today,
            from: day(2026, 12, 22),
            before: 200,
            after: 150,
          ),
        ],
      );
      await tap(t, 'action_bar_overflow');
      await tap(t, 'menu_change_rate');
      expect(
        inKey('rate_current', 'Current 2.00% per week · 1.50% from 22 Dec'),
        findsOne,
      );
      // 22 Dec is selected: 1.5% would otherwise apply (₹147 on ₹9,800).
      await typeInto(t, 'rate_new', '1');
      expect(find.text('Interest from 22 Dec ₹98 instead of ₹147'), findsOne);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('header: no upcoming change → just the running rate', (
    WidgetTester t,
  ) async {
    await pumpInterest(
      t,
      contract: loan,
      today: today,
      txs: txs,
      actions: FakeEventActions(),
    );
    await tap(t, 'action_bar_overflow');
    await tap(t, 'menu_change_rate');
    expect(inKey('rate_current', 'Current 2.00% per week'), findsOne);
  });
}
