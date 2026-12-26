import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/features/dashboard/application/portfolio_providers.dart';
import 'package:nordic_ledger/features/dashboard/presentation/widgets/collections_chart.dart';

import '../../domain/ledger/interest_fixtures.dart' show r;

/// Device QA 26 Dec 2026: at 8W on a phone every 2nd label was shown and
/// the last was forced on too, so the last two collided ("14 De21 Dec").
void main() {
  const labels = <String>[
    '2 Nov',
    '9 Nov',
    '16 Nov',
    '23 Nov',
    '30 Nov',
    '7 Dec',
    '14 Dec',
    '21 Dec',
  ];
  final buckets = <CollectionBucket>[
    for (var i = 0; i < 8; i++)
      CollectionBucket(
        start: const CivilDate(2026, 11, 2).addDays(7 * i),
        end: const CivilDate(2026, 11, 8).addDays(7 * i),
        label: labels[i],
        due: r(1000),
        collected: r(500),
        isCurrent: i == 7,
      ),
  ];

  for (final (double width, double scale) in <(double, double)>[
    (360, 1),
    (412, 1),
    (360, 1.3),
  ]) {
    testWidgets('8W at ${width.toInt()}dp × $scale: the newest week is '
        'labelled and no two labels overlap', (WidgetTester tester) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            collectionsSeriesProvider(
              ChartPeriod.weeks8,
            ).overrideWithValue(buckets),
          ],
          child: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 1200),
              textScaler: TextScaler.linear(scale),
            ),
            child: MaterialApp(
              theme: AppTheme.light,
              home: const Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: CollectionsChart(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      final shown = <int, Rect>{
        for (var i = 0; i < buckets.length; i++)
          if (find.text(buckets[i].label).evaluate().isNotEmpty)
            i: tester.getRect(find.text(buckets[i].label)),
      };
      expect(shown.keys, contains(buckets.length - 1));
      final rects = shown.values.toList()
        ..sort((Rect a, Rect b) => a.left.compareTo(b.left));
      for (var k = 1; k < rects.length; k++) {
        expect(
          rects[k].left,
          greaterThanOrEqualTo(rects[k - 1].right),
          reason: 'labels ${shown.keys.toList()} overlap',
        );
      }
    });
  }
}
