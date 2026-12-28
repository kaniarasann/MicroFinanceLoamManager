import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../../helpers/menu_bounds.dart';
import 'contract_test_support.dart' as cs;
import 'contract_widget_harness.dart' as ch;
import 'loan_detail_test_helpers.dart';

/// Sprint 6 attempt 4: the Loan detail ⋮ (the owner's longest menu) stays
/// inside 16dp of both screen edges, on the active loan's sticky bar and
/// the closed loan's inline bar, on phones and tablets.
void main() {
  for (final (width, scale) in menuBoundsSizes) {
    for (final status in <ContractStatus>[
      ContractStatus.active,
      ContractStatus.closed,
    ]) {
      testWidgets('owner ⋮ inside both 16dp edges: ${status.name} '
          '@$width ×$scale', (WidgetTester tester) async {
        final seed = cs.stitchSeed();
        seed.contracts[0] = seed.contracts[0].copyWith(status: status);
        await ch.pumpContracts(
          tester,
          initial: '/contracts/c1',
          width: width,
          height: 2400,
          textScale: scale,
          seed: seed,
          today: cs.kStitchToday,
        );
        await openLoanMenu(tester);
        final where = '${status.name} @$width ×$scale';
        expect(tester.takeException(), isNull, reason: where);
        expect(
          find.byKey(const ValueKey<String>('menu_rename_loan')),
          findsOneWidget,
        );
        expectMenuInsideScreen(tester, width, where);
        await closeLoanMenu(tester);
      });
    }
  }
}
