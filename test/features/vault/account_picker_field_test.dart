import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/domain/ledger/vault_ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/loan_review_card.dart';
import 'package:nordic_ledger/features/payments/presentation/screens/combined_payment_sheet.dart';
import 'package:nordic_ledger/features/vault/application/vault_providers.dart'
    hide vaultSettings;

import '../../domain/vault/vault_fixtures.dart' show vaultAccount;
import '../../helpers/step_flow_driver.dart';
import '../contracts/contract_widget_harness.dart' show pumpContracts;
import '../payments/payment_widget_harness.dart';
import '../payments/payment_test_support.dart';

// Task 9 (Sprint 4): the owner's Account picker in Record payment, New
// loan and Rollover (E-1), absent before set-up and for collectors (E-2).

const String _hdfc = 'hdfc';

Company _vault() =>
    companyDoc().copyWith(vaultEnabled: true, defaultBankAccountId: _hdfc);

/// Cash, HDFC (default), SBI and an archived ICICI.
List<Override> _accounts() => <Override>[
  vaultAccountsProvider.overrideWith(
    (Ref ref) => Stream<List<VaultAccount>>.value(<VaultAccount>[
      vaultAccount('cash'),
      vaultAccount(_hdfc, name: 'HDFC'),
      vaultAccount('sbi', name: 'SBI'),
      vaultAccount('icici', name: 'ICICI', archived: true),
    ]),
  ),
];

final Finder _picker = find.byKey(const ValueKey<String>('account_picker'));

/// A Review card with the row "Paid out from" = [value] (null: no such row).
Finder _paidFrom(String? value) => find.byWidgetPredicate(
  (Widget w) =>
      w is LoanReviewCard &&
      w.rows.any(
        ((String, String?) r) =>
            r.$1 == 'Paid out from' && (value == null || r.$2 == value),
      ),
);

String? _shown(WidgetTester t) => t
    .widget<DropdownButtonFormField<String>>(
      find.descendant(
        of: _picker,
        matching: find.byType(DropdownButtonFormField<String>),
      ),
    )
    .initialValue;

Future<void> _pick(WidgetTester t, String name) async {
  await t.ensureVisible(_picker);
  await t.tap(
    find.descendant(
      of: _picker,
      matching: find.byType(DropdownButtonFormField<String>),
    ),
  );
  await t.pumpAndSettle();
  await t.tap(find.text(name).last);
  await t.pumpAndSettle();
}

Future<List<Map<String, dynamic>>> _payments(
  WidgetTester t,
  FakeFirebaseFirestore db,
) async {
  final q = await t.runAsync(
    () => db
        .collection('companies/$kCid/transactions')
        .where('type', isEqualTo: 'payment')
        .get(),
  );
  return <Map<String, dynamic>>[
    for (final d in q!.docs)
      if (!d.id.startsWith('tx')) d.data(),
  ];
}

/// Anita's combined payment sheet over two loans (c1, c2) on 7 Nov 2023.
Future<FakeFirebaseFirestore> _pumpCombined(
  WidgetTester t, {
  Company? company,
  Role role = Role.owner,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(400, 2400);
  addTearDown(t.view.reset);
  final db = FakeFirebaseFirestore();
  final seed = LedgerSeed()..borrowers.add(anita());
  for (final (id, no) in <(String, int)>[('c1', 1), ('c2', 2)]) {
    seed.contracts.add(
      contractFor(
        'b1',
        id,
        loanNo: no,
        sanctionedRs: 20000,
        installmentRs: 5000,
        firstDue: d(2023, 10, 31),
      ),
    );
  }
  await t.runAsync(() async {
    await seedCompany(db);
    await seed.writeTo(db);
  });
  await t.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...contractOverrides(db, role: role, today: kToday, company: company),
        ..._accounts(),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (BuildContext c) => FilledButton(
              key: const ValueKey<String>('open_sheet'),
              onPressed: () =>
                  unawaited(showCombinedPaymentSheet(c, borrowerId: 'b1')),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await pumpFrames(t);
  await t.tap(find.byKey(const ValueKey<String>('open_sheet')));
  await pumpFrames(t);
  await pumpFrames(t);
  return db;
}

void main() {
  _payoutWarningTests();
  group('Combined payment', () {
    testWidgets('one picker; the pick is on every part', (
      WidgetTester t,
    ) async {
      final db = await _pumpCombined(t, company: _vault());
      expect(
        find.byKey(const ValueKey<String>('combined_payment_sheet')),
        findsOneWidget,
      );
      expect(_picker, findsOneWidget);
      // Cash (the sheet's default mode) → Cash; UPI → the default bank.
      expect(_shown(t), 'cash');
      await tapKey(t, 'mode_upi');
      expect(_shown(t), _hdfc);
      await _pick(t, 'SBI');
      await tapKey(t, 'combined_save');
      await settleWrites(t);
      final pays = await _payments(t, db);
      expect(pays, hasLength(2));
      expect(
        pays.map((Map<String, dynamic> p) => p['accountId']).toList(),
        <String>['sbi', 'sbi'],
      );
    });

    testWidgets('E-2: no picker and no accountId without a Vault', (
      WidgetTester t,
    ) async {
      final db = await _pumpCombined(t);
      expect(_picker, findsNothing);
      await tapKey(t, 'combined_save');
      await settleWrites(t);
      final pays = await _payments(t, db);
      expect(pays, hasLength(2));
      expect(
        pays.any((Map<String, dynamic> p) => p.containsKey('accountId')),
        isFalse,
      );
    });

    testWidgets('collector: no picker; every part gets the default bank', (
      WidgetTester t,
    ) async {
      final db = await _pumpCombined(
        t,
        company: _vault(),
        role: Role.collector,
      );
      expect(_picker, findsNothing);
      await tapKey(t, 'mode_upi');
      await tapKey(t, 'combined_save');
      await settleWrites(t);
      expect(
        (await _payments(
          t,
          db,
        )).map((Map<String, dynamic> p) => p['accountId']),
        <String>[_hdfc, _hdfc],
      );
    });
  });

  group('Record payment', () {
    for (final width in <double>[400, 1200]) {
      final w = width.toInt();

      testWidgets('E-2: no Vault → no picker, no accountId @$w', (
        WidgetTester t,
      ) async {
        final db = await pumpPayments(
          t,
          width: width,
          extraOverrides: _accounts(),
        );
        expect(_picker, findsNothing);
        expect(find.text('Into account'), findsNothing);
        await tapKey(t, 'pay_confirm');
        await settleWrites(t);
        final pays = await _payments(t, db);
        expect(pays, hasLength(1));
        expect(pays.single.containsKey('accountId'), isFalse);
      });

      testWidgets('E-1 owner: defaults by mode, re-defaults until touched, '
          'archived hidden, pick saved @$w', (WidgetTester t) async {
        final db = await pumpPayments(
          t,
          width: width,
          company: _vault(),
          extraOverrides: _accounts(),
        );
        // The picker / files live in Record payment's More options.
        await openMoreOptions(t);
        expect(_picker, findsOneWidget);
        expect(find.text('Into account'), findsOneWidget);
        // Cash (the sheet's default mode) → Cash; UPI → the default bank,
        // marked.
        expect(_shown(t), 'cash');
        await tapKey(t, 'mode_upi');
        expect(_shown(t), _hdfc);
        expect(find.text('Default'), findsWidgets);
        await tapKey(t, 'mode_bank');
        expect(_shown(t), _hdfc);
        // Open the list: unarchived accounts only.
        await t.ensureVisible(_picker);
        await t.tap(
          find.descendant(
            of: _picker,
            matching: find.byType(DropdownButtonFormField<String>),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text('ICICI'), findsNothing);
        expect(find.text('SBI'), findsWidgets);
        await t.tap(find.text('SBI').last);
        await t.pumpAndSettle();
        expect(_shown(t), 'sbi');
        // Touched: a mode change no longer moves it.
        await tapKey(t, 'mode_cash');
        expect(_shown(t), 'sbi');
        await tapKey(t, 'pay_confirm');
        await settleWrites(t);
        final pays = await _payments(t, db);
        expect(pays.single['accountId'], 'sbi');
        expect(pays.single['mode'], 'cash');
      });
    }

    testWidgets('collector: no picker; the payment is stamped silently', (
      WidgetTester t,
    ) async {
      final db = await pumpPayments(
        t,
        role: Role.collector,
        company: _vault(),
        extraOverrides: _accounts(),
      );
      expect(_picker, findsNothing);
      await tapKey(t, 'mode_upi');
      await tapKey(t, 'pay_confirm');
      await settleWrites(t);
      final pays = await _payments(t, db);
      expect(pays.single['accountId'], _hdfc);
    });

    testWidgets('an untouched owner payment saves the mode default', (
      WidgetTester t,
    ) async {
      final db = await pumpPayments(
        t,
        company: _vault(),
        extraOverrides: _accounts(),
      );
      await tapKey(t, 'mode_cash');
      await tapKey(t, 'pay_confirm');
      await settleWrites(t);
      expect((await _payments(t, db)).single['accountId'], 'cash');
    });
  });

  group('Rollover', () {
    testWidgets('picker "Paid out from" defaults to Cash; gone at ₹0 net', (
      WidgetTester t,
    ) async {
      await pumpPayments(
        t,
        initial: '/contracts/c1/rollover',
        company: _vault(),
        extraOverrides: _accounts(),
      );
      await showStep(t, 'terms');
      // Prefilled ₹1,00,000 over ₹64,000 outstanding → ₹36,000 net.
      expect(_picker, findsOneWidget);
      expect(find.text('Paid out from'), findsOneWidget);
      expect(_shown(t), 'cash');
      await _pick(t, 'SBI');
      expect(_shown(t), 'sbi');
      await typeInto(t, 'sanctioned_field', '64000');
      expect(_picker, findsNothing);
    });

    testWidgets('E-2: no picker without a Vault', (WidgetTester t) async {
      await pumpPayments(
        t,
        initial: '/contracts/c1/rollover',
        extraOverrides: _accounts(),
      );
      await showStep(t, 'terms');
      expect(_picker, findsNothing);
      await showStep(t, 'review');
      expect(_paidFrom(null), findsNothing);
    });

    testWidgets('Review shows the picked "Paid out from" account', (
      WidgetTester t,
    ) async {
      await pumpPayments(
        t,
        initial: '/contracts/c1/rollover',
        company: _vault(),
        extraOverrides: _accounts(),
      );
      await showStep(t, 'review');
      expect(_paidFrom('Cash'), findsOneWidget);
      await showStep(t, 'terms');
      await _pick(t, 'SBI');
      await showStep(t, 'review');
      expect(_paidFrom('SBI'), findsOneWidget);
    });
  });

  group('New loan', () {
    for (final width in <double>[400, 1200]) {
      final w = width.toInt();
      testWidgets('owner sees "Paid out from" (Cash) @$w', (
        WidgetTester t,
      ) async {
        await pumpContracts(
          t,
          initial: '/contracts/new',
          width: width,
          company: _vault(),
          extraOverrides: _accounts(),
        );
        await showStep(t, 'amount');
        expect(_picker, findsOneWidget);
        expect(find.text('Paid out from'), findsOneWidget);
        expect(_shown(t), 'cash');
      });
    }

    testWidgets('E-2: no picker without a Vault', (WidgetTester t) async {
      await pumpContracts(
        t,
        initial: '/contracts/new',
        extraOverrides: _accounts(),
      );
      await showStep(t, 'amount');
      expect(_picker, findsNothing);
      await showStep(t, 'review');
      expect(_paidFrom(null), findsNothing);
    });

    testWidgets('Review shows the picked "Paid out from" account', (
      WidgetTester t,
    ) async {
      await pumpContracts(
        t,
        initial: '/contracts/new',
        company: _vault(),
        extraOverrides: _accounts(),
      );
      await showStep(t, 'amount');
      await typeInto(t, 'sanctioned_field', '50000');
      await showStep(t, 'review');
      expect(_paidFrom('Cash'), findsOneWidget);
      await showStep(t, 'amount');
      await _pick(t, 'SBI');
      await showStep(t, 'review');
      expect(_paidFrom('SBI'), findsOneWidget);
    });
  });
}

// Regression B-3 (full regression, Bug 1): a loan payout that would take
// the picked account below ₹0 shows the amber warning under the picker,
// and never blocks the save.

/// Opening balances on 1 Jan 2000: Cash ₹10,000, SBI ₹50,000.
List<Override> _flows() => <Override>[
  vaultFlowsProvider.overrideWith(
    (Ref ref) => AsyncValue<List<VaultFlow>>.data(<VaultFlow>[
      for (final (id, rs) in <(String, int)>[('cash', 10000), ('sbi', 50000)])
        VaultFlow(
          date: d(2000, 1, 1),
          accountId: id,
          signed: Money.fromRupees(rs),
          kind: VaultFlowKind.openingCapital,
          sourceId: 'open-$id',
        ),
    ]),
  ),
];

final Finder _warning = find.byKey(
  const ValueKey<String>('account_picker_warning'),
);

void _payoutWarningTests() {
  group('B-3 payout warning', () {
    testWidgets('rollover: Cash below ₹0 warns; SBI clears it', (
      WidgetTester t,
    ) async {
      await pumpPayments(
        t,
        initial: '/contracts/c1/rollover',
        company: _vault(),
        extraOverrides: <Override>[..._accounts(), ..._flows()],
      );
      await showStep(t, 'terms');
      // Prefilled ₹36,000 net out of Cash (₹10,000) → −₹26,000.
      expect(_warning, findsOneWidget);
      expect(find.textContaining('Cash has ₹10,000'), findsOneWidget);
      expect(find.textContaining('to −₹26,000'), findsOneWidget);
      expect(find.textContaining('You can still save.'), findsOneWidget);
      await _pick(t, 'SBI');
      expect(_warning, findsNothing);
    });

    testWidgets('new loan: warns once the payout exceeds Cash', (
      WidgetTester t,
    ) async {
      await pumpContracts(
        t,
        initial: '/contracts/new',
        company: _vault(),
        extraOverrides: <Override>[..._accounts(), ..._flows()],
      );
      await showStep(t, 'amount');
      expect(_warning, findsNothing);
      await typeInto(t, 'sanctioned_field', '5000');
      expect(_warning, findsNothing);
      await typeInto(t, 'sanctioned_field', '100000');
      expect(_warning, findsOneWidget);
      expect(find.textContaining('Cash has ₹10,000'), findsOneWidget);
    });

    testWidgets('E-2: no Vault → no picker and no warning', (
      WidgetTester t,
    ) async {
      await pumpPayments(
        t,
        initial: '/contracts/c1/rollover',
        extraOverrides: <Override>[..._accounts(), ..._flows()],
      );
      await showStep(t, 'terms');
      // Without a Vault there is no picker, so no warning either.
      expect(_warning, findsNothing);
    });
  });
}
