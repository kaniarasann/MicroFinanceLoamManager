// Sprint 4 Task 10: the combined payment sheet and its entry points.
import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_profile_view.dart';
import 'package:nordic_ledger/features/company/application/members_providers.dart';
import 'package:nordic_ledger/features/company/data/invite_share_service.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:nordic_ledger/features/payments/presentation/screens/combined_payment_sheet.dart';
import 'package:url_launcher/url_launcher.dart';

import '../contracts/contract_widget_harness.dart' show pumpFrames;
import '../dashboard/dashboard_test_support.dart' show pumpLedgerScreen;
import 'payment_test_support.dart';

Key k(String v) => ValueKey<String>(v);

final List<Uri> _launched = <Uri>[];

/// Anita (b1) on Tue 7 Nov 2023 with three active weekly loans:
/// - c1 Loan #01 ₹30,000 × ₹10,000 from 31 Oct, ₹10,000 paid → due now
///   ₹10,000 (7 Nov), max ₹20,000;
/// - c2 Loan #02 ₹20,000 × ₹5,000 from 31 Oct, nothing paid → due now
///   ₹10,000 (31 Oct overdue + 7 Nov), max ₹20,000;
/// - c3 Loan #03 ₹10,000 × ₹2,000 from 7 Nov → due now ₹2,000, max
///   ₹10,000.
///
/// Σ due now ₹22,000; suggested order c2 (31 Oct), c1, c3.
/// [c2Status] rolls c2 over (then only c1 and c3 are eligible) and
/// [withC3] = false leaves Anita with c1 and c2.
LedgerSeed _seed({
  ContractStatus c2Status = ContractStatus.active,
  bool withC3 = true,
}) {
  final seed = LedgerSeed()..borrowers.add(anita());
  final c1 = contractFor(
    'b1',
    'c1',
    loanNo: 1,
    sanctionedRs: 30000,
    installmentRs: 10000,
    firstDue: d(2023, 10, 31),
    totalPaidRs: 10000,
  );
  final c2 = contractFor(
    'b1',
    'c2',
    loanNo: 2,
    sanctionedRs: 20000,
    installmentRs: 5000,
    firstDue: d(2023, 10, 31),
    status: c2Status,
  );
  final c3 = contractFor(
    'b1',
    'c3',
    loanNo: 3,
    sanctionedRs: 10000,
    installmentRs: 2000,
    firstDue: d(2023, 11, 7),
  );
  seed.contracts.addAll(<Contract>[c1, c2, if (withC3) c3]);
  seed.transactions.addAll(<LedgerTransaction>[
    txFor(c1, 'tx-c1-p1', 10000, d(2023, 10, 31)),
  ]);
  return seed;
}

/// Pumps a host page whose button opens the sheet for Anita.
Future<FakeFirebaseFirestore> _pumpSheet(
  WidgetTester tester, {
  required double width,
  double textScale = 1,
  Role role = Role.owner,
  LedgerSeed? seed,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 2400);
  addTearDown(tester.view.reset);
  _launched.clear();
  final db = FakeFirebaseFirestore();
  await tester.runAsync(() async {
    await seedCompany(db);
    await (seed ?? _seed()).writeTo(db);
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...contractOverrides(db, role: role, today: kToday),
        inviteShareServiceProvider.overrideWithValue(
          InviteShareService(
            launch: (Uri uri, LaunchMode mode) async {
              _launched.add(uri);
              return true;
            },
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (BuildContext c, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext c) => Center(
              child: FilledButton(
                key: k('open_sheet'),
                onPressed: () =>
                    unawaited(showCombinedPaymentSheet(c, borrowerId: 'b1')),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await pumpFrames(tester);
  await tester.tap(find.byKey(k('open_sheet')));
  await pumpFrames(tester);
  await pumpFrames(tester);
  return db;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await pumpFrames(tester);
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  final f = find.descendant(
    of: find.byKey(k(key)),
    matching: find.byType(TextField),
  );
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.enterText(f, text);
  await tester.pump();
}

String _fieldText(WidgetTester tester, String key) => tester
    .widget<TextField>(
      find.descendant(of: find.byKey(k(key)), matching: find.byType(TextField)),
    )
    .controller!
    .text;

FilledButton _save(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(k('combined_save')));

String _banner(WidgetTester tester) {
  final texts = tester.widgetList<Text>(
    find.descendant(
      of: find.byKey(k('combined_summary_banner')),
      matching: find.byType(Text),
    ),
  );
  return texts.map((Text t) => t.data).join();
}

Future<void> _tapSave(WidgetTester tester) async {
  final f = find.byKey(k('combined_save'));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump();
  await _settle(tester);
}

Future<List<Map<String, dynamic>>> _payments(FakeFirebaseFirestore db) async =>
    <Map<String, dynamic>>[
      for (final doc
          in (await db
                  .collection('companies/$kCid/transactions')
                  .where('type', isEqualTo: 'payment')
                  .get())
              .docs)
        if (doc.data()['groupId'] != null) doc.data(),
    ];

Future<List<Map<String, dynamic>>> _combinedActivity(
  FakeFirebaseFirestore db,
) async => <Map<String, dynamic>>[
  for (final doc
      in (await db
              .collection('companies/$kCid/activity')
              .where('type', isEqualTo: 'combinedPaymentRecorded')
              .get())
          .docs)
    doc.data(),
];

void main() {
  for (final width in <double>[400, 1024]) {
    for (final scale in <double>[1, 1.3]) {
      final tag = '@${width.toInt()}×$scale';

      testWidgets('exact: defaults sum, Save writes 3 payments + 1 activity, '
          'snackbar and Share receipt $tag', (WidgetTester tester) async {
        final db = await _pumpSheet(tester, width: width, textScale: scale);
        expect(find.text('Combined payment · Anita Sharma'), findsOneWidget);
        expect(find.text('3 active loans · ₹22,000 due now'), findsOneWidget);
        expect(_fieldText(tester, 'combined_amount'), '22,000');
        expect(_fieldText(tester, 'combined_share_c1'), '10,000');
        expect(_fieldText(tester, 'combined_share_c2'), '10,000');
        expect(_fieldText(tester, 'combined_share_c3'), '2,000');
        expect(find.text('Due now ₹2,000'), findsOneWidget);
        expect(find.text('Max ₹10,000'), findsOneWidget);
        expect(_banner(tester), 'Split matches the amount received');
        expect(find.text('Record ₹22,000 across 3 loans'), findsOneWidget);
        expect(_save(tester).onPressed, isNotNull);
        expect(tester.takeException(), isNull);

        await _tapSave(tester);
        final pays = (await tester.runAsync(() => _payments(db)))!;
        expect(pays, hasLength(3));
        expect(
          pays.map((Map<String, dynamic> p) => p['groupId']).toSet(),
          hasLength(1),
        );
        // Owner, 2026-12-30: Cash is the default mode.
        expect(
          pays.map((Map<String, dynamic> p) => p['mode']).toSet(),
          <String>{'cash'},
        );
        final acts = (await tester.runAsync(() => _combinedActivity(db)))!;
        expect(acts, hasLength(1));
        // The sheet closed; the snackbar offers the receipt.
        expect(find.byKey(k('combined_payment_sheet')), findsNothing);
        expect(find.text('Recorded ₹22,000 across 3 loans'), findsOneWidget);
        await tester.tap(find.text('Share receipt'));
        await _settle(tester);
        final uri = _launched.single;
        expect(uri.host, 'wa.me');
        final text = uri.queryParameters['text']!;
        expect(text, startsWith('Payment received from Anita Sharma · '));
        expect(text, contains(': ₹10,000'));
        expect(text, endsWith('Total ₹22,000'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('short: lower amount re-suggests oldest first, banner '
          'short, Save works $tag', (WidgetTester tester) async {
        final db = await _pumpSheet(tester, width: width, textScale: scale);
        await _type(tester, 'combined_amount', '15000');
        // c2 (oldest, 31 Oct) first, then c1; c3 gets nothing.
        expect(_fieldText(tester, 'combined_share_c2'), '10,000');
        expect(_fieldText(tester, 'combined_share_c1'), '5,000');
        expect(_fieldText(tester, 'combined_share_c3'), '');
        expect(_banner(tester), "₹7,000 short of what's due");
        expect(find.text('Record ₹15,000 across 2 loans'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _tapSave(tester);
        final pays = (await tester.runAsync(() => _payments(db)))!;
        expect(pays, hasLength(2));
        expect(find.text('Recorded ₹15,000 across 2 loans'), findsOneWidget);
      });

      testWidgets('extra: to assign blocks Save until a loan takes it '
          '$tag', (WidgetTester tester) async {
        await _pumpSheet(tester, width: width, textScale: scale);
        await _type(tester, 'combined_amount', '25000');
        expect(
          _banner(tester),
          '₹3,000 to assign: choose which loans get it (extra counts as an '
          'advance)',
        );
        expect(_save(tester).onPressed, isNull);
        await _type(tester, 'combined_share_c3', '5000');
        expect(_banner(tester), 'Split matches the amount received');
        expect(_save(tester).onPressed, isNotNull);
        expect(find.text('Record ₹25,000 across 3 loans'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a share above its max shows the field error $tag', (
        WidgetTester tester,
      ) async {
        await _pumpSheet(tester, width: width, textScale: scale);
        await _type(tester, 'combined_share_c3', '12000');
        await tester.pump();
        expect(
          find.text("More than this loan's outstanding ₹10,000"),
          findsOneWidget,
        );
        expect(_banner(tester), 'Shares exceed the amount by ₹10,000');
        expect(_save(tester).onPressed, isNull);
        expect(tester.takeException(), isNull);
      });

      testWidgets('after a manual edit the amount keeps the shares; Use '
          'suggested split re-applies $tag', (WidgetTester tester) async {
        await _pumpSheet(tester, width: width, textScale: scale);
        expect(find.byKey(k('combined_use_suggested')), findsNothing);
        await _type(tester, 'combined_share_c1', '8000');
        expect(_banner(tester), contains('₹2,000 to assign'));
        await _type(tester, 'combined_amount', '20000');
        expect(_fieldText(tester, 'combined_share_c1'), '8,000');
        expect(_fieldText(tester, 'combined_share_c2'), '10,000');
        expect(_fieldText(tester, 'combined_share_c3'), '2,000');
        expect(_banner(tester), "₹2,000 short of what's due");
        final link = find.byKey(k('combined_use_suggested'));
        await tester.ensureVisible(link);
        await tester.pump();
        await tester.tap(link);
        await tester.pump();
        expect(_fieldText(tester, 'combined_share_c2'), '10,000');
        expect(_fieldText(tester, 'combined_share_c1'), '10,000');
        expect(_fieldText(tester, 'combined_share_c3'), '');
        expect(find.byKey(k('combined_use_suggested')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a collector can open the sheet and save $tag', (
        WidgetTester tester,
      ) async {
        final db = await _pumpSheet(
          tester,
          width: width,
          textScale: scale,
          role: Role.collector,
        );
        await _tapSave(tester);
        expect((await tester.runAsync(() => _payments(db)))!, hasLength(3));
        expect(
          (await tester.runAsync(() => _combinedActivity(db)))!,
          hasLength(1),
        );
        expect(tester.takeException(), isNull);
      });
    }

    final w = width.toInt();

    testWidgets('a new save replaces the earlier receipt snackbar, which '
        'also times out @$w', (WidgetTester tester) async {
      await _pumpSheet(tester, width: width);
      await _type(tester, 'combined_amount', '15000');
      await _tapSave(tester);
      expect(find.text('Recorded ₹15,000 across 2 loans'), findsOneWidget);

      // Reopen while that snackbar (it has an action) is still up.
      await tester.tap(find.byKey(k('open_sheet')));
      await pumpFrames(tester);
      await pumpFrames(tester);
      final amount = _fieldText(tester, 'combined_amount');
      await _tapSave(tester);
      await pumpFrames(tester);
      expect(find.text('Recorded ₹15,000 across 2 loans'), findsNothing);
      expect(find.textContaining('Recorded ₹$amount across'), findsOneWidget);

      // It does not persist: it leaves after its duration.
      await tester.pump(combinedSnackbarDuration);
      await pumpFrames(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Recorded ₹'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('nothing due and ₹0: no green "matches" banner beside the '
        'amount error @$w', (WidgetTester tester) async {
      final seed = LedgerSeed()..borrowers.add(anita());
      seed.contracts.addAll(<Contract>[
        contractFor(
          'b1',
          'c1',
          loanNo: 1,
          sanctionedRs: 30000,
          installmentRs: 10000,
          firstDue: d(2023, 11, 14),
        ),
        contractFor(
          'b1',
          'c3',
          loanNo: 3,
          sanctionedRs: 10000,
          installmentRs: 2000,
          firstDue: d(2023, 11, 14),
        ),
      ]);
      await _pumpSheet(tester, width: width, seed: seed);
      expect(find.text('2 active loans · ₹0 due now'), findsOneWidget);
      expect(find.byKey(k('combined_summary_banner')), findsNothing);
      expect(find.text('Split matches the amount received'), findsNothing);
      expect(_save(tester).onPressed, isNull);
      // Once an amount is entered the banner is back.
      await _type(tester, 'combined_amount', '3000');
      expect(_banner(tester), contains('₹3,000 to assign'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('profile: Record combined payment with 2+ eligible loans '
        '@$w', (WidgetTester tester) async {
      await pumpLedgerScreen(
        tester,
        const BorrowerProfileView(borrowerId: 'b1'),
        width: width,
        role: Role.collector,
        seed: _seed(),
      );
      final button = find.byKey(k('combined_payment_button'));
      expect(button, findsOneWidget);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byKey(k('combined_payment_sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('profile: no combined button with one eligible loan @$w', (
      WidgetTester tester,
    ) async {
      await pumpLedgerScreen(
        tester,
        const BorrowerProfileView(borrowerId: 'b1'),
        width: width,
        seed: _seed(withC3: false, c2Status: ContractStatus.rolledOver),
      );
      // Record payment (one loan) is the action bar's primary instead.
      expect(find.byKey(k('profile_record_payment')), findsOneWidget);
      expect(find.byKey(k('combined_payment_button')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('profile: no combined button with a single loan @$w', (
      WidgetTester tester,
    ) async {
      final seed = _seed(withC3: false);
      seed.contracts.removeWhere((Contract c) => c.id == 'c2');
      await pumpLedgerScreen(
        tester,
        const BorrowerProfileView(borrowerId: 'b1'),
        width: width,
        seed: seed,
      );
      // Record payment (one loan) is the action bar's primary instead.
      expect(find.byKey(k('profile_record_payment')), findsOneWidget);
      expect(find.byKey(k('combined_payment_button')), findsNothing);
    });

    testWidgets('dashboard: Pay all 3 loans for one borrower, not for a '
        'single loan @$w', (WidgetTester tester) async {
      final seed = _seed()
        ..borrowers.add(borrowerDoc('b2', 'Ravi Kumar', '+919900112233'))
        ..contracts.add(
          contractFor(
            'b2',
            'c9',
            loanNo: 9,
            sanctionedRs: 20000,
            installmentRs: 2000,
            firstDue: d(2023, 11, 7),
          ),
        );
      await pumpLedgerScreen(
        tester,
        const DashboardScreen(),
        width: width,
        height: 3600,
        role: Role.collector,
        seed: seed,
      );
      expect(find.byKey(k('pay_all_loans_b1')), findsOneWidget);
      expect(find.text('Pay all 3 loans'), findsOneWidget);
      expect(find.byKey(k('pay_all_loans_b2')), findsNothing);
      expect(tester.takeException(), isNull);
      final f = find.byKey(k('pay_all_loans_b1'));
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      expect(tester.getSize(f).height, greaterThanOrEqualTo(48));
      await tester.tap(f);
      await tester.pumpAndSettle();
      expect(find.byKey(k('combined_payment_sheet')), findsOneWidget);
      expect(find.text('Combined payment · Anita Sharma'), findsOneWidget);
    });
  }
}
