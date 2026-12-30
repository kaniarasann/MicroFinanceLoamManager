import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/application/contract_draft.dart';
import 'package:nordic_ledger/features/contracts/application/onboarding_draft.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/onboarding_preview.dart';

// The owner's QA loan: ₹30,000, 8 weekly installments of ₹3,000 (last
// ₹9,000) from Wed 11 Nov 2026; today Wed 30 Dec 2026.
OnboardingDraft _draft(int collectedRupees) => OnboardingDraft(
  terms: const ContractDraft(
    sanctioned: Money.fromRupees(30000),
    upfrontInput: 300000,
    installmentAmount: Money.fromRupees(3000),
    frequency: Frequency.weekly,
    weekday: 3,
    firstDueDate: CivilDate(2026, 11, 11),
    disbursedOn: CivilDate(2026, 11, 4),
    tenure: 8,
  ),
  today: const CivilDate(2026, 12, 30),
  openingTotal: Money.fromRupees(collectedRupees),
);

Future<void> _pump(WidgetTester tester, OnboardingDraft d) =>
    tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            child: OnboardingPreview(projection: d.preview!),
          ),
        ),
      ),
    );

String _maturity(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey<String>('preview_maturity')))
    .data!;

void main() {
  testWidgets('a missed installment added at the end is explained', (
    WidgetTester tester,
  ) async {
    // ₹18,000 pays 1–6; #7 (23 Dec) is overdue and rolls to 6 Jan.
    await _pump(tester, _draft(18000));
    expect(_maturity(tester), 'Maturity 6 Jan 2027 · 6 of 8 paid · 1 added');
    expect(
      find.text(
        'The plan ended 30 Dec 2026. 1 missed installment is added at '
        'the end.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('nothing missed: the plan maturity, no added rows', (
    WidgetTester tester,
  ) async {
    // ₹21,000 pays 1–7; #8 (₹9,000) is due today, nothing overdue.
    await _pump(tester, _draft(21000));
    expect(_maturity(tester), 'Maturity 30 Dec 2026 · 7 of 8 paid');
    expect(find.textContaining('missed installment'), findsNothing);
  });
}
