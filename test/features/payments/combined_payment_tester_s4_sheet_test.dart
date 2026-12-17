// Sprint 4 Tester: the combined payment sheet recomputes dues when the
// collection date changes, and a short amount that only reaches one loan
// blocks Save, at 400dp × 1.3 and 1024dp × 1.0.
import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/payments/presentation/screens/combined_payment_sheet.dart';

import '../contracts/contract_widget_harness.dart' show pumpFrames;
import 'payment_test_support.dart';

Key k(String v) => ValueKey<String>(v);

LedgerSeed _seed() {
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
  );
  final c3 = contractFor(
    'b1',
    'c3',
    loanNo: 3,
    sanctionedRs: 10000,
    installmentRs: 2000,
    firstDue: d(2023, 11, 7),
  );
  seed.contracts.addAll(<Contract>[c1, c2, c3]);
  seed.transactions.add(txFor(c1, 'tx-c1-p1', 10000, d(2023, 10, 31)));
  return seed;
}

Future<void> _pump(WidgetTester tester, double width, double scale) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 2400);
  addTearDown(tester.view.reset);
  final db = FakeFirebaseFirestore();
  await tester.runAsync(() async {
    await seedCompany(db);
    await _seed().writeTo(db);
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: contractOverrides(db, today: kToday),
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (BuildContext c, Widget? child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext c) => Center(
              child: FilledButton(
                key: k('open'),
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
  await tester.tap(find.byKey(k('open')));
  await pumpFrames(tester);
  await pumpFrames(tester);
}

String _text(WidgetTester tester, String key) => tester
    .widget<TextField>(
      find.descendant(of: find.byKey(k(key)), matching: find.byType(TextField)),
    )
    .controller!
    .text;

Future<void> _pickDate(WidgetTester tester, CivilDate day) async {
  final f = find.byKey(k('combined_date'));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await pumpFrames(tester);
  await tester.tap(find.byIcon(Icons.edit_outlined));
  await pumpFrames(tester);
  final mm = day.month.toString().padLeft(2, '0');
  final dd = day.day.toString().padLeft(2, '0');
  await tester.enterText(
    find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.byType(TextField),
    ),
    '$mm/$dd/${day.year}',
  );
  await tester.tap(find.text('OK'));
  await pumpFrames(tester);
  await pumpFrames(tester);
}

void main() {
  for (final (width, scale) in <(double, double)>[(400, 1.3), (1024, 1)]) {
    final tag = '@${width.toInt()}×$scale';

    testWidgets('changing the date recomputes dues, amount and shares $tag', (
      WidgetTester tester,
    ) async {
      await _pump(tester, width, scale);
      expect(_text(tester, 'combined_amount'), '22,000');
      // Back to Tue 31 Oct: c1's row is paid, c2 owes ₹5,000, c3 not due.
      await _pickDate(tester, d(2023, 10, 31));
      expect(find.text('3 active loans · ₹5,000 due now'), findsOneWidget);
      expect(_text(tester, 'combined_amount'), '5,000');
      expect(_text(tester, 'combined_share_c2'), '5,000');
      expect(_text(tester, 'combined_share_c1'), '');
      expect(_text(tester, 'combined_share_c3'), '');
      // Only one loan has a share: Save is blocked with the hint.
      expect(
        find.text(
          'Only one loan has a share. Use Record payment on that loan '
          'instead.',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<FilledButton>(find.byKey(k('combined_save'))).onPressed,
        isNull,
      );
      // And forward to today again.
      await _pickDate(tester, kToday);
      expect(_text(tester, 'combined_amount'), '22,000');
      expect(_text(tester, 'combined_share_c1'), '10,000');
      expect(_text(tester, 'combined_share_c2'), '10,000');
      expect(_text(tester, 'combined_share_c3'), '2,000');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a typed amount survives a date change; shares follow '
        'the new dues $tag', (WidgetTester tester) async {
      await _pump(tester, width, scale);
      final f = find.descendant(
        of: find.byKey(k('combined_amount')),
        matching: find.byType(TextField),
      );
      await tester.enterText(f, '12000');
      await tester.pump();
      await _pickDate(tester, d(2023, 10, 31));
      expect(_text(tester, 'combined_amount'), '12,000');
      // Suggested on 31 Oct: c2 ₹5,000 (its due), rest unassigned.
      expect(_text(tester, 'combined_share_c2'), '5,000');
      expect(
        tester.widget<FilledButton>(find.byKey(k('combined_save'))).onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
