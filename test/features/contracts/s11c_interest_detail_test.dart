import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_widget_harness.dart';
import 'loan_detail_test_helpers.dart';

// The Section 1 reference loan (₹10,000, 2% weekly, first due Mon 7 Dec)
// viewed on Mon 28 Dec 2026 before the ₹500: 7 / 14 Dec paid, 21 Dec
// overdue 7 days (₹196), 28 Dec ₹196 upcoming. Principal ₹9,800.
final CivilDate kRefToday = day(2026, 12, 28);

/// The Stitch 11c state of the reference loan.
Future<void> pumpReference(
  WidgetTester t, {
  double width = 400,
  double textScale = 1,
  Role role = Role.owner,
  List<ContractEvent> events = const <ContractEvent>[],
  FakeEventActions? actions,
}) => pumpInterest(
  t,
  contract: interestLoan(),
  today: kRefToday,
  txs: referenceTxs(),
  events: events,
  width: width,
  textScale: textScale,
  role: role,
  actions: actions,
);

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

void main() {
  for (final (width, scale) in <(double, double)>[
    (400, 1),
    (1200, 1),
    (400, 1.3),
    (1200, 1.3),
  ]) {
    final tag = '@${width.toInt()} ×$scale';

    testWidgets('reference loan: tiles, banner, periods, rate history $tag', (
      WidgetTester t,
    ) async {
      await pumpReference(t, width: width, textScale: scale);
      expect(t.takeException(), isNull);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.textContaining(RegExp(r'^Loan #01 · ')),
        ),
        findsOneWidget,
      );
      expect(find.text('Loan #01 · Interest per period · Weekly'), findsOne);
      expect(_inKey('tile_principal_outstanding', '₹9,800'), findsOneWidget);
      expect(_inKey('tile_rate', '2% / week'), findsOneWidget);
      expect(_inKey('tile_interest_collected', '₹400'), findsOneWidget);
      expect(_inKey('tile_principal_repaid', '₹200'), findsOneWidget);
      expect(
        _inKey('overdue_banner', '₹196 interest overdue · 1 period · 7d late'),
        findsOneWidget,
      );
      expect(
        _inKey('rate_history_start', '2.00% per week · from 30 Nov 2026'),
        findsOneWidget,
      );
      expect(_inKey('interest_next_due', '₹196'), findsOneWidget);
      expect(find.byKey(k('change_rate')), findsOneWidget);
      expect(
        find.text('Overdue ₹196 · 7d late'),
        findsOneWidget,
        reason: 'footer',
      );
      expect(find.byKey(k('record_repayment')), findsOneWidget);
      // No reschedule anywhere on an interest loan, not even the overflow.
      await openLoanMenu(t);
      expect(find.byKey(k('menu_reschedule')), findsNothing);
      expect(find.text('Reschedule'), findsNothing);
      expect(find.byKey(k('menu_change_rate')), findsOneWidget);
      expect(find.byKey(k('menu_interest_actions')), findsOneWidget);
      await closeLoanMenu(t);
      // Periods: 7 Dec paid, 14 Dec paid (₹200 + ₹200 principal), 21 Dec
      // overdue 7 days, 28 Dec upcoming.
      await openLoanTab(t, 'Schedule');
      expect(_inKey('period_status_1', 'Paid'), findsOneWidget);
      expect(_inKey('period_status_2', 'Paid'), findsOneWidget);
      expect(
        _inKey('period_2', 'Paid ₹200 interest + ₹200 principal'),
        findsOneWidget,
      );
      expect(_inKey('period_status_3', 'Overdue'), findsOneWidget);
      expect(
        _inKey('period_main_3', '₹196 interest · 7 days late'),
        findsOneWidget,
      );
      expect(_inKey('period_status_4', 'Upcoming'), findsOneWidget);
      expect(_inKey('period_main_4', '₹196 interest due'), findsOneWidget);
      // Status colour always comes with an icon.
      expect(
        find.descendant(
          of: find.byKey(k('period_status_3')),
          matching: find.byIcon(Icons.error_outline),
        ),
        findsOneWidget,
      );
      // Owner: actions on the overdue period only.
      expect(find.byKey(k('period_actions_3')), findsOneWidget);
      expect(find.byKey(k('period_actions_4')), findsNothing);
      expect(find.text('Reschedule'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('all seven period statuses with labels', (WidgetTester t) async {
    // Waive 21 Dec, add 28 Dec to principal, defer 4 Jan; 11 Jan overdue on
    // 12 Jan; 18 Jan upcoming.
    await pumpInterest(
      t,
      contract: interestLoan(),
      today: day(2027, 1, 12),
      txs: referenceTxs(),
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
    // The owner-actions list (Overview) shows all three with Undo.
    expect(find.text('Interest waived · 21 Dec'), findsOneWidget);
    expect(find.text('Added to principal · 28 Dec'), findsOneWidget);
    expect(find.text('Deferred to closing · 4 Jan'), findsOneWidget);
    expect(find.byKey(k('undo_event_w1')), findsOneWidget);
    await expandNotices(t);
    expect(find.byKey(k('deferred_note')), findsOneWidget);
    await openLoanTab(t, 'Schedule');
    expect(_inKey('period_status_1', 'Paid'), findsOneWidget);
    expect(_inKey('period_status_3', 'Waived'), findsOneWidget);
    expect(_inKey('period_3', '₹196 interest waived'), findsOneWidget);
    expect(_inKey('period_status_4', 'Added to principal'), findsOneWidget);
    expect(_inKey('period_4', '₹196 added to principal'), findsOneWidget);
    expect(_inKey('period_status_5', 'Deferred'), findsOneWidget);
    // Adding 28 Dec to principal on 29 Dec re-prices 4 Jan on ₹9,996.
    expect(_inKey('period_5', '₹200 deferred to closing'), findsOneWidget);
    expect(_inKey('period_status_6', 'Overdue'), findsOneWidget);
    expect(_inKey('period_status_7', 'Upcoming'), findsOneWidget);
    // 11 Jan opens on ₹9,996 (₹9,800 + ₹196 added) → ₹200.
    expect(_inKey('period_6', 'Opening principal ₹9,996 · 2%'), findsOneWidget);

    // Partial: on 26 Dec ₹300 pays 21 Dec (₹196) and ₹104 of 28 Dec.
    await pumpInterest(
      t,
      contract: interestLoan(),
      today: day(2026, 12, 26),
      txs: <LedgerTransaction>[
        ...referenceTxs(),
        itx('p3', 300, day(2026, 12, 26)),
      ],
    );
    await openLoanTab(t, 'Schedule');
    expect(_inKey('period_status_3', 'Paid'), findsOneWidget);
    expect(_inKey('period_status_4', 'Partial'), findsOneWidget);
    expect(_inKey('period_4', 'Paid ₹104 interest'), findsOneWidget);
  });

  testWidgets('rate change markers and history', (WidgetTester t) async {
    await pumpInterest(
      t,
      contract: interestLoan(),
      today: kRefToday,
      txs: referenceTxs(),
      events: <ContractEvent>[
        ownerEvent(
          'r1',
          ContractEventType.rateChange,
          day(2026, 12, 14),
          from: day(2026, 12, 28),
          before: 200,
          after: 150,
        ),
      ],
    );
    expect(
      _inKey('rate_history_r1', '1.50% per week · from 28 Dec 2026'),
      findsOneWidget,
    );
    expect(find.text('Rate 2% → 1.5% from 28 Dec'), findsOneWidget);
    await openLoanTab(t, 'Schedule');
    expect(_inKey('period_main_4', '₹147 interest due'), findsOneWidget);
    expect(_inKey('period_4', 'Rate 2% → 1.5%'), findsOneWidget);
  });

  group('owner actions', () {
    for (final (action, kind) in <(String, String)>[
      ('waive', 'waive'),
      ('capitalise', 'capitalise'),
      ('defer', 'defer'),
    ]) {
      testWidgets('$action on the overdue 21 Dec period', (
        WidgetTester t,
      ) async {
        final fake = FakeEventActions();
        await pumpReference(t, actions: fake);
        await openLoanTab(t, 'Schedule');
        await _tap(t, 'period_actions_3');
        expect(find.byKey(k('owner_action_sheet')), findsOneWidget);
        expect(find.text('Overdue interest · Mon, 21 Dec'), findsOneWidget);
        expect(find.text('₹196 interest unpaid'), findsOneWidget);
        expect(find.text('Future interest charged on ₹9,996'), findsOneWidget);
        await _tap(t, 'owner_action_$action');
        if (action == 'waive') {
          // A reason is required.
          expect(
            t
                .widget<FilledButton>(find.byKey(k('owner_action_confirm')))
                .onPressed,
            isNull,
          );
        }
        await typeInto(t, 'owner_action_note', 'Festival');
        await _tap(t, 'owner_action_confirm');
        expect(fake.calls, hasLength(1));
        expect(fake.calls.single.kind, kind);
        expect(fake.calls.single.date, day(2026, 12, 21));
        expect(fake.calls.single.text, 'Festival');
        expect(find.byKey(k('owner_action_sheet')), findsNothing);
      });
    }

    testWidgets('Keep overdue records nothing; expanded opens a dialog', (
      WidgetTester t,
    ) async {
      final fake = FakeEventActions();
      await pumpReference(t, width: 1200, actions: fake);
      await openLoanTab(t, 'Schedule');
      await _tap(t, 'period_actions_3');
      expect(
        find.ancestor(
          of: find.byKey(k('owner_action_sheet')),
          matching: find.byType(Dialog),
        ),
        findsOneWidget,
      );
      await _tap(t, 'owner_action_confirm');
      expect(fake.calls, isEmpty);
      expect(find.byKey(k('owner_action_sheet')), findsNothing);
    });

    for (final width in <double>[400, 1200]) {
      testWidgets(
        'rate change: validation, preview, confirm @${width.toInt()}',
        (WidgetTester t) async {
          final fake = FakeEventActions();
          await pumpReference(t, width: width, actions: fake);
          await _tap(t, 'action_bar_overflow');
          await _tap(t, 'menu_change_rate');
          expect(find.byKey(k('rate_change_sheet')), findsOneWidget);
          expect(find.text('Current 2.00% per week'), findsOneWidget);
          // Choices are the next period starts after today (28 Dec).
          expect(find.text('Mon, 4 Jan · next period'), findsOneWidget);
          expect(find.text('Mon, 11 Jan'), findsOneWidget);
          Finder confirm() => find.byKey(k('rate_confirm'));
          await typeInto(t, 'rate_new', '2');
          expect(
            find.text('The new rate is the same as the current 2.00%.'),
            findsOneWidget,
          );
          expect(t.widget<FilledButton>(confirm()).onPressed, isNull);
          await typeInto(t, 'rate_new', '60');
          expect(find.text('Enter a rate between 0.01% and 50%.'), findsOne);
          await typeInto(t, 'rate_new', '0');
          expect(find.text('Enter a rate between 0.01% and 50%.'), findsOne);
          await typeInto(t, 'rate_new', '1.505');
          expect(
            find.text('Enter a rate like 1.5 (up to two decimals).'),
            findsOne,
          );
          await typeInto(t, 'rate_new', '1.5');
          expect(
            find.text('Interest from 4 Jan ₹147 instead of ₹196'),
            findsOne,
          );
          expect(find.text('Based on principal ₹9,800'), findsOneWidget);
          await _tap(t, 'rate_from_1');
          await typeInto(t, 'rate_note', 'Negotiated');
          await _tap(t, 'rate_confirm');
          expect(fake.calls.single.kind, 'rate');
          expect(fake.calls.single.date, day(2027, 1, 11));
          expect(fake.calls.single.bps, 150);
          expect(fake.calls.single.text, 'Negotiated');
        },
      );
    }

    testWidgets('undo an action needs a reason', (WidgetTester t) async {
      final fake = FakeEventActions();
      await pumpReference(
        t,
        actions: fake,
        events: <ContractEvent>[
          ownerEvent(
            'w1',
            ContractEventType.interestWaive,
            day(2026, 12, 22),
            period: day(2026, 12, 21),
          ),
        ],
      );
      await openLoanTab(t, 'Schedule');
      expect(_inKey('period_status_3', 'Waived'), findsOneWidget);
      await openLoanTab(t, 'Overview');
      await _tap(t, 'undo_event_w1');
      expect(
        t.widget<FilledButton>(find.byKey(k('undo_event_confirm'))).onPressed,
        isNull,
      );
      await typeInto(t, 'undo_event_reason', 'Wrong period');
      await _tap(t, 'undo_event_confirm');
      expect(fake.calls.single.kind, 'reverse');
      expect(fake.calls.single.eventId, 'w1');
      expect(fake.calls.single.text, 'Wrong period');
    });

    testWidgets('an undone action shows Undone, without Undo', (
      WidgetTester t,
    ) async {
      await pumpReference(
        t,
        events: <ContractEvent>[
          ownerEvent(
            'w1',
            ContractEventType.interestWaive,
            day(2026, 12, 22),
            period: day(2026, 12, 21),
          ),
          ownerEvent(
            'x1',
            ContractEventType.eventReversal,
            day(2026, 12, 23),
            reverses: 'w1',
          ),
        ],
      );
      expect(find.byKey(k('event_undone_w1')), findsOneWidget);
      expect(find.byKey(k('undo_event_w1')), findsNothing);
      await openLoanTab(t, 'Schedule');
      expect(_inKey('period_status_3', 'Overdue'), findsOneWidget);
    });
  });

  for (final width in <double>[400, 1200]) {
    testWidgets('collector sees no owner actions @${width.toInt()}', (
      WidgetTester t,
    ) async {
      await pumpReference(
        t,
        width: width,
        role: Role.collector,
        events: <ContractEvent>[
          ownerEvent(
            'r1',
            ContractEventType.rateChange,
            day(2026, 12, 14),
            from: day(2027, 1, 4),
            before: 200,
            after: 150,
          ),
        ],
      );
      expect(find.byKey(k('change_rate')), findsNothing);
      await expectNoOwnerLoanActions(t);
      expect(find.byKey(k('undo_event_r1')), findsNothing);
      expect(find.text('Rate 2% → 1.5% from 4 Jan'), findsOneWidget);
      // Collectors still record payments.
      expect(find.byKey(k('record_repayment')), findsOneWidget);
      await openLoanTab(t, 'Schedule');
      expect(find.byKey(k('period_status_3')), findsOneWidget);
      expect(find.byKey(k('period_actions_3')), findsNothing);
    });
  }
}
