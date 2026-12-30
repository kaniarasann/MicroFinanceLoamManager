import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/schedule_generator.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/schedule_preview.dart';

List<PlannedInstallment> _daily(int n) => <PlannedInstallment>[
  for (var i = 1; i <= n; i++)
    PlannedInstallment(
      seq: i,
      dueDate: const CivilDate(2027, 1, 1).addDays(i - 1),
      amount: const Money.fromRupees(500),
    ),
];

Future<void> _pump(WidgetTester tester, int n, double scale) async {
  tester.view.physicalSize = const Size(360, 8000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 8000),
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(
          body: SingleChildScrollView(
            child: SchedulePreview(schedule: _daily(n)),
          ),
        ),
      ),
    ),
  );
}

void main() {
  for (final scale in <double>[1, 1.3]) {
    testWidgets('every row listed and dates line up past 9 and 99 @$scale', (
      WidgetTester tester,
    ) async {
      await _pump(tester, 120, scale);
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey<String>('preview_row_1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('preview_row_120')),
        findsOneWidget,
      );
      double leftOf(String text) => tester.getTopLeft(find.text(text)).dx;
      final first = leftOf('Fri, 1 Jan 2027');
      expect(leftOf('Sun, 10 Jan 2027'), first); // row 10
      expect(leftOf('Sat, 10 Apr 2027'), first); // row 100
    });
  }
}
