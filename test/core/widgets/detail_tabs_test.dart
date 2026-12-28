import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/widgets/detail_tabs.dart';
import 'package:nordic_ledger/core/widgets/segmented_toggle.dart';

import '../../helpers/pump_app.dart';

void main() {
  late Map<String, int> builds;

  setUp(() => builds = <String, int>{});

  Widget list(String name) => ListView.builder(
    key: PageStorageKey<String>(name),
    itemCount: 60,
    itemBuilder: (BuildContext context, int i) =>
        SizedBox(height: 48, child: Text('$name row $i')),
  );

  DetailTab tab(String name) => DetailTab(
    label: name,
    builder: (BuildContext context) {
      builds.update(name, (int n) => n + 1, ifAbsent: () => 1);
      return list(name);
    },
  );

  Widget tabs({int initialIndex = 0, ValueChanged<int>? onChanged}) =>
      DetailTabs(
        initialIndex: initialIndex,
        onChanged: onChanged,
        tabs: <DetailTab>[
          tab('Loans'),
          tab('Promises'),
          tab('Files'),
          tab('Details'),
        ],
      );

  for (final width in <double>[360, 1280]) {
    testWidgets('renders the toggle and the first tab '
        '(${width.toInt()}dp)', (WidgetTester tester) async {
      await pumpThemed(tester, tabs(), width: width);
      expect(find.byType(SegmentedToggle<int>), findsOneWidget);
      expect(find.text('Loans row 0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a tab is built only when first selected, then kept alive', (
    WidgetTester tester,
  ) async {
    final changes = <int>[];
    await pumpThemed(tester, tabs(onChanged: changes.add));
    expect(builds, <String, int>{'Loans': 1});

    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();
    expect(builds.keys, containsAll(<String>['Loans', 'Files']));
    expect(builds.containsKey('Promises'), isFalse);
    expect(builds.containsKey('Details'), isFalse);
    expect(find.text('Files row 0'), findsOneWidget);
    expect(find.text('Loans row 0'), findsNothing);

    Finder loansScrollable({bool skipOffstage = true}) => find.descendant(
      of: find.byKey(
        const PageStorageKey<String>('Loans'),
        skipOffstage: skipOffstage,
      ),
      matching: find.byType(Scrollable, skipOffstage: skipOffstage),
      skipOffstage: skipOffstage,
    );
    final loansState = tester.state(loansScrollable(skipOffstage: false));
    await tester.tap(find.text('Loans'));
    await tester.pumpAndSettle();
    expect(tester.state(loansScrollable()), same(loansState));
    // Never-selected tabs are still not built.
    expect(builds.containsKey('Promises'), isFalse);
    expect(changes, <int>[2, 0]);
  });

  testWidgets('initialIndex selects and builds only that tab', (
    WidgetTester tester,
  ) async {
    await pumpThemed(tester, tabs(initialIndex: 1));
    expect(builds, <String, int>{'Promises': 1});
    expect(find.text('Promises row 0'), findsOneWidget);
  });

  testWidgets('each tab keeps its own scroll position', (
    WidgetTester tester,
  ) async {
    await pumpThemed(tester, tabs());
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Loans row 0'), findsNothing);

    await tester.tap(find.text('Promises'));
    await tester.pumpAndSettle();
    expect(find.text('Promises row 0'), findsOneWidget);

    await tester.tap(find.text('Loans'));
    await tester.pumpAndSettle();
    // Still scrolled: the Loans list kept its position.
    expect(find.text('Loans row 0'), findsNothing);
    expect(find.text('Loans row 20'), findsOneWidget);
  });

  testWidgets('1.3x text at 360dp: the toggle scrolls, no overflow', (
    WidgetTester tester,
  ) async {
    await pumpThemed(
      tester,
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
        child: DetailTabs(
          tabs: <DetailTab>[
            for (final name in <String>[
              'Loans and contracts',
              'Promises to pay',
              'Files and photos',
              'Borrower details',
            ])
              DetailTab(
                label: name,
                builder: (BuildContext context) => Text('$name body'),
              ),
          ],
        ),
      ),
      width: 360,
    );
    expect(tester.takeException(), isNull);
    expect(
      find.descendant(
        of: find.byType(SegmentedToggle<int>),
        matching: find.byType(SingleChildScrollView),
      ),
      findsOneWidget,
    );
  });

  testWidgets('unbounded height: only the selected tab takes space', (
    WidgetTester tester,
  ) async {
    await pumpThemed(
      tester,
      SingleChildScrollView(
        child: DetailTabs(
          tabs: <DetailTab>[
            DetailTab(
              label: 'One',
              builder: (BuildContext context) =>
                  const SizedBox(height: 400, child: Text('one body')),
            ),
            DetailTab(
              label: 'Two',
              builder: (BuildContext context) => const Text('two body'),
            ),
          ],
        ),
      ),
    );
    final tall = tester.getSize(find.byType(DetailTabs)).height;
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();
    expect(find.text('two body'), findsOneWidget);
    expect(find.text('one body'), findsNothing);
    expect(tester.getSize(find.byType(DetailTabs)).height, lessThan(tall));
    expect(tester.takeException(), isNull);
  });

  testWidgets('semantics: the selected tab is marked selected', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpThemed(tester, tabs());
    expect(
      tester.getSemantics(find.text('Loans')),
      isSemantics(isSelected: true, isButton: true),
    );
    expect(
      tester.getSemantics(find.text('Files')),
      isSemantics(isSelected: false),
    );
    handle.dispose();
  });
}
