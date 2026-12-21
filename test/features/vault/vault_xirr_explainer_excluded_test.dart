// Sprint 6 device check: a loan 90+ days overdue at both window edges is
// listed once in the explainer (one pill per edge), matching the panel count.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/vault_xirr.dart';
import 'package:nordic_ledger/domain/ledger/xirr.dart';
import 'package:nordic_ledger/features/vault/application/vault_xirr_providers.dart';
import 'package:nordic_ledger/features/vault/presentation/widgets/vault_xirr_explainer.dart';

import '../../helpers/pump_app.dart';

ExcludedOverdueLoan _ex(
  String id,
  int no,
  String name,
  XirrEdge edge,
  CivilDate on,
  int days,
  int rupees,
) => ExcludedOverdueLoan(
  contractId: id,
  loanNo: no,
  borrowerName: name,
  edge: edge,
  on: on,
  daysOverdue: days,
  outstanding: Money.fromRupees(rupees),
);

VaultXirrFigures _figures(List<ExcludedOverdueLoan> excluded) =>
    VaultXirrFigures(
      xirr: VaultXirr(
        inputs: XirrInputs(
          window: const DateWindow(
            CivilDate(2026, 12, 20),
            CivilDate(2027, 1, 10),
          ),
          explainerRows: const <XirrExplainerRow>[],
          excludedOverdueLoans: excluded,
        ),
        lending: const XirrResult.notEnoughData(),
        netOfFunding: const XirrResult.notEnoughData(),
      ),
    );

void main() {
  testWidgets('a loan excluded at both edges is listed once', (
    WidgetTester tester,
  ) async {
    final figures = _figures(<ExcludedOverdueLoan>[
      _ex(
        'c1',
        1,
        'Overdue Test',
        XirrEdge.start,
        const CivilDate(2026, 12, 19),
        133,
        50000,
      ),
      _ex(
        'c2',
        4,
        'Ravi Kumar',
        XirrEdge.end,
        const CivilDate(2027, 1, 10),
        95,
        12000,
      ),
      _ex(
        'c1',
        1,
        'Overdue Test',
        XirrEdge.end,
        const CivilDate(2027, 1, 10),
        155,
        45000,
      ),
    ]);
    expect(figures.excludedLoanCount, 2);
    await pumpThemed(
      tester,
      SingleChildScrollView(child: VaultXirrExplainer(figures: figures)),
      width: 400,
      height: 3000,
    );
    expect(find.text('Loans left out, 90+ days overdue (2)'), findsOneWidget);
    expect(find.text('#1 Overdue Test'), findsOneWidget);
    expect(find.text('#4 Ravi Kumar'), findsOneWidget);
    expect(
      find.text('133 days overdue on 19 Dec 2026 (start)'),
      findsOneWidget,
    );
    expect(find.text('155 days overdue on 10 Jan 2027'), findsOneWidget);
    expect(find.text('95 days overdue on 10 Jan 2027'), findsOneWidget);
    // The row shows the latest (end) valuation.
    expect(find.text('₹45,000'), findsOneWidget);
    expect(find.text('₹50,000'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('none excluded: count 0 and "None."', (
    WidgetTester tester,
  ) async {
    await pumpThemed(
      tester,
      SingleChildScrollView(
        child: VaultXirrExplainer(
          figures: _figures(const <ExcludedOverdueLoan>[]),
        ),
      ),
      width: 400,
      height: 3000,
    );
    expect(find.text('Loans left out, 90+ days overdue (0)'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('vault_xirr_excluded')),
      findsOneWidget,
    );
  });
}
