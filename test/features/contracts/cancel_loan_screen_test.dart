import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'contract_test_support.dart';
import 'contract_widget_harness.dart';
import 'loan_detail_test_helpers.dart';

/// A standard Loan #07 for Anita (₹30,000 weekly ₹10,000 from Tue 31 Oct),
/// nothing paid, unless [paidRs] > 0.
LedgerSeed mistakeSeed({
  int paidRs = 0,
  ContractStatus status = ContractStatus.active,
  String? rolledFrom,
  String? reason,
}) {
  final c =
      contractFor(
        'b1',
        'c7',
        loanNo: 7,
        sanctionedRs: 30000,
        installmentRs: 10000,
        firstDue: d(2023, 10, 31),
        status: status,
        totalPaidRs: paidRs,
      ).copyWith(
        rolledOverFromContractId: rolledFrom,
        cancelledBy: reason == null ? null : kOwnerUid,
        cancelledByName: reason == null ? null : 'Ravi',
        cancelledReason: reason,
      );
  return LedgerSeed()
    ..borrowers.add(anita())
    ..contracts.add(c)
    ..transactions.addAll(<LedgerTransaction>[
      txFor(c, 'c7-d', 30000, d(2023, 10, 24), type: TxType.disbursement),
      if (paidRs > 0) txFor(c, 'c7-p1', paidRs, d(2023, 10, 31)),
    ]);
}

Future<Map<String, dynamic>> contractDoc(
  WidgetTester tester,
  FakeFirebaseFirestore db,
) async {
  late Map<String, dynamic> raw;
  await tester.runAsync(() async {
    raw = (await db.doc('companies/$kCid/contracts/c7').get()).data()!;
  });
  return raw;
}

Future<void> openCancel(WidgetTester tester) async {
  await tester.tap(find.byKey(k('action_bar_overflow')));
  await tester.pumpAndSettle();
  expect(find.text('Cancel onboarded loan'), findsNothing);
  await tester.tap(find.byKey(k('cancel_loan')));
  await tester.pumpAndSettle();
  expect(find.byKey(k('cancel_loan_dialog')), findsOneWidget);
}

void main() {
  for (final w in <double>[400, 1024]) {
    testWidgets('owner cancels a loan entered by mistake @$w', (
      WidgetTester tester,
    ) async {
      final db = await pumpContracts(
        tester,
        initial: '/contracts/c7',
        width: w,
        seed: mistakeSeed(),
      );
      await openCancel(tester);
      expect(
        find.textContaining(RegExp(r'^Cancel Loan #07 · ₹[0-9,]+\?$')),
        findsOneWidget,
      );
      final confirm = find.byKey(k('cancel_loan_confirm'));
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tester.enterText(
        find.byKey(k('cancel_loan_reason')),
        'Entered by mistake',
      );
      await tester.pump();
      expect(tester.widget<FilledButton>(confirm).onPressed, isNotNull);
      await tester.tap(confirm);
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await pumpFrames(tester);
      }
      expect(find.byKey(k('cancel_loan_dialog')), findsNothing);
      expect(find.text('Loan cancelled'), findsOneWidget);
      final raw = await contractDoc(tester, db);
      expect(raw['status'], 'cancelled');
      expect(raw['cancelledReason'], 'Entered by mistake');
      expect(raw['cancelledBy'], kOwnerUid);
    });

    testWidgets('payments recorded: blocked with the reverse-first message '
        '@$w', (WidgetTester tester) async {
      final db = await pumpContracts(
        tester,
        initial: '/contracts/c7',
        width: w,
        seed: mistakeSeed(paidRs: 10000),
      );
      await openCancel(tester);
      expect(
        find.text('Reverse the recorded payments first, then cancel.'),
        findsOneWidget,
      );
      expect(find.byKey(k('cancel_loan_reason')), findsNothing);
      expect(find.byKey(k('cancel_loan_confirm')), findsNothing);
      await tester.tap(find.byKey(k('cancel_loan_keep')));
      await tester.pumpAndSettle();
      expect((await contractDoc(tester, db))['status'], 'active');
    });
  }

  testWidgets('a rolled-into loan is blocked', (WidgetTester tester) async {
    await pumpContracts(
      tester,
      initial: '/contracts/c7',
      seed: mistakeSeed(rolledFrom: 'c0'),
    );
    await openCancel(tester);
    expect(
      find.text('A rolled-over loan cannot be cancelled.'),
      findsOneWidget,
    );
    expect(find.byKey(k('cancel_loan_confirm')), findsNothing);
  });

  testWidgets('a rolled-over (old) loan is blocked', (
    WidgetTester tester,
  ) async {
    await pumpContracts(
      tester,
      initial: '/contracts/c7',
      seed: mistakeSeed(status: ContractStatus.rolledOver),
    );
    await openCancel(tester);
    expect(
      find.text('A rolled-over loan cannot be cancelled.'),
      findsOneWidget,
    );
  });

  testWidgets('collectors get no Cancel loan', (WidgetTester tester) async {
    await pumpContracts(
      tester,
      initial: '/contracts/c7',
      role: Role.collector,
      seed: mistakeSeed(),
    );
    await expectNoOwnerLoanActions(tester);
    expect(find.text('Cancel loan'), findsNothing);
  });

  testWidgets('a cancelled loan: neutral page with who and why, no menu', (
    WidgetTester tester,
  ) async {
    await pumpContracts(
      tester,
      initial: '/contracts/c7',
      seed: mistakeSeed(
        status: ContractStatus.cancelled,
        reason: 'Entered by mistake',
      ),
    );
    // A finished loan keeps no owner options (only "Add attachment").
    await expectNoOwnerLoanActions(tester);
    expect(
      find.textContaining('cancelled by Ravi: Entered by mistake'),
      findsOneWidget,
    );
    expect(find.byKey(k('record_repayment')), findsNothing);
  });

  testWidgets('the dialog survives 360dp at text scale 1.3×', (
    WidgetTester tester,
  ) async {
    await pumpContracts(
      tester,
      initial: '/contracts/c7',
      width: 360,
      height: 800,
      textScale: 1.3,
      seed: mistakeSeed(),
    );
    await openCancel(tester);
    await tester.enterText(find.byKey(k('cancel_loan_reason')), 'Duplicate');
    await tester.pump();
    expect(tester.takeException(), isNull);
    final keep = tester.getSize(find.byKey(k('cancel_loan_keep')));
    final confirm = tester.getSize(find.byKey(k('cancel_loan_confirm')));
    expect(keep.height, greaterThanOrEqualTo(48));
    expect(confirm.height, greaterThanOrEqualTo(48));
  });
}
