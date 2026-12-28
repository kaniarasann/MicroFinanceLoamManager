import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/notice_stack.dart';
import 'package:nordic_ledger/core/widgets/status_pill.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/ledger_banner.dart';

import '../../helpers/pump_app.dart';

List<Widget> _banners(int n) => <Widget>[
  for (var i = 1; i <= n; i++)
    LedgerBanner(
      text: 'Notice $i: ₹${i}2,000 overdue since 1$i Dec',
      kind: StatusKind.overdue,
      icon: Icons.error_outline,
    ),
];

Widget _stack(int n, {String? label}) => SingleChildScrollView(
  child: NoticeStack(notices: _banners(n), semanticsLabel: label),
);

void main() {
  testWidgets('no notices renders nothing', (WidgetTester tester) async {
    await pumpThemed(tester, _stack(0));
    expect(find.byType(LedgerBanner), findsNothing);
    expect(tester.getSize(find.byType(NoticeStack)), Size.zero);
  });

  testWidgets('one notice renders just that banner', (
    WidgetTester tester,
  ) async {
    await pumpThemed(tester, _stack(1));
    expect(find.byType(LedgerBanner), findsOneWidget);
    expect(find.textContaining('more notice'), findsNothing);
  });

  for (final width in <double>[360, 1280]) {
    testWidgets('three notices: first + "2 more", reveal in place '
        '(${width.toInt()}dp)', (WidgetTester tester) async {
      await pumpThemed(tester, _stack(3), width: width);
      expect(find.byType(LedgerBanner), findsOneWidget);
      expect(find.textContaining('Notice 1'), findsOneWidget);
      expect(find.text('2 more notices'), findsOneWidget);
      final row = find.ancestor(
        of: find.text('2 more notices'),
        matching: find.byType(InkWell),
      );
      expect(
        tester.getSize(row).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );

      await tester.tap(find.text('2 more notices'));
      await tester.pumpAndSettle();
      expect(find.byType(LedgerBanner), findsNWidgets(3));
      expect(find.text(NoticeStack.fewerLabel), findsOneWidget);

      await tester.tap(find.text(NoticeStack.fewerLabel));
      await tester.pumpAndSettle();
      expect(find.byType(LedgerBanner), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('more label pluralises', () {
    expect(NoticeStack.moreLabel(1), '1 more notice');
    expect(NoticeStack.moreLabel(4), '4 more notices');
  });

  testWidgets('1.3x text at 360dp, expanded: no overflow', (
    WidgetTester tester,
  ) async {
    await pumpThemed(
      tester,
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: _stack(4),
      ),
      width: 360,
    );
    await tester.tap(find.text('3 more notices'));
    await tester.pumpAndSettle();
    expect(find.byType(LedgerBanner), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('semantics: count and the most important notice', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpThemed(tester, _stack(3, label: 'Overdue ₹12,000'));
    expect(
      find.bySemanticsLabel('3 notices. Most important: Overdue ₹12,000'),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(find.text('2 more notices')),
      isSemantics(isButton: true, hasExpandedState: true),
    );
    handle.dispose();
  });

  testWidgets('semantics without a label: just the count', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpThemed(tester, _stack(2));
    expect(find.bySemanticsLabel('2 notices'), findsOneWidget);
    handle.dispose();
  });
}
