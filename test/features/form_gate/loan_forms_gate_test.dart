// Sprint 1 Task 1 (A-1 … A-4): "error visible ⇔ save blocked" on the loan
// forms. Each form has a "blocked" test (a visible error, Save writes
// nothing) and a "clean save" test (valid form, one write, no red error in
// any frame, with the server ack held back like a slow or offline phone).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/firebase/firebase_providers.dart';
import 'package:nordic_ledger/core/time/clock_provider.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/contracts/data/contract_repository.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../contracts/contract_test_support.dart';
import '../contracts/contract_widget_harness.dart';
import '../contracts/loan_detail_test_helpers.dart';
import '../contracts/onboard_contract_screen_test.dart' as ob;
import '../payments/payment_widget_harness.dart' as pay;
import '../../helpers/step_flow_driver.dart';
import 'form_gate_support.dart';

const String _newLoan = '/contracts/new?borrowerId=b1';
const String _onboard = '/contracts/onboard?borrowerId=b1';

LedgerSeed _oneBorrower() => LedgerSeed()..borrowers.add(anita());

Future<SlowAckFirestore> _pump(
  WidgetTester t,
  String initial, {
  LedgerSeed? seed,
  CivilDate? today,
}) async {
  final db = SlowAckFirestore();
  await pumpContracts(
    t,
    initial: initial,
    firestore: db,
    seed: seed ?? _oneBorrower(),
    today: today,
  );
  return db;
}

Future<void> _interestKind(WidgetTester t) async {
  await showStep(t, 'kind');
  await t.tap(find.byKey(k('kind_interest')));
  await t.pump();
}

/// Every write of a new loan fails after 200 ms (as a rejected batch
/// would).
final class _FailingRepo extends ContractRepository {
  _FailingRepo({required super.firestore, required super.clock});

  @override
  Future<LedgerWriteResult> createContract(CreateContractCommand cmd) =>
      Future<LedgerWriteResult>.delayed(
        const Duration(milliseconds: 200),
        () => throw const UnknownFailure(null),
      );
}

/// The step flow's Save: on the Review a visible error is on another page,
/// so Save jumps there; nothing is written and the error shows.
Future<void> _expectFlowBlocked(
  WidgetTester t,
  SlowAckFirestore db, {
  String saveKey = 'create_contract_submit',
}) async {
  expect(visibleFieldErrors(t), isNotEmpty, reason: 'precondition');
  await showStep(t, 'review');
  final before = await activityCount(t, db, 'co-1');
  await tapSave(t, saveKey);
  await errorsPaintedWhilePumping(t, frames: 5);
  expect(await activityCount(t, db, 'co-1'), before);
  expect(visibleFieldErrors(t), isNotEmpty, reason: 'the error shows');
}

Future<int> _contracts(WidgetTester t, SlowAckFirestore db) async {
  final s = await t.runAsync(
    () => db.collection('companies/$kCid/contracts').get(),
  );
  return s!.docs.length;
}

void main() {
  group('create loan · upfront', () {
    testWidgets('blocked: upfront ≥ sanctioned shows an error, Save writes '
        'nothing', (WidgetTester t) async {
      final db = await _pump(t, _newLoan);
      await showStep(t, 'amount');
      await typeInto(t, 'sanctioned_field', '10000');
      await typeInto(t, 'upfront_flat_field', '10000');
      await _expectFlowBlocked(t, db);
      expect(find.byKey(k('new_loan_page_amount')), findsOneWidget);
      expect(await _contracts(t, db), 0);
    });

    testWidgets('clean save: one contract, no red error while saving', (
      WidgetTester t,
    ) async {
      final db = await _pump(t, _newLoan);
      await showStep(t, 'amount');
      await typeInto(t, 'sanctioned_field', '100000');
      await typeInto(t, 'upfront_flat_field', '7000');
      await showStep(t, 'schedule');
      await typeInto(t, 'installment_field', '10000');
      await showStep(t, 'review');
      await expectCleanSave(t, db, 'create_contract_submit');
      expect(await _contracts(t, db), 1);
    });

    testWidgets('save in flight disables back and edit; a failed save stays '
        'on review', (WidgetTester t) async {
      final db = SlowAckFirestore();
      await pumpContracts(
        t,
        initial: _newLoan,
        firestore: db,
        seed: _oneBorrower(),
        extraOverrides: <Override>[
          contractRepositoryProvider.overrideWith(
            (Ref ref) => _FailingRepo(
              firestore: ref.watch(firestoreProvider),
              clock: ref.watch(clockProvider),
            ),
          ),
        ],
      );
      await showStep(t, 'amount');
      await typeInto(t, 'sanctioned_field', '100000');
      await showStep(t, 'schedule');
      await typeInto(t, 'installment_field', '10000');
      await showStep(t, 'review');
      await t.tap(find.byKey(k('create_contract_submit')));
      await t.pump();
      // In flight: nothing moves.
      expect(
        t.widget<OutlinedButton>(find.byKey(k('step_flow_back'))).onPressed,
        isNull,
      );
      expect(find.byKey(k('review_edit_loan')), findsNothing);
      await pumpFrames(t);
      // Failed: still on the Review, with the message and Save enabled.
      expect(find.byKey(k('new_loan_page_review')), findsOneWidget);
      expect(find.byKey(k('step_flow_error')), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(find.byKey(k('create_contract_submit')))
            .onPressed,
        isNotNull,
      );
      expect(find.byKey(k('review_edit_loan')), findsOneWidget);
      expect(await _contracts(t, db), 0);
    });
  });

  group('create loan · interest', () {
    testWidgets('blocked: rate 60% shows an error, Save writes nothing', (
      WidgetTester t,
    ) async {
      final db = await _pump(t, _newLoan);
      await _interestKind(t);
      await showStep(t, 'amount');
      await typeInto(t, 'sanctioned_field', '10000');
      await typeInto(t, 'interest_rate_field', '60');
      await _expectFlowBlocked(t, db);
      expect(await _contracts(t, db), 0);
    });

    testWidgets('clean save: one contract, no red error while saving', (
      WidgetTester t,
    ) async {
      final db = await _pump(t, _newLoan);
      await _interestKind(t);
      await showStep(t, 'amount');
      await typeInto(t, 'sanctioned_field', '10000');
      await typeInto(t, 'interest_rate_field', '2.00');
      await showStep(t, 'review');
      await expectCleanSave(t, db, 'create_contract_submit');
      expect(await _contracts(t, db), 1);
    });
  });

  group('onboard loan', () {
    testWidgets('blocked: opening total = sanctioned shows an error, Save '
        'writes nothing', (WidgetTester t) async {
      final db = await _pump(t, _onboard);
      await ob.enterWeeklyTerms(t);
      await typeInto(t, 'opening_total_field', '100000');
      await t.pumpAndSettle();
      expect(find.textContaining('already fully repaid'), findsOneWidget);
      await _expectFlowBlocked(t, db, saveKey: 'onboard_submit');
      expect(find.byKey(k('existing_loan_page_collected')), findsOneWidget);
      expect(await _contracts(t, db), 0);
    });

    testWidgets('clean save: one contract, no red error while saving', (
      WidgetTester t,
    ) async {
      final db = await _pump(t, _onboard);
      await ob.enterWeeklyTerms(t);
      await typeInto(t, 'opening_total_field', '30000');
      await t.pumpAndSettle();
      await showStep(t, 'review');
      // Onboarding commits its batches in order, 3 s grace each.
      await expectCleanSave(t, db, 'onboard_submit', frames: 80);
      expect(await _contracts(t, db), 1);
    });
  });

  group('past payment sheet', () {
    Future<void> openSheet(WidgetTester t) async {
      await ob.enterWeeklyTerms(t);
      await ob.tapKey(t, 'past_payments_mode');
      await t.tap(find.text('Itemised payments'));
      await t.pumpAndSettle();
      await ob.tapKey(t, 'add_past_payment');
      expect(find.byKey(k('past_payment_sheet')), findsOneWidget);
    }

    testWidgets('blocked: ₹0 shows an error, Add payment keeps the sheet', (
      WidgetTester t,
    ) async {
      await _pump(t, _onboard);
      await openSheet(t);
      // The first press reveals the amount error; the second must still
      // add nothing.
      await tapSave(t, 'past_payment_save');
      expect(find.text('Each payment must be more than ₹0.'), findsOneWidget);
      await tapSave(t, 'past_payment_save');
      await t.pumpAndSettle();
      expect(find.byKey(k('past_payment_sheet')), findsOneWidget);
      expect(find.text('Each payment must be more than ₹0.'), findsOneWidget);
    });

    testWidgets('clean: a valid row closes the sheet with no red error', (
      WidgetTester t,
    ) async {
      await _pump(t, _onboard);
      await openSheet(t);
      await typeInto(t, 'past_payment_amount', '2000');
      expect(visibleFieldErrors(t), isEmpty);
      await tapSave(t, 'past_payment_save');
      final painted = await errorsPaintedWhilePumping(t, frames: 5);
      await t.pumpAndSettle();
      expect(painted, isEmpty);
      expect(find.byKey(k('past_payment_sheet')), findsNothing);
    });
  });

  group('reschedule', () {
    Future<SlowAckFirestore> open(WidgetTester t) async {
      final db = await _pump(
        t,
        '/contracts/c1',
        seed: stitchSeed(),
        today: kStitchToday,
      );
      await openLoanTab(t, 'Schedule');
      await t.ensureVisible(find.byKey(k('reschedule_5')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(k('reschedule_5')));
      await t.pumpAndSettle();
      return db;
    }

    testWidgets('blocked: more than the unpaid amount', (WidgetTester t) async {
      final db = await open(t);
      await typeInto(t, 'reschedule_amount', '12000');
      expect(
        find.text('Amount cannot exceed the unpaid ₹10,000.'),
        findsOneWidget,
      );
      expect(saveEnabled(t, 'reschedule_save'), isFalse);
      await expectBlocked(t, db, 'reschedule_save');
    });

    testWidgets('clean save: one reschedule, no red error while saving', (
      WidgetTester t,
    ) async {
      final db = await open(t);
      await typeInto(t, 'reschedule_amount', '4000');
      await expectCleanSave(t, db, 'reschedule_save');
    });
  });

  group('cancel loan', () {
    Future<SlowAckFirestore> open(WidgetTester t) async {
      final c = contractFor(
        'b1',
        'c7',
        loanNo: 7,
        sanctionedRs: 30000,
        installmentRs: 10000,
        firstDue: d(2023, 10, 31),
      );
      final seed = LedgerSeed()
        ..borrowers.add(anita())
        ..contracts.add(c)
        ..transactions.add(
          txFor(c, 'c7-d', 30000, d(2023, 10, 24), type: TxType.disbursement),
        );
      final db = await _pump(t, '/contracts/c7', seed: seed);
      await t.tap(find.byKey(k('action_bar_overflow')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(k('cancel_loan')));
      await t.pumpAndSettle();
      return db;
    }

    testWidgets('blocked: no reason, Confirm writes nothing', (
      WidgetTester t,
    ) async {
      final db = await open(t);
      final before = await activityCount(t, db);
      expect(saveEnabled(t, 'cancel_loan_confirm'), isFalse);
      await tapSave(t, 'cancel_loan_confirm');
      await pumpFrames(t);
      expect(await activityCount(t, db), before);
      expect(find.byKey(k('cancel_loan_dialog')), findsOneWidget);
    });

    testWidgets('clean save: one cancellation, no red error while saving', (
      WidgetTester t,
    ) async {
      final db = await open(t);
      await t.enterText(
        find.byKey(k('cancel_loan_reason')),
        'Entered by mistake',
      );
      await t.pump();
      await expectCleanSave(t, db, 'cancel_loan_confirm');
    });
  });

  group('rollover', () {
    Future<SlowAckFirestore> open(WidgetTester t) async {
      final db = SlowAckFirestore();
      await pay.pumpPayments(
        t,
        initial: '/contracts/c1/rollover',
        firestore: db,
      );
      return db;
    }

    testWidgets('blocked: new loan below the old balance', (
      WidgetTester t,
    ) async {
      final db = await open(t);
      await showStep(t, 'terms');
      await typeInto(t, 'sanctioned_field', '70000');
      await typeInto(t, 'upfront_flat_field', '7000');
      expect(find.byKey(k('settle_invalid')), findsOneWidget);
      // Save on the review writes nothing and jumps back to the amount.
      await showStep(t, 'review');
      final before = await activityCount(t, db, 'co-1');
      await tapSave(t, 'rollover_confirm');
      await errorsPaintedWhilePumping(t, frames: 5);
      expect(await activityCount(t, db, 'co-1'), before);
      expect(find.byKey(k('rollover_page_terms')), findsOneWidget);
      expect(find.byKey(k('settle_invalid')), findsOneWidget);
    });

    testWidgets('clean save: one rollover, no red error while saving', (
      WidgetTester t,
    ) async {
      final db = await open(t);
      await showStep(t, 'terms');
      await typeInto(t, 'upfront_flat_field', '7000');
      await showStep(t, 'review');
      await expectCleanSave(t, db, 'rollover_confirm');
    });
  });
}
