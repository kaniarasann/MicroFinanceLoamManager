import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/choice_card.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('choice card selected state', (WidgetTester tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await pumpThemed(
      tester,
      Column(
        children: <Widget>[
          ChoiceCard(
            key: const ValueKey<String>('on'),
            title: 'New loan',
            body: 'You are giving money today.',
            icon: Icons.add_card,
            selected: true,
            onTap: () => taps++,
          ),
          ChoiceCard(
            key: const ValueKey<String>('off'),
            title: 'Existing loan',
            body: 'Money already given.',
            icon: Icons.history,
            selected: false,
            onTap: () => taps++,
          ),
        ],
      ),
      width: 360,
    );
    expect(
      tester.getSemantics(find.byKey(const ValueKey<String>('on'))),
      matchesSemantics(
        isSelected: true,
        hasSelectedState: true,
        isButton: true,
        hasTapAction: true,
        label: 'New loan\nYou are giving money today.',
      ),
    );
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey<String>('off'))).height,
      greaterThanOrEqualTo(AppSizes.choiceCardMinHeight),
    );
    await tester.tap(find.text('Existing loan'));
    expect(taps, 1);
    handle.dispose();
  });
}
