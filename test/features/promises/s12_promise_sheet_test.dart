import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/dashboard_screen.dart';

import '../../domain/ledger/promise_fixtures.dart';
import '../contracts/contract_test_support.dart';
import '../contracts/loan_detail_test_helpers.dart';
import '../contracts/interest_widget_harness.dart'
    show day, interestLoan, pumpInterest, referenceTxs;
import '../dashboard/dashboard_test_support.dart' show pumpLedgerScreen;
import '../overdue/overdue_screen_test.dart' show pumpOverdue;
import '../payments/payment_widget_harness.dart';

// Sprint 4 Task 8 (B-1, B-2, B-3, B-7, F-2): the promise sheet / dialog,
// the open-promise card with Withdraw, and the entry points.
//
// The Stitch loan (c1, Loan #04, Anita Sharma) on Sun 3 Dec 2023 is
// ₹14,000 overdue and nothing is due today, so "Due now" is ₹14,000.

Future<List<Map<String, dynamic>>> _all(
  WidgetTester t,
  FakeFirebaseFirestore db,
  String col,
) async {
  final snap = await t.runAsync(
    () => db.collection('companies/$kCid/$col').get(),
  );
  return <Map<String, dynamic>>[
    for (final d in snap!.docs) <String, dynamic>{...d.data(), 'id': d.id},
  ];
}

/// The Stitch loan with an open ₹14,000 promise for 5 Dec, recorded by
/// `uid-col` (or [recordedBy]).
LedgerSeed _withOpen({String? recordedBy}) {
  final seed = stitchSeed();
  final p = promiseDoc(
    'pr1',
    contractId: 'c1',
    amount: rs(14000),
    recordedOn: kStitchToday,
    promisedOn: d(2023, 12, 5),
    loanNo: 4,
  );
  seed.promises.add(
    recordedBy == null ? p : p.copyWith(recordedBy: recordedBy),
  );
  return seed;
}

void main() {
  for (final width in <double>[360, 1024]) {
    for (final scale in <double>[1, 1.3]) {
      final w = width.toInt();
      testWidgets('happy path: loan detail → sheet → one promise + one '
          'activity @$w ×$scale', (WidgetTester tester) async {
        final db = await pumpPayments(
          tester,
          initial: '/contracts/c1',
          width: width,
          textScale: scale,
        );
        await tapLoanAction(tester, 'promise_to_pay');
        await pumpFrames(tester);
        expect(find.byKey(k('promise_sheet')), findsOneWidget);
        expect(find.byType(width < 600 ? BottomSheet : Dialog), findsOneWidget);
        expect(find.text('Due now ₹14,000'), findsOneWidget);
        expect(
          find.textContaining(RegExp(r'^Anita Sharma · Loan #04 · ₹[0-9,]+$')),
          findsOneWidget,
        );
        // 8 date chips: today .. today + 7, tomorrow picked.
        expect(find.byKey(k('promise_date_7')), findsOneWidget);
        expect(find.byKey(k('promise_date_8')), findsNothing);
        expect(
          tester.widget<ChoiceChip>(find.byKey(k('promise_date_1'))).selected,
          isTrue,
        );
        expect(find.text('14,000'), findsOneWidget);
        expect(
          find.textContaining("You'll get a reminder on 4 Dec"),
          findsOneWidget,
        );
        expect(find.textContaining('SMS'), findsNothing);

        await tapKey(tester, 'promise_reason_notHome');
        await tapKey(tester, 'promise_save');
        await settleWrites(tester);

        final promises = await _all(tester, db, 'promises');
        expect(promises, hasLength(1));
        final p = promises.single;
        expect(p['type'], 'promise');
        expect(p['contractId'], 'c1');
        expect(p['promisedOn'], '2023-12-04');
        expect(p['amountPaise'], 1400000);
        expect(p['reasonCode'], 'notHome');
        expect(p['recordedBy'], kOwnerUid);
        final activity = await _all(tester, db, 'activity');
        expect(activity, hasLength(1));
        expect(activity.single['type'], 'promiseRecorded');
        expect(activity.single['id'], p['activityId']);

        expect(find.text('Promise saved'), findsOneWidget);
        expect(find.byKey(k('promise_sheet')), findsNothing);
        expect(find.byKey(k('promise_card')), findsOneWidget);
        expect(find.text('Promised ₹14,000 for 4 Dec'), findsOneWidget);
        expect(await loanMenuHas(tester, 'promise_to_pay'), isFalse);
        expect(tester.takeException(), isNull);
      });

      testWidgets('open promise card @$w ×$scale', (WidgetTester tester) async {
        await pumpPayments(
          tester,
          initial: '/contracts/c1',
          width: width,
          textScale: scale,
          seed: _withOpen(),
        );
        expect(find.byKey(k('promise_card')), findsOneWidget);
        expect(find.text('Promised ₹14,000 for 5 Dec'), findsOneWidget);
        expect(find.text('Not at home'), findsOneWidget);
        expect(find.text('Recorded by Suresh · 3 Dec'), findsOneWidget);
        expect(find.text('Collected ₹0 of ₹14,000'), findsOneWidget);
        expect(find.byKey(k('promise_withdraw')), findsOneWidget);
        expect(await loanMenuHas(tester, 'promise_to_pay'), isFalse);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a sheet with "Other" and its text saves the text', (
    WidgetTester tester,
  ) async {
    final db = await pumpPayments(tester, initial: '/contracts/c1');
    await tapLoanAction(tester, 'promise_to_pay');
    await pumpFrames(tester);
    await tapKey(tester, 'promise_date_7');
    await typeInto(tester, 'promise_amount', '5000');
    await tapKey(tester, 'promise_reason_other');
    expect(find.text('Reason (required)'), findsOneWidget);
    await typeInto(tester, 'promise_reason_text', 'Shop closed this week');
    await tapKey(tester, 'promise_save');
    await settleWrites(tester);
    final p = (await _all(tester, db, 'promises')).single;
    expect(p['promisedOn'], '2023-12-10');
    expect(p['amountPaise'], 500000);
    expect(p['reasonCode'], 'other');
    expect(p['reasonText'], 'Shop closed this week');
  });

  group('withdraw visibility (B-2)', () {
    testWidgets('owner sees Withdraw on a collector\'s promise', (
      WidgetTester tester,
    ) async {
      await pumpPayments(tester, initial: '/contracts/c1', seed: _withOpen());
      expect(find.byKey(k('promise_withdraw')), findsOneWidget);
    });

    testWidgets('the collector who recorded it sees Withdraw', (
      WidgetTester tester,
    ) async {
      await pumpPayments(
        tester,
        initial: '/contracts/c1',
        role: Role.collector,
        seed: _withOpen(recordedBy: kOwnerUid),
      );
      expect(find.byKey(k('promise_card')), findsOneWidget);
      expect(find.byKey(k('promise_withdraw')), findsOneWidget);
    });

    testWidgets('another collector does not see Withdraw', (
      WidgetTester tester,
    ) async {
      await pumpPayments(
        tester,
        initial: '/contracts/c1',
        role: Role.collector,
        seed: _withOpen(),
      );
      expect(find.byKey(k('promise_card')), findsOneWidget);
      expect(find.byKey(k('promise_withdraw')), findsNothing);
    });
  });

  for (final width in <double>[360, 1024]) {
    testWidgets('withdraw writes one withdrawal + one activity and the dues '
        'turn overdue again @${width.toInt()}', (WidgetTester tester) async {
      final db = await pumpPayments(
        tester,
        initial: '/contracts/c1',
        width: width,
        seed: _withOpen(),
      );
      expect(find.byKey(k('overdue_banner')), findsNothing);
      await tapKey(tester, 'promise_withdraw');
      await pumpFrames(tester);
      expect(find.byKey(k('withdraw_promise_dialog')), findsOneWidget);
      await typeInto(tester, 'withdraw_promise_note', 'Wrong loan');
      await tapKey(tester, 'withdraw_promise_confirm');
      await settleWrites(tester);

      final docs = await _all(tester, db, 'promises');
      final w = docs.where(
        (Map<String, dynamic> m) => m['type'] == 'withdrawal',
      );
      expect(w, hasLength(1));
      expect(w.single['withdrawsId'], 'pr1');
      expect(w.single['note'], 'Wrong loan');
      expect(w.single['recordedBy'], kOwnerUid);
      final activity = await _all(tester, db, 'activity');
      expect(activity, hasLength(1));
      expect(activity.single['type'], 'promiseWithdrawn');

      expect(find.text('Promise withdrawn'), findsOneWidget);
      expect(find.byKey(k('withdraw_promise_dialog')), findsNothing);
      expect(find.byKey(k('promise_card')), findsNothing);
      // Back to the top (the tap on Withdraw scrolled the page).
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await pumpFrames(tester);
      expect(find.byKey(k('overdue_banner')), findsOneWidget);
      expect(await loanMenuHas(tester, 'promise_to_pay'), isTrue);
    });
  }

  testWidgets('withdraw: Keep promise writes nothing', (
    WidgetTester tester,
  ) async {
    final db = await pumpPayments(
      tester,
      initial: '/contracts/c1',
      seed: _withOpen(),
    );
    await tapKey(tester, 'promise_withdraw');
    await pumpFrames(tester);
    await tapKey(tester, 'withdraw_promise_cancel');
    await settleWrites(tester);
    expect(await _all(tester, db, 'promises'), hasLength(1));
    expect(find.byKey(k('promise_card')), findsOneWidget);
  });

  group('entry points', () {
    for (final width in <double>[360, 1024]) {
      final w = width.toInt();
      testWidgets('overdue row opens the sheet @$w', (
        WidgetTester tester,
      ) async {
        await pumpOverdue(tester, width: width, textScale: 1.3);
        final entry = find.byKey(k('overdue_promise_c2')).first;
        await tester.ensureVisible(entry);
        await tester.pump();
        await tester.tap(entry);
        await pumpFrames(tester);
        expect(find.byKey(k('promise_sheet')), findsOneWidget);
        // c2: ₹5,000 overdue since 31 Oct + ₹5,000 due today (Tue 7 Nov).
        expect(find.text('Due now ₹10,000'), findsOneWidget);
        expect(find.text('Overdue ₹5,000 + due today ₹5,000'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('dashboard due-today row opens the sheet @$w', (
        WidgetTester tester,
      ) async {
        await pumpLedgerScreen(
          tester,
          const DashboardScreen(),
          width: width,
          seed: aggregatesFixture(),
          textScale: 1.3,
          role: Role.collector,
        );
        final entry = find.byKey(k('due_promise_c1_2'));
        await tester.ensureVisible(entry);
        await tester.pump();
        await tester.tap(entry);
        await pumpFrames(tester);
        expect(find.byKey(k('promise_sheet')), findsOneWidget);
        expect(find.text('Due now ₹10,000'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a loan with an open promise: the sheet explains and has no '
        'Save (B-3)', (WidgetTester tester) async {
      final seed = aggregatesFixture();
      seed.promises.add(
        promiseDoc(
          'pr1',
          contractId: 'c2',
          amount: rs(2000),
          recordedOn: kToday,
          promisedOn: d(2023, 11, 9),
          loanNo: 5,
        ),
      );
      await pumpOverdue(tester, width: 360, seed: seed);
      final entry = find.byKey(k('overdue_promise_c2')).first;
      await tester.ensureVisible(entry);
      await tester.pump();
      await tester.tap(entry);
      await pumpFrames(tester);
      expect(find.byKey(k('promise_blocked_note')), findsOneWidget);
      expect(find.byKey(k('promise_save')), findsNothing);
      await tapKey(tester, 'promise_blocked_close');
      await pumpFrames(tester);
      expect(find.byKey(k('promise_sheet')), findsNothing);
    });
  });

  testWidgets('interest loan: overdue + current interest, one promise '
      '(B-7)', (WidgetTester tester) async {
    final db = await pumpInterest(
      tester,
      contract: interestLoan(),
      today: day(2026, 12, 28),
      txs: referenceTxs(),
    );
    await tapLoanAction(tester, 'promise_to_pay');
    await pumpFrames(tester);
    expect(find.byKey(k('promise_sheet')), findsOneWidget);
    expect(find.text('Due now ₹392'), findsOneWidget);
    expect(find.text('Overdue ₹196 + due today ₹196'), findsOneWidget);
    await tapKey(tester, 'promise_reason_paymentDelayed');
    await tapKey(tester, 'promise_save');
    await settleWrites(tester);
    final p = (await _all(tester, db, 'promises')).single;
    expect(p['amountPaise'], 39200);
    expect(p['reasonCode'], 'paymentDelayed');
    expect(await _all(tester, db, 'activity'), hasLength(1));
    expect(find.byKey(k('promise_card')), findsOneWidget);
    // Reschedule stays upfront only.
    expect(find.text('Reschedule'), findsNothing);
    expect(await loanMenuHas(tester, 'menu_reschedule'), isFalse);
  });
}
