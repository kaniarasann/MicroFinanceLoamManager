import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/step_flow_driver.dart';
import 'contract_test_support.dart';
import 'contract_widget_harness.dart';

/// The New loan form's optional "Number of instalments": ₹1,50,000 with
/// ₹15,000 upfront at ₹20,000 weekly, at compact and expanded widths and
/// 1.0× / 1.3× text.
void main() {
  const newLoan = '/contracts/new?borrowerId=b1';

  Future<FakeFirebaseFirestore> pumpTerms(
    WidgetTester tester, {
    required double width,
    required double scale,
  }) async {
    final db = await pumpContracts(
      tester,
      initial: newLoan,
      width: width,
      textScale: scale,
      seed: LedgerSeed()..borrowers.add(anita()),
    );
    await showStep(tester, 'amount');
    await typeInto(tester, 'sanctioned_field', '150000');
    await typeInto(tester, 'upfront_flat_field', '15000');
    await showStep(tester, 'schedule');
    await typeInto(tester, 'installment_field', '20000');
    return db;
  }

  Future<List<Map<String, dynamic>>> all(
    WidgetTester tester,
    FakeFirebaseFirestore db,
    String col,
  ) async {
    final snap = await tester.runAsync(
      () => db.collection('companies/$kCid/$col').get(),
    );
    return <Map<String, dynamic>>[for (final d in snap!.docs) d.data()]..sort(
      (a, b) => ((a['seq'] ?? 0) as int).compareTo((b['seq'] ?? 0) as int),
    );
  }

  Future<void> save(WidgetTester tester) async {
    await showStep(tester, 'review');
    await tester.ensureVisible(find.byKey(k('create_contract_submit')));
    await tester.tap(find.byKey(k('create_contract_submit')));
    await pumpFrames(tester);
  }

  for (final width in <double>[400, 1024]) {
    for (final scale in <double>[1, 1.3]) {
      final tag = '@${width.toInt()} ×$scale';

      testWidgets(
        'blank tenure: 7 × ₹20,000 + last ₹10,000, 8 rows saved $tag',
        (WidgetTester tester) async {
          final db = await pumpTerms(tester, width: width, scale: scale);
          expect(find.byKey(k('tenure_field')), findsOneWidget);
          expect(
            find.text(
              'Blank: 8 instalments, last ₹10,000. Fewer: the leftover is '
              'added to the last instalment.',
            ),
            findsOneWidget,
          );
          expect(find.text('8 cycles'), findsOneWidget);
          expect(
            find.text('8 instalments: 7 × ₹20,000 + last ₹10,000'),
            findsOneWidget,
          );
          expect(find.byKey(k('preview_row_8')), findsOneWidget);
          expect(find.byKey(k('preview_row_9')), findsNothing);
          expect(
            find.text('Outflow ₹1,35,000 · 7 × ₹20,000 + last ₹10,000'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);

          await save(tester);
          final contracts = await all(tester, db, 'contracts');
          expect(contracts, hasLength(1));
          expect(contracts.single['baseInstallmentCount'], 8);
          final inst = await all(tester, db, 'installments');
          expect(inst, hasLength(8));
          expect(inst.last['amountDuePaise'], 1000000);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets('tenure 7: last ₹30,000 previewed and saved $tag', (
        WidgetTester tester,
      ) async {
        final db = await pumpTerms(tester, width: width, scale: scale);
        await typeInto(tester, 'tenure_field', '7');
        expect(find.text('7 cycles'), findsOneWidget);
        expect(
          find.text('7 instalments: 6 × ₹20,000 + last ₹30,000'),
          findsOneWidget,
        );
        expect(find.byKey(k('preview_row_7')), findsOneWidget);
        expect(find.byKey(k('preview_row_8')), findsNothing);
        expect(
          find.text('Outflow ₹1,35,000 · 6 × ₹20,000 + last ₹30,000'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await save(tester);
        final contracts = await all(tester, db, 'contracts');
        expect(contracts, hasLength(1));
        expect(contracts.single['baseInstallmentCount'], 7);
        final inst = await all(tester, db, 'installments');
        expect(inst, hasLength(7));
        expect(inst.map((m) => m['amountDuePaise']), <int>[
          for (var i = 0; i < 6; i++) 2000000,
          3000000,
        ]);
        expect(tester.takeException(), isNull);
      });

      testWidgets('tenure 9: field error, Save blocked $tag', (
        WidgetTester tester,
      ) async {
        final db = await pumpTerms(tester, width: width, scale: scale);
        await typeInto(tester, 'tenure_field', '9');
        const message =
            'Choose 1 to 8 instalments. More would leave the last '
            'instalment at ₹0 or less.';
        expect(find.text(message), findsOneWidget);
        final field = tester.widget<TextField>(find.byKey(k('tenure_field')));
        expect(field.decoration!.errorText, message);
        // Not repeated on the installment amount.
        expect(find.byKey(k('schedule_preview')), findsNothing);
        expect(tester.takeException(), isNull);

        await save(tester);
        expect(await all(tester, db, 'contracts'), isEmpty);
        expect(await all(tester, db, 'installments'), isEmpty);
        // Save jumped back to the schedule page, which shows the error.
        await tester.pumpAndSettle();
        expect(find.byKey(k('new_loan_page_schedule')), findsOneWidget);
        expect(find.text(message), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  // Owner, 2026-12-30: an existing loan takes the same tenure as a new one.
  testWidgets('the onboarding form has the tenure field too', (
    WidgetTester tester,
  ) async {
    await pumpContracts(
      tester,
      initial: '/contracts/onboard?borrowerId=b1',
      seed: LedgerSeed()..borrowers.add(anita()),
    );
    await showStep(tester, 'schedule');
    expect(find.byKey(k('installment_field')), findsOneWidget);
    expect(find.byKey(k('tenure_field')), findsOneWidget);
  });
}
