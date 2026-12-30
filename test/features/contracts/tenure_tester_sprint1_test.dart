import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/data/contract_repository.dart';

import '../../helpers/step_flow_driver.dart';
import 'contract_test_support.dart';
import 'contract_widget_harness.dart';

/// Tester (Sprint 1) extra edge / failure cases for the optional tenure.
void main() {
  group('repository', () {
    late FakeFirebaseFirestore db;
    late ContractRepository repo;

    setUp(() async {
      db = FakeFirebaseFirestore();
      repo = ContractRepository(firestore: db, clock: clockAt(d(2023, 10, 24)));
      await seedCompany(db);
    });

    CreateContractCommand cmd({int? tenure, int sanctionedRs = 150000}) =>
        CreateContractCommand(
          cid: kCid,
          borrower: anita(),
          sanctioned: rs(sanctionedRs),
          upfrontMode: UpfrontMode.flat,
          upfrontInput: 1500000,
          installmentAmount: rs(20000),
          frequency: Frequency.weekly,
          preferredWeekday: 2,
          firstDueDate: d(2023, 10, 31),
          disbursedOn: d(2023, 10, 24),
          cachedNextLoanNo: 3,
          actor: kActor,
          tenure: tenure,
        );

    Future<List<Map<String, dynamic>>> inst() async => <Map<String, dynamic>>[
      for (final x
          in (await db.collection('companies/$kCid/installments').get()).docs)
        x.data(),
    ]..sort((a, b) => (a['seq'] as int).compareTo(b['seq'] as int));

    test('tenure 1: one row of the full sanctioned amount', () async {
      final r = await repo.createContract(cmd(tenure: 1));
      final c = (await db.doc('companies/$kCid/contracts/${r.id}').get())
          .data()!;
      expect(c['baseInstallmentCount'], 1);
      final rows = await inst();
      expect(rows, hasLength(1));
      expect(rows.single['amountDuePaise'], 15000000);
    });

    test('tenure 5 on an exact multiple equals blank (5 × ₹20,000)', () async {
      await repo.createContract(cmd(tenure: 5, sanctionedRs: 100000));
      final rows = await inst();
      expect(
        rows.map((m) => m['amountDuePaise']),
        List<int>.filled(5, 2000000),
      );
    });

    test('tenure 0 throws ValidationFailure and writes nothing', () async {
      await expectLater(
        repo.createContract(cmd(tenure: 0)),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        (await db.collection('companies/$kCid/contracts').get()).docs,
        isEmpty,
      );
    });
  });

  group('form', () {
    Future<FakeFirebaseFirestore> pumpTerms(WidgetTester tester) async {
      final db = await pumpContracts(
        tester,
        initial: '/contracts/new?borrowerId=b1',
        width: 400,
        seed: LedgerSeed()..borrowers.add(anita()),
      );
      await showStep(tester, 'amount');
      await typeInto(tester, 'sanctioned_field', '150000');
      await typeInto(tester, 'upfront_flat_field', '15000');
      await showStep(tester, 'schedule');
      await typeInto(tester, 'installment_field', '20000');
      return db;
    }

    Future<int> count(
      WidgetTester tester,
      FakeFirebaseFirestore db,
      String col,
    ) async {
      final snap = await tester.runAsync(
        () => db.collection('companies/$kCid/$col').get(),
      );
      return snap!.docs.length;
    }

    Future<void> save(WidgetTester tester) async {
      await showStep(tester, 'review');
      await tester.ensureVisible(find.byKey(k('create_contract_submit')));
      await tester.tap(find.byKey(k('create_contract_submit')));
      await pumpFrames(tester);
    }

    testWidgets('tenure 0 shows the range error and blocks Save', (
      WidgetTester tester,
    ) async {
      final db = await pumpTerms(tester);
      await typeInto(tester, 'tenure_field', '0');
      final f = tester.widget<TextField>(find.byKey(k('tenure_field')));
      expect(f.decoration!.errorText, startsWith('Choose 1 to 8 instalments'));
      await save(tester);
      expect(await count(tester, db, 'contracts'), 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('clearing a typed tenure restores the blank schedule', (
      WidgetTester tester,
    ) async {
      final db = await pumpTerms(tester);
      await typeInto(tester, 'tenure_field', '7');
      expect(find.text('7 cycles'), findsOneWidget);
      await typeInto(tester, 'tenure_field', '');
      expect(find.text('8 cycles'), findsOneWidget);
      expect(
        find.text('8 instalments: 7 × ₹20,000 + last ₹10,000'),
        findsOneWidget,
      );
      await save(tester);
      expect(await count(tester, db, 'installments'), 8);
      expect(tester.takeException(), isNull);
    });

    // Emulator review (2026-12-16): the blank helper read "Blank: 1
    // instalments, last ₹1,50,000" beside the "cannot exceed" error.
    String? helper(WidgetTester tester) => tester
        .widget<TextField>(find.byKey(k('tenure_field')))
        .decoration!
        .helperText;

    testWidgets('helper: generic when the instalment exceeds sanctioned', (
      WidgetTester tester,
    ) async {
      await pumpTerms(tester);
      await typeInto(tester, 'installment_field', '200007');
      expect(helper(tester), startsWith('Blank: sanctioned ÷ instalment'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('helper: singular for a one-instalment plan', (
      WidgetTester tester,
    ) async {
      await pumpTerms(tester);
      await typeInto(tester, 'installment_field', '150000');
      expect(helper(tester), 'Blank: 1 instalment of ₹1,50,000.');
      await typeInto(tester, 'installment_field', '20000');
      expect(helper(tester), startsWith('Blank: 8 instalments, last ₹10,000.'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('lowering sanctioned below a typed tenure flags the field', (
      WidgetTester tester,
    ) async {
      final db = await pumpTerms(tester);
      await typeInto(tester, 'tenure_field', '7');
      await showStep(tester, 'amount');
      await typeInto(tester, 'sanctioned_field', '100000');
      await showStep(tester, 'schedule');
      final f = tester.widget<TextField>(find.byKey(k('tenure_field')));
      expect(f.decoration!.errorText, startsWith('Choose 1 to 5 instalments'));
      await save(tester);
      expect(await count(tester, db, 'contracts'), 0);
      expect(tester.takeException(), isNull);
    });
  });
}
