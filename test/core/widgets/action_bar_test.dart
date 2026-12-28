import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/action_bar.dart';

import '../../helpers/menu_bounds.dart';
import '../../helpers/pump_app.dart';

void main() {
  late List<String> taps;

  setUp(() => taps = <String>[]);

  PrimaryActionBar bar({List<BarAction>? secondary, String? label}) =>
      PrimaryActionBar(
        primary: BarAction(
          icon: Icons.payments_outlined,
          label: label ?? 'Record payment',
          onPressed: () => taps.add('primary'),
        ),
        secondary:
            secondary ??
            <BarAction>[
              BarAction(
                icon: Icons.event_repeat,
                label: 'Reschedule',
                onPressed: () => taps.add('reschedule'),
              ),
              BarAction(
                icon: Icons.undo,
                label: 'Reverse a payment',
                destructive: true,
                onPressed: () => taps.add('reverse'),
              ),
            ],
      );

  for (final width in <double>[360, 1280]) {
    testWidgets('primary fills the bar, overflow beside it '
        '(${width.toInt()}dp)', (WidgetTester tester) async {
      await pumpThemed(tester, bar(), width: width);
      final button = find.byType(FilledButton);
      expect(button, findsOneWidget);
      expect(tester.getSize(button).height, AppSizes.buttonHeight);
      expect(tester.getSize(button).width, greaterThan(width / 2));
      expect(find.byTooltip('More actions'), findsOneWidget);
      expect(
        tester.getSize(find.byTooltip('More actions')).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('primary uses the theme: navy, radius 8, no shadow', (
    WidgetTester tester,
  ) async {
    await pumpThemed(tester, bar());
    final material = tester.widget<Material>(
      find
          .descendant(
            of: find.byType(FilledButton),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(material.color, AppColors.primary);
    expect(material.elevation, 0);
    expect(
      (material.shape! as RoundedRectangleBorder).borderRadius,
      AppRadii.baseAll,
    );
  });

  testWidgets('tapping primary calls it', (WidgetTester tester) async {
    await pumpThemed(tester, bar());
    await tester.tap(find.byType(FilledButton));
    expect(taps, <String>['primary']);
  });

  testWidgets('overflow menu lists actions; destructive is terracotta', (
    WidgetTester tester,
  ) async {
    await pumpThemed(tester, bar());
    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    expect(find.text('Reschedule'), findsOneWidget);
    expect(find.byIcon(Icons.undo), findsOneWidget);

    final reverse = tester.widget<Text>(find.text('Reverse a payment'));
    final style = DefaultTextStyle.of(
      tester.element(find.text('Reverse a payment')),
    ).style.merge(reverse.style);
    expect(style.color, AppColors.overdue);
    expect(
      tester.getSize(find.widgetWithText(MenuItemButton, 'Reschedule')).height,
      greaterThanOrEqualTo(AppSizes.minTouchTarget),
    );

    await tester.tap(find.text('Reschedule'));
    await tester.pumpAndSettle();
    expect(taps, <String>['reschedule']);
    expect(find.text('Reverse a payment'), findsNothing);
  });

  testWidgets('no secondary actions: overflow hidden', (
    WidgetTester tester,
  ) async {
    await pumpThemed(tester, bar(secondary: const <BarAction>[]));
    expect(find.byTooltip('More actions'), findsNothing);
    expect(find.byType(MenuAnchor), findsNothing);
    expect(find.byType(FilledButton), findsOneWidget);
  });

  testWidgets('1.3x text at 360dp with a long label: no overflow', (
    WidgetTester tester,
  ) async {
    await pumpThemed(
      tester,
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: bar(label: 'Record payment for every open loan today'),
        ),
      ),
      width: 360,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('semantics: primary and overflow are labelled buttons', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpThemed(tester, bar());
    expect(
      tester.getSemantics(find.byType(FilledButton)),
      isSemantics(isButton: true, label: 'Record payment'),
    );
    expect(
      tester.getSemantics(find.byType(IconButton)),
      isSemantics(isButton: true, tooltip: 'More actions'),
    );
    handle.dispose();
  });

  // The ⋮ panel stays inside 16dp of both screen edges wherever the button
  // sits (end of a sticky bar, inline at the start, mid-screen), with
  // labels too long for the panel ellipsized and every item >= 48dp.
  for (final (width, scale) in menuBoundsSizes) {
    for (final (where, alignment) in <(String, AlignmentGeometry)>[
      ('end', AlignmentDirectional.centerEnd),
      ('start', AlignmentDirectional.centerStart),
      ('centre', Alignment.center),
    ]) {
      testWidgets('⋮ menu inside both 16dp edges: $where @$width ×$scale', (
        WidgetTester tester,
      ) async {
        await pumpThemed(
          tester,
          MediaQuery(
            data: MediaQueryData(
              size: Size(width, 900),
              textScaler: TextScaler.linear(scale),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Align(
                alignment: alignment,
                child: PrimaryActionBar.overflowOnly(
                  overflowKey: const ValueKey<String>('overflow'),
                  secondary: <BarAction>[
                    BarAction(
                      icon: Icons.edit_outlined,
                      label: 'Rename loan',
                      onPressed: () {},
                    ),
                    BarAction(
                      icon: Icons.undo,
                      label:
                          'Reverse the opening balance of this onboarded '
                          'loan and every later payment',
                      destructive: true,
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
          width: width,
        );
        final button = tester.getRect(
          find.byKey(const ValueKey<String>('overflow')),
        );
        await tester.tap(find.byKey(const ValueKey<String>('overflow')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final label = '$where @$width ×$scale';
        expectMenuInsideScreen(tester, width, label);
        final panel = openMenuPanel(tester);
        // Under the button, end-aligned to it as far as the screen allows.
        expect(panel.top, greaterThanOrEqualTo(button.bottom), reason: label);
        expect(
          panel.right,
          lessThanOrEqualTo(
            button.right < width - 16 ? button.right + 0.5 : width - 16,
          ),
          reason: label,
        );
        if (button.right - panel.width >= 16) {
          expect(panel.right, closeTo(button.right, 0.5), reason: label);
        }
        // The long label ellipsizes on one line.
        final para = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.textContaining('Reverse the opening'),
            matching: find.byType(RichText),
          ),
        );
        expect(para.didExceedMaxLines, isTrue, reason: label);
      });
    }
  }
}
