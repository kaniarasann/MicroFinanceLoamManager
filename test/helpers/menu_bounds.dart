import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The open popup menu's panel: the nearest [Material] around the first
/// [MenuItemButton] that is taller than that item.
Rect openMenuPanel(WidgetTester tester) {
  final item = find.byType(MenuItemButton).first;
  final itemRect = tester.getRect(item);
  return find
      .ancestor(of: item, matching: find.byType(Material))
      .evaluate()
      .map(
        (Element e) => tester.getRect(
          find.byElementPredicate((Element x) => identical(x, e)),
        ),
      )
      .firstWhere((Rect m) => m.height > itemRect.height + 1);
}

/// The open menu's panel keeps 16dp from both screen edges, and every item
/// is at least 48dp tall and inside the panel.
void expectMenuInsideScreen(WidgetTester tester, double width, String where) {
  final panel = openMenuPanel(tester);
  expect(panel.left, greaterThanOrEqualTo(16 - 0.5), reason: '$where $panel');
  expect(
    panel.right,
    lessThanOrEqualTo(width - 16 + 0.5),
    reason: '$where $panel',
  );
  for (final e in find.byType(MenuItemButton).evaluate()) {
    final r = tester.getRect(
      find.byElementPredicate((Element x) => identical(x, e)),
    );
    expect(r.height, greaterThanOrEqualTo(48), reason: where);
    expect(r.left, greaterThanOrEqualTo(panel.left - 0.5), reason: where);
    expect(r.right, lessThanOrEqualTo(panel.right + 0.5), reason: where);
  }
}

/// The phone and tablet sizes every ⋮ menu must fit at.
const List<(double, double)> menuBoundsSizes = <(double, double)>[
  (360, 1),
  (360, 1.3),
  (412, 1.3),
  (1200, 1.3),
];
