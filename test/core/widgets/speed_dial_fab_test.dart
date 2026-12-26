import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/speed_dial_fab.dart';

void main() {
  late List<String> taps;

  setUp(() => taps = <String>[]);

  List<SpeedDialAction> actions([int n = 3]) => <SpeedDialAction>[
    SpeedDialAction(
      icon: Icons.add_card,
      label: 'New loan',
      onPressed: () => taps.add('loan'),
    ),
    SpeedDialAction(
      icon: Icons.call_outlined,
      label: 'Call',
      onPressed: () => taps.add('call'),
    ),
    SpeedDialAction(
      icon: Icons.chat_outlined,
      label: 'WhatsApp',
      onPressed: () => taps.add('whatsapp'),
    ),
  ].take(n).toList();

  Future<void> pump(
    WidgetTester tester,
    List<SpeedDialAction> list, {
    double? width,
    double textScale = 1,
  }) async {
    if (width != null) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: const Center(child: Text('Profile')),
          floatingActionButton: SpeedDialFab(actions: list),
        ),
      ),
    );
  }

  Finder mainButton() => find.byType(FloatingActionButton).last;

  testWidgets('empty list: no FAB', (WidgetTester tester) async {
    await pump(tester, const <SpeedDialAction>[]);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('one action: a plain extended FAB that runs it', (
    WidgetTester tester,
  ) async {
    await pump(tester, actions(1));
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.text('New loan'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('speed_dial_scrim')),
      findsNothing,
    );
    await tester.tap(find.text('New loan'));
    await tester.pumpAndSettle();
    expect(taps, <String>['loan']);
    expect(
      find.byKey(const ValueKey<String>('speed_dial_scrim')),
      findsNothing,
    );
  });

  for (final width in <double>[360, 1280]) {
    testWidgets('opens labelled mini-actions over a scrim '
        '(${width.toInt()}dp)', (WidgetTester tester) async {
      await pump(tester, actions(), width: width);
      expect(tester.getSize(mainButton()), const Size.square(AppSizes.fab));
      expect(
        tester.widget<FloatingActionButton>(mainButton()).backgroundColor ??
            AppTheme.light.floatingActionButtonTheme.backgroundColor,
        AppColors.primary,
      );
      expect(find.text('Call'), findsNothing);

      await tester.tap(mainButton());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('speed_dial_scrim')), findsOne);
      for (final label in <String>['New loan', 'Call', 'WhatsApp']) {
        expect(find.text(label), findsOneWidget);
        final row = find.ancestor(
          of: find.text(label),
          matching: find.byType(InkWell),
        );
        expect(
          tester.getSize(row.first).height,
          greaterThanOrEqualTo(AppSizes.minTouchTarget),
        );
      }
      final scrim = tester.widget<ColoredBox>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('speed_dial_scrim')),
          matching: find.byType(ColoredBox),
        ),
      );
      expect(scrim.color, AppColors.scrim);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('scrim tap closes', (WidgetTester tester) async {
    await pump(tester, actions());
    await tester.tap(mainButton());
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('speed_dial_scrim')),
      findsNothing,
    );
    expect(find.text('Call'), findsNothing);
    expect(taps, isEmpty);
  });

  testWidgets('main button toggles closed again', (WidgetTester tester) async {
    await pump(tester, actions());
    await tester.tap(mainButton());
    await tester.pumpAndSettle();
    await tester.tap(mainButton());
    await tester.pumpAndSettle();
    expect(find.text('Call'), findsNothing);
  });

  testWidgets('action tap runs it and closes', (WidgetTester tester) async {
    await pump(tester, actions());
    await tester.tap(mainButton());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Call'));
    await tester.pumpAndSettle();
    expect(taps, <String>['call']);
    expect(find.text('Call'), findsNothing);
  });

  testWidgets('back closes the dial instead of leaving the screen', (
    WidgetTester tester,
  ) async {
    await pump(tester, actions());
    await tester.tap(mainButton());
    await tester.pumpAndSettle();
    final handled = await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(handled, isTrue);
    expect(find.text('Call'), findsNothing);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('1.3x text at 360dp: no overflow when open', (
    WidgetTester tester,
  ) async {
    await pump(tester, actions(), width: 360, textScale: 1.3);
    await tester.tap(mainButton());
    await tester.pumpAndSettle();
    expect(find.text('WhatsApp'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('semantics: "Actions" with a collapsed / expanded state', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester, actions());
    expect(
      tester.getSemantics(find.bySemanticsLabel('Actions')),
      isSemantics(isButton: true, hasExpandedState: true, isExpanded: false),
    );
    await tester.tap(mainButton());
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Actions')),
      isSemantics(isButton: true, isExpanded: true),
    );
    expect(find.bySemanticsLabel('Call'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('scrimClearOf: the scrim stops at that widget, which stays '
      'tappable; the default still covers everything', (
    WidgetTester tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    final barKey = GlobalKey();
    var barTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Column(
            children: <Widget>[
              Expanded(
                child: Stack(
                  children: <Widget>[
                    const Positioned.fill(child: Text('Profile')),
                    Positioned(
                      right: 16,
                      bottom: 16,
                      child: SpeedDialFab(
                        scrimClearOf: barKey,
                        actions: <SpeedDialAction>[
                          for (final a in actions(2))
                            SpeedDialAction(
                              key: ValueKey<String>('action_${a.label}'),
                              icon: a.icon,
                              label: a.label,
                              onPressed: a.onPressed,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                key: barKey,
                height: 64,
                child: Center(
                  child: TextButton(
                    key: const ValueKey<String>('bar_button'),
                    onPressed: () => barTaps++,
                    child: const Text('Record payment'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byType(FloatingActionButton).first);
    await tester.pumpAndSettle();
    final scrim = tester.getRect(
      find.byKey(const ValueKey<String>('speed_dial_scrim')),
    );
    final bar = tester.getRect(find.byKey(barKey));
    expect(scrim.top, 0);
    expect(scrim.bottom, moreOrLessEquals(bar.top));
    // Action keys reach the rendered mini-action.
    expect(find.byKey(const ValueKey<String>('action_Call')), findsOneWidget);
    // The bar is not under the scrim: it takes the tap.
    await tester.tap(find.byKey(const ValueKey<String>('bar_button')));
    await tester.pump();
    expect(barTaps, 1);
    await tester.tap(find.byKey(const ValueKey<String>('action_Call')));
    await tester.pumpAndSettle();
    expect(taps, <String>['call']);
  });

  testWidgets('without scrimClearOf the scrim covers the whole overlay', (
    WidgetTester tester,
  ) async {
    await pump(tester, actions(), width: 400);
    await tester.tap(mainButton());
    await tester.pumpAndSettle();
    final scrim = tester.getRect(
      find.byKey(const ValueKey<String>('speed_dial_scrim')),
    );
    expect(scrim, const Rect.fromLTWH(0, 0, 400, 800));
  });
  testWidgets('one action: the extended FAB label is white on navy', (
    WidgetTester tester,
  ) async {
    await pump(tester, actions(1));
    final label = tester.widget<Text>(find.text('New loan'));
    final rendered = tester
        .renderObject<RenderParagraph>(find.text('New loan'))
        .text
        .style;
    expect(label.style?.color ?? rendered?.color, AppColors.onPrimary);
    expect(rendered?.color, AppColors.onPrimary);
  });
}
