import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/detail_section.dart';

import '../../helpers/pump_app.dart';

Widget _section({
  bool initiallyExpanded = false,
  bool? expanded,
  ValueChanged<bool>? onExpandedChanged,
  String title = 'More options',
}) => SingleChildScrollView(
  child: DetailSection(
    title: title,
    summary: '3 · ₹12,000',
    initiallyExpanded: initiallyExpanded,
    expanded: expanded,
    onExpandedChanged: onExpandedChanged,
    child: const TextField(key: ValueKey<String>('field')),
  ),
);

void main() {
  for (final width in <double>[360, 1280]) {
    testWidgets('renders collapsed at ${width.toInt()}dp', (
      WidgetTester tester,
    ) async {
      await pumpThemed(tester, _section(), width: width);
      expect(find.text('More options'), findsOneWidget);
      expect(find.text('3 · ₹12,000'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('field')), findsNothing);
      expect(
        tester.getSize(find.byType(InkWell)).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('summary uses tabular figures', (WidgetTester tester) async {
    await pumpThemed(tester, _section());
    final text = tester.widget<Text>(find.text('3 · ₹12,000'));
    expect(
      text.style!.fontFeatures,
      contains(const FontFeature.tabularFigures()),
    );
  });

  testWidgets('tap expands and collapses; body keeps its state', (
    WidgetTester tester,
  ) async {
    final changes = <bool>[];
    await pumpThemed(tester, _section(onExpandedChanged: changes.add));
    await tester.tap(find.text('More options'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('field')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey<String>('field')), 'x1');
    await tester.tap(find.text('More options'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('field')), findsNothing);
    expect(changes, <bool>[true, false]);

    await tester.tap(find.text('More options'));
    await tester.pumpAndSettle();
    expect(find.text('x1'), findsOneWidget);
  });

  testWidgets('initiallyExpanded shows the body', (WidgetTester tester) async {
    await pumpThemed(tester, _section(initiallyExpanded: true));
    expect(find.byKey(const ValueKey<String>('field')), findsOneWidget);
  });

  testWidgets('controlled mode follows [expanded] only', (
    WidgetTester tester,
  ) async {
    final requests = <bool>[];
    await pumpThemed(
      tester,
      _section(expanded: false, onExpandedChanged: requests.add),
    );
    await tester.tap(find.text('More options'));
    await tester.pumpAndSettle();
    expect(requests, <bool>[true]);
    expect(find.byKey(const ValueKey<String>('field')), findsNothing);

    // The parent opens it (e.g. an invalid field inside).
    await pumpThemed(
      tester,
      _section(expanded: true, onExpandedChanged: requests.add),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('field')), findsOneWidget);
  });

  testWidgets('1.3x text at 360dp: no overflow', (WidgetTester tester) async {
    await pumpThemed(
      tester,
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: _section(
          initiallyExpanded: true,
          title: 'Account, reference, notes and attachments',
        ),
      ),
      width: 360,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('semantics: a button with an expanded state', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpThemed(tester, _section());
    expect(
      tester.getSemantics(find.text('More options')),
      isSemantics(isButton: true, hasExpandedState: true, isExpanded: false),
    );
    await tester.tap(find.text('More options'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text('More options')),
      isSemantics(isButton: true, isExpanded: true),
    );
    handle.dispose();
  });
}
