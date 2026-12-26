import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/money_text.dart';
import 'package:nordic_ledger/core/widgets/status_pill.dart';
import 'package:nordic_ledger/core/widgets/summary_header.dart';

import '../../helpers/pump_app.dart';

Widget _header({String title = 'Ravi Kumar'}) => SingleChildScrollView(
  child: SummaryHeader(
    title: title,
    subtitle: '+91 98450 12890 · Since 12 Mar 2025',
    heroLabel: 'Outstanding',
    heroAmount: const Money.fromRupees(1234567),
    stats: const <SummaryStat>[
      SummaryStat(label: 'Collected', money: Money(25000000)),
      SummaryStat(
        label: 'Overdue',
        money: Money(1200000),
        kind: StatusKind.overdue,
      ),
      SummaryStat(label: 'Open loans', text: '3'),
    ],
    pills: const <StatusPill>[
      StatusPill(
        label: 'Overdue · 3 days',
        kind: StatusKind.overdue,
        icon: Icons.error_outline,
      ),
      StatusPill(label: 'Promise open', kind: StatusKind.upcoming),
      StatusPill(label: 'Reliability 72', kind: StatusKind.info),
    ],
  ),
);

void main() {
  for (final width in <double>[360, 1280]) {
    testWidgets('renders every part at ${width.toInt()}dp', (
      WidgetTester tester,
    ) async {
      await pumpThemed(tester, _header(), width: width);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('₹12,34,567'), findsOneWidget);
      expect(find.text('Outstanding'), findsOneWidget);
      expect(find.text('Collected'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.byType(StatusPill), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('hero is MoneyText in currencyDisplay; values are tabular', (
    WidgetTester tester,
  ) async {
    await pumpThemed(tester, _header());
    final hero = tester.widget<MoneyText>(find.byType(MoneyText).first);
    expect(hero.style, AppTextStyles.currencyDisplay);

    for (final text in <String>['₹12,34,567', '₹2,50,000', '3']) {
      final style = tester.widget<Text>(find.text(text)).style!;
      expect(
        style.fontFeatures,
        contains(const FontFeature.tabularFigures()),
        reason: text,
      );
    }
    final overdue = tester.widget<Text>(find.text('₹12,000')).style!;
    expect(overdue.color, AppColors.overdue);
    expect(
      tester
          .widget<Text>(find.text('+91 98450 12890 · Since 12 Mar 2025'))
          .style!
          .fontFeatures,
      contains(const FontFeature.tabularFigures()),
    );
  });

  testWidgets('optional parts are omitted', (WidgetTester tester) async {
    await pumpThemed(tester, const SummaryHeader(title: 'Vault'));
    expect(find.text('Vault'), findsOneWidget);
    expect(find.byType(MoneyText), findsNothing);
    expect(find.byType(StatusPill), findsNothing);
  });

  testWidgets('1.3x text at 360dp wraps without overflow', (
    WidgetTester tester,
  ) async {
    await pumpThemed(
      tester,
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: _header(title: 'Venkata Subramanian Lakshminarayanan'),
        ),
      ),
      width: 360,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('semantics: title is a header; stats read label + value', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpThemed(tester, _header());
    expect(
      tester.getSemantics(find.text('Ravi Kumar')),
      isSemantics(isHeader: true),
    );
    expect(
      tester.getSemantics(find.text('Collected')),
      isSemantics(label: 'Collected\n₹2,50,000'),
    );
    handle.dispose();
  });
}
