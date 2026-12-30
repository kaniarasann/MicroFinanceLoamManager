import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/payments/application/interest_receipt.dart';

import '../contracts/interest_widget_harness.dart';
import 'payment_widget_harness.dart'
    show isHiddenOffstage, openMoreOptions, openSplit;

// The reference loan on Mon 28 Dec 2026 before the ₹500: 21 Dec ₹196
// overdue + 28 Dec ₹196 current = ₹392 interest due now; principal ₹9,800;
// payoff ₹10,192.
final CivilDate kToday = day(2026, 12, 28);

Future<void> _pumpSheet(
  WidgetTester t, {
  double width = 400,
  double textScale = 1,
  Role role = Role.owner,
  Contract? contract,
  List<LedgerTransaction>? txs,
  CivilDate? today,
}) => pumpInterest(
  t,
  contract: contract ?? interestLoan(),
  today: today ?? kToday,
  txs: txs ?? referenceTxs(),
  initial: '/contracts/c1/pay',
  width: width,
  textScale: textScale,
  role: role,
);

Finder _inKey(String key, String text) => find.descendant(
  of: find.byKey(k(key)),
  matching: find.text(text),
  matchRoot: true,
);

String _confirmLabel(WidgetTester t) {
  final b = t.widget<FilledButton>(find.byKey(k('pay_confirm')));
  return ((b.child! as Text).data)!;
}

Future<void> _tap(WidgetTester t, String key) async {
  if (isHiddenOffstage(key)) await openMoreOptions(t);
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

    testWidgets('header, chips and the live split for ₹500 $tag', (
      WidgetTester t,
    ) async {
      await _pumpSheet(t, width: width, textScale: scale);
      expect(t.takeException(), isNull);
      expect(find.byKey(k('record_payment_sheet')), findsOneWidget);
      expect(
        find.textContaining(
          RegExp(r'^Ravi Kumar · Loan #01 · ₹[0-9,]+ · Weekly · 2% / week$'),
        ),
        findsOneWidget,
      );
      expect(find.text('Interest due now ₹392'), findsOneWidget);
      expect(find.text('Principal ₹9,800'), findsOneWidget);
      expect(find.text('₹196 overdue + ₹196 current'), findsOneWidget);
      expect(find.text('Interest only ₹392'), findsOneWidget);
      expect(find.text('Full balance ₹10,192'), findsOneWidget);
      // Upfront-only pieces are not shown.
      expect(find.byKey(k('pay_tab_toggle')), findsNothing);
      expect(find.byKey(k('rollover_card'), skipOffstage: false), findsNothing);
      expect(find.byKey(k('short_helper')), findsNothing);
      expect(find.byKey(k('chip_full')), findsNothing);
      // Prefilled with the interest due now.
      expect(_confirmLabel(t), 'Save ₹392');
      // The one-line split opens to the full card.
      expect(find.text('₹392 interest · ₹0 principal'), findsOneWidget);
      expect(find.byKey(k('interest_split')), findsNothing);
      await openSplit(t);
      expect(_inKey('split_interest', '₹392'), findsOneWidget);
      expect(_inKey('split_principal', '₹0'), findsOneWidget);
      expect(_inKey('split_principal_after', '₹9,800'), findsOneWidget);

      await typeInto(t, 'pay_amount', '500');
      expect(t.takeException(), isNull);
      expect(_inKey('split_interest', '₹392'), findsOneWidget);
      expect(_inKey('split_principal', '₹108'), findsOneWidget);
      expect(_inKey('split_principal_after', '₹9,692'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is Semantics &&
              w.properties.label ==
                  '₹392 interest · ₹108 principal · principal after ₹9,692',
        ),
        findsOneWidget,
      );
      expect(_confirmLabel(t), 'Save ₹500');
      expect(find.byType(Dialog), width < 600 ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('over the payoff is refused; the payoff closes the loan', (
    WidgetTester t,
  ) async {
    await _pumpSheet(t);
    await typeInto(t, 'pay_amount', '10193');
    expect(
      find.text(
        'The most this loan can take on this date is ₹10,192 (payoff).',
      ),
      findsOneWidget,
    );
    expect(
      t.widget<FilledButton>(find.byKey(k('pay_confirm'))).onPressed,
      isNull,
    );
    expect(find.byKey(k('interest_split')), findsNothing);

    await _tap(t, 'chip_close');
    expect(_confirmLabel(t), 'Save & close loan');
    await openSplit(t);
    expect(_inKey('split_principal_after', '₹0'), findsOneWidget);
    expect(find.byKey(k('split_closes')), findsOneWidget);
    expect(
      t.widget<FilledButton>(find.byKey(k('pay_confirm'))).onPressed,
      isNotNull,
    );

    await _tap(t, 'chip_interest_only');
    expect(_confirmLabel(t), 'Save ₹392');
  });

  testWidgets('owner can settle for less on Close loan; collector cannot', (
    WidgetTester t,
  ) async {
    await _pumpSheet(t);
    await _tap(t, 'chip_close');
    expect(find.byKey(k('waive_toggle'), skipOffstage: false), findsOneWidget);
    await _tap(t, 'waive_toggle');
    await typeInto(t, 'pay_amount', '10000');
    expect(find.text('Waive ₹192'), findsOneWidget);
    expect(
      find.text('Cash ₹10,000 + waived ₹192 = closes the loan'),
      findsOneWidget,
    );
    // A reason is required.
    expect(
      t.widget<FilledButton>(find.byKey(k('pay_confirm'))).onPressed,
      isNull,
    );
    await typeInto(t, 'waive_reason', 'Early closure');
    expect(
      t.widget<FilledButton>(find.byKey(k('pay_confirm'))).onPressed,
      isNotNull,
    );

    await _pumpSheet(t, role: Role.collector);
    await _tap(t, 'chip_close');
    expect(find.byKey(k('waive_toggle'), skipOffstage: false), findsNothing);
    expect(_confirmLabel(t), 'Save & close loan');
  });

  testWidgets('fixed style: Interest + principal chip', (WidgetTester t) async {
    await _pumpSheet(
      t,
      contract: interestLoan(
        style: RepaymentStyle.fixedPrincipal,
        principalPerPeriodRs: 1000,
      ),
      txs: <LedgerTransaction>[
        itx('tx-d', 10000, day(2026, 11, 30), type: TxType.disbursement),
      ],
      today: day(2026, 12, 7),
    );
    expect(find.text('Interest + ₹1,000 principal'), findsOneWidget);
    expect(find.text('Interest only ₹200'), findsOneWidget);
    // Prefilled with interest + the principal part.
    expect(_confirmLabel(t), 'Save ₹1,200');
    await openSplit(t);
    expect(_inKey('split_interest', '₹200'), findsOneWidget);
    expect(_inKey('split_principal', '₹1,000'), findsOneWidget);
    expect(_inKey('split_principal_after', '₹9,000'), findsOneWidget);
  });

  testWidgets('recording ₹500 shows the split receipt', (WidgetTester t) async {
    await _pumpSheet(t);
    await typeInto(t, 'pay_amount', '500');
    await _tap(t, 'pay_confirm');
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await pumpFrames(t);
    expect(find.byKey(k('receipt_panel')), findsOneWidget);
    expect(find.text('Principal outstanding ₹9,692'), findsOneWidget);
    expect(
      find.text(
        'Received ₹500 (₹392 interest, ₹108 principal) from Ravi Kumar for '
        'Loan #01 on 28 Dec 2026 via Cash. Principal outstanding ₹9,692. '
        '— Sri Lakshmi Finance',
      ),
      findsOneWidget,
    );
  });

  group('interestReceiptMessage', () {
    InterestPaymentPreview split({
      int interest = 200,
      int principal = 200,
      int deferred = 0,
      int after = 9800,
      bool closes = false,
    }) => InterestPaymentPreview(
      interest: r(interest),
      principal: r(principal),
      deferred: r(deferred),
      principalAfter: r(after),
      refusedOver: Money.zero,
      closesLoan: closes,
    );

    test('the ₹400 example', () {
      expect(
        interestReceiptMessage(
          amount: r(400),
          split: split(),
          borrowerName: 'Ravi Kumar',
          loanNo: 4,
          paidOn: day(2026, 12, 14),
          mode: PaymentMode.cash,
          companyName: 'Sri Lakshmi Finance',
        ),
        'Received ₹400 (₹200 interest, ₹200 principal) from Ravi Kumar for '
        'Loan #04 on 14 Dec 2026 via Cash. Principal outstanding ₹9,800. '
        '— Sri Lakshmi Finance',
      );
    });

    test('deferred interest, closing, no company or mode', () {
      expect(
        interestReceiptMessage(
          amount: r(9692),
          split: split(
            interest: 0,
            principal: 9496,
            deferred: 196,
            after: 0,
            closes: true,
          ),
          borrowerName: 'Ravi Kumar',
          loanNo: 4,
          paidOn: day(2027, 1, 4),
          mode: null,
          companyName: null,
        ),
        'Received ₹9,692 (₹0 interest, ₹196 deferred interest, ₹9,496 '
        'principal) from Ravi Kumar for Loan #04 on 4 Jan 2027. '
        'Loan #04 closed.',
      );
    });
  });
}
