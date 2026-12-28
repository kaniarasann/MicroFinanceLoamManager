import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/calendar/presentation/screens/calendar_screen.dart';
import 'package:nordic_ledger/features/dashboard/application/portfolio_providers.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:nordic_ledger/features/dashboard/presentation/widgets/collections_chart.dart';
import 'package:nordic_ledger/features/overdue/presentation/screens/overdue_screen.dart';

import '../../domain/ledger/interest_fixtures.dart' show interestLoan, itx, r;
import 'dashboard_test_support.dart';

/// Sprint 11d (Task 50 A), today Tue 7 Nov 2023. Interest loan c7 (Loan
/// #07, Ravi Kumar): ₹10,000 at 2% a week from Mon 30 Oct; ₹200 paid on
/// 6 Nov settles the 30 Oct period, so the 6 Nov period (₹200) is 1 day
/// late. Interest earned this month ₹200, principal recovered ₹0.
final Contract kInterest = interestLoan(
  id: 'c7',
  loanNo: 7,
  firstDue: d(2023, 10, 30),
  disbursedOn: d(2023, 10, 23),
);

Future<void> addInterestLoan(
  WidgetTester tester,
  FakeFirebaseFirestore db,
) async {
  await tester.runAsync(() async {
    final refs = TypedRefs(db);
    await refs.contract(kCid, kInterest.id).set(kInterest);
    for (final t in <LedgerTransaction>[
      itx(
        'c7-d',
        10000,
        d(2023, 10, 23),
        type: TxType.disbursement,
        contractId: 'c7',
      ),
      itx('c7-p1', 200, d(2023, 11, 6), contractId: 'c7'),
    ]) {
      await refs.transaction(kCid, t.id).set(t);
    }
  });
  await pumpFrames(tester);
}

Finder inside(String key, String text) =>
    find.descendant(of: find.byKey(k(key)), matching: find.text(text));

void main() {
  for (final width in <double>[400, 1024]) {
    final w = width.toInt();

    testWidgets('upfront-only company: no Interest earned card @$w', (
      WidgetTester tester,
    ) async {
      await pumpLedgerScreen(
        tester,
        const DashboardScreen(),
        width: width,
        seed: aggregatesFixture(),
      );
      await openBusinessOverview(tester);
      expect(find.byKey(k('kpi_collected')), findsOneWidget);
      expect(find.byKey(k('interest_earned_card')), findsNothing);
      expect(find.text('Interest earned this month'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('interest loan: Interest earned this month @$w', (
      WidgetTester tester,
    ) async {
      final db = await pumpLedgerScreen(
        tester,
        const DashboardScreen(),
        width: width,
        seed: aggregatesFixture(),
      );
      await addInterestLoan(tester, db);
      await openBusinessOverview(tester);
      expect(find.byKey(k('interest_earned_card')), findsOneWidget);
      expect(find.text('Interest earned this month'), findsOneWidget);
      expect(inside('interest_earned_value', '₹200'), findsOneWidget);
      expect(find.text('Principal recovered ₹0'), findsOneWidget);
      expect(find.text('From interest-per-period loans'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('overdue tracker lists the late period, no Reschedule @$w', (
      WidgetTester tester,
    ) async {
      final db = await pumpLedgerScreen(
        tester,
        const OverdueScreen(),
        width: width,
        height: 1600,
        seed: aggregatesFixture(),
        wrapInScaffold: false,
      );
      await addInterestLoan(tester, db);
      final card = find.byKey(k('overdue_loan_c7'));
      expect(card, findsOneWidget);
      expect(find.byKey(k('overdue_record_c7')), findsWidgets);
      if (width >= 840) {
        await tester.tap(card);
        await pumpFrames(tester);
        expect(find.byKey(k('overdue_detail_c7')), findsOneWidget);
        expect(find.text('Missed periods'), findsOneWidget);
        expect(find.textContaining('Period 2 · 6 Nov'), findsOneWidget);
      }
      expect(find.text('Reschedule'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('calendar shows the interest period, no Reschedule', (
    WidgetTester tester,
  ) async {
    final db = await pumpLedgerScreen(
      tester,
      const CalendarScreen(),
      width: 400,
      seed: aggregatesFixture(),
    );
    await addInterestLoan(tester, db);
    expect(
      find.bySemanticsLabel(RegExp(r'^Mon, 6 Nov, .*1 overdue')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(k('cal_day_2023-11-06')));
    await pumpFrames(tester);
    final row = find.byKey(k('due_row_c7_2'));
    expect(row, findsOneWidget);
    expect(
      find.descendant(
        of: row,
        matching: find.textContaining('Interest · period 2'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(k('due_record_c7_2')), findsOneWidget);
    expect(find.text('Reschedule'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('chart: interest periods count as due in the 8-week caption', (
    WidgetTester tester,
  ) async {
    final db = await pumpLedgerScreen(
      tester,
      const DashboardScreen(),
      width: 400,
    );
    await addInterestLoan(tester, db);
    await openBusinessOverview(tester);
    // Due 30 Oct ₹200 + 6 Nov ₹200; collected ₹200 on 6 Nov.
    expect(
      find.text('8 weeks collection rate 50% · ₹200 of ₹400'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        RegExp(r'8 weeks collection rate 50% · ₹200 of ₹400\.$'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  group('chart caption when nothing was due', () {
    Future<void> pumpChart(
      WidgetTester tester,
      List<CollectionBucket> buckets,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            collectionsSeriesProvider(
              ChartPeriod.weeks8,
            ).overrideWithValue(buckets),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: SingleChildScrollView(child: CollectionsChart()),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    CollectionBucket bucket(int dueRs, int collectedRs) => CollectionBucket(
      start: d(2023, 11, 6),
      end: d(2023, 11, 12),
      label: '6 Nov',
      due: r(dueRs),
      collected: r(collectedRs),
      isCurrent: true,
    );

    testWidgets('cash collected: "₹400 collected · nothing was due"', (
      WidgetTester tester,
    ) async {
      await pumpChart(tester, <CollectionBucket>[bucket(0, 400)]);
      expect(find.text('₹400 collected · nothing was due'), findsOneWidget);
      expect(find.textContaining('collection rate'), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp(r'₹400 collected · nothing was due\.$')),
        findsOneWidget,
      );
    });

    testWidgets('nothing collected either', (WidgetTester tester) async {
      await pumpChart(tester, <CollectionBucket>[bucket(0, 0)]);
      expect(find.text('Nothing due or collected in 8 weeks'), findsOneWidget);
    });
  });
}
