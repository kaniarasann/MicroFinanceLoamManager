import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/inr_format.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/home_screen.dart';
import 'package:nordic_ledger/features/dashboard/presentation/widgets/collections_chart.dart';
import 'package:nordic_ledger/features/overdue/presentation/screens/overdue_screen.dart';
import 'package:nordic_ledger/features/vault/application/vault_providers.dart';
import 'package:nordic_ledger/features/vault/presentation/widgets/vault_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/features/dashboard/application/portfolio_providers.dart';
import 'package:nordic_ledger/features/dashboard/presentation/widgets/due_row_card.dart';

import 'dashboard_test_support.dart';

/// aggregatesFixture, today Tue 7 Nov 2023:
/// - c1 Loan #04 ₹1,00,000 (net ₹93,000), ₹10,000 paid; 7 Nov ₹10,000 due.
/// - c2 Loan #05 ₹50,000 (net ₹43,000), ₹5,000 paid (₹2,000 reversed);
///   31 Oct ₹5,000 overdue 7 days; 7 Nov ₹5,000 due.
/// - c3 Loan #02 rolled over, net ₹23,000, ₹30,000 collected.
Future<void> pumpDashboard(
  WidgetTester tester, {
  required double width,
  double height = 2600,
  Role role = Role.owner,
  LedgerSeed? seed,
  LaunchLog? launches,
  double textScale = 1,
}) async {
  await pumpLedgerScreen(
    tester,
    const DashboardScreen(),
    width: width,
    height: height,
    role: role,
    seed: seed ?? aggregatesFixture(),
    launches: launches,
    textScale: textScale,
  );
}

Finder inKpi(String key, String text) =>
    find.descendant(of: find.byKey(k(key)), matching: find.text(text));

ProviderContainer containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(DashboardScreen)));

void main() {
  // E2E 21 Dec 2026: a payment made ahead of its due date, on a day with
  // nothing due, showed "₹7,000" over "0 collected".
  testWidgets('Collected today: off-schedule payment, nothing due', (
    WidgetTester tester,
  ) async {
    final seed = LedgerSeed();
    seed.borrowers.add(borrowerDoc('b1', 'Anita Sharma', '+919845012890'));
    final c1 = contractFor(
      'b1',
      'c1',
      loanNo: 1,
      sanctionedRs: 100000,
      installmentRs: 7000,
      firstDue: d(2023, 11, 14),
      totalPaidRs: 7000,
    );
    seed.contracts.add(c1);
    seed.transactions.addAll(<LedgerTransaction>[
      txFor(c1, 't-disb', 93000, d(2023, 11, 7), type: TxType.disbursement),
      txFor(c1, 't-p1', 7000, d(2023, 11, 7), mode: PaymentMode.upi),
    ]);
    await pumpDashboard(tester, width: 400, seed: seed);
    expect(inKpi('kpi_due_today', 'Nothing due today'), findsOneWidget);
    expect(inKpi('kpi_collected_today', '₹7,000'), findsOneWidget);
    expect(inKpi('kpi_collected_today', 'Nothing was due today'), findsOne);
    expect(inKpi('kpi_collected_today', '0 collected'), findsNothing);
  });

  testWidgets('Collected today: nothing due, nothing received', (
    WidgetTester tester,
  ) async {
    final seed = LedgerSeed();
    seed.borrowers.add(borrowerDoc('b1', 'Anita Sharma', '+919845012890'));
    seed.contracts.add(
      contractFor(
        'b1',
        'c1',
        loanNo: 1,
        sanctionedRs: 100000,
        installmentRs: 7000,
        firstDue: d(2023, 11, 14),
      ),
    );
    await pumpDashboard(tester, width: 400, seed: seed);
    expect(inKpi('kpi_collected_today', '₹0'), findsOneWidget);
    expect(inKpi('kpi_collected_today', 'Nothing collected yet'), findsOne);
  });

  for (final width in <double>[400, 1024]) {
    final w = width.toInt();

    testWidgets('Today KPI strip matches the recorded data @$w', (
      WidgetTester tester,
    ) async {
      await pumpDashboard(tester, width: width);
      expect(inKpi('kpi_due_today', '₹15,000'), findsOneWidget);
      expect(inKpi('kpi_due_today', '2 loans due'), findsOneWidget);
      expect(inKpi('kpi_collected_today', '₹0'), findsOneWidget);
      expect(inKpi('kpi_collected_today', '0 collected · 0% of due'), findsOne);
      expect(inKpi('kpi_overdue', '₹5,000'), findsOneWidget);
      expect(
        inKpi('kpi_overdue', '1 loan · highest 7 days late'),
        findsOneWidget,
      );
      expect(inKpi('kpi_promised_today', '₹0'), findsOneWidget);
      expect(inKpi('kpi_promised_today', 'None'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('business KPIs match the recorded data @$w', (
      WidgetTester tester,
    ) async {
      await pumpDashboard(tester, width: width);
      await openBusinessOverview(tester);
      expect(inKpi('kpi_net_disbursed', '₹1,59,000'), findsOneWidget);
      expect(inKpi('kpi_net_disbursed', '2 active loans'), findsOneWidget);
      expect(inKpi('kpi_receivable', '₹1,35,000'), findsOneWidget);
      expect(inKpi('kpi_collected', '₹45,000'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('chart, breakdown and due list @$w', (
      WidgetTester tester,
    ) async {
      await pumpDashboard(tester, width: width);
      await openBusinessOverview(tester);
      expect(find.text('Collections · last 8 weeks'), findsOneWidget);
      // Due in 8 weeks (from Mon 18 Sep): active ₹35,000 (24 / 31 Oct,
      // 7 Nov) + c3's settled 19 Sep row ₹10,000 (rolled over). Collected:
      // ₹15,000 active + ₹30,000 (30 Sep, c3) = 100%.
      expect(
        find.text('8 weeks collection rate 100% · ₹45,000 of ₹45,000'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('^Collections chart, last 8 weeks')),
        findsOneWidget,
      );

      final breakdown = find.byKey(k('receivable_breakdown'));
      expect(
        find.descendant(of: breakdown, matching: find.text('₹1,35,000')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(k('share_overdue')),
          matching: find.text('₹5,000'),
        ),
        findsOneWidget,
      );
      expect(find.text('Due today · 2'), findsOneWidget);
      expect(find.byKey(k('due_row_c1_2')), findsOneWidget);
      expect(find.byKey(k('due_row_c2_3')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('figure parity: tiles equal the portfolio metrics @$w', (
      WidgetTester tester,
    ) async {
      await pumpDashboard(tester, width: width);
      await openBusinessOverview(tester);
      final PortfolioMetrics m = containerOf(
        tester,
      ).read(portfolioProvider).requireValue;
      // The same values the old KpiGrid / Today due card rendered.
      expect(inKpi('kpi_due_today', formatInr(m.todayDue.amountDue)), findsOne);
      expect(
        inKpi('kpi_collected_today', formatInr(m.todayDue.received)),
        findsOne,
      );
      expect(inKpi('kpi_overdue', formatInr(m.totalOverdue)), findsOne);
      expect(
        inKpi('kpi_net_disbursed', formatInr(m.totalNetDisbursed)),
        findsOne,
      );
      expect(
        inKpi('kpi_receivable', formatInr(m.sanctionedReceivable)),
        findsOne,
      );
      expect(inKpi('kpi_collected', formatInr(m.totalCollected)), findsOne);
    });
  }

  testWidgets('compact 360 owner: header, 2×2 strip, due list, overview '
      'collapsed below it', (WidgetTester tester) async {
    await pumpDashboard(tester, width: 360);
    expect(find.byKey(k('dashboard_new_loan')), findsOneWidget);
    final due = tester.getTopLeft(find.byKey(k('kpi_due_today')));
    final col = tester.getTopLeft(find.byKey(k('kpi_collected_today')));
    final ovd = tester.getTopLeft(find.byKey(k('kpi_overdue')));
    final pro = tester.getTopLeft(find.byKey(k('kpi_promised_today')));
    expect(col.dy, due.dy);
    expect(ovd.dy, greaterThan(due.dy));
    expect(ovd.dx, due.dx);
    expect(pro.dy, ovd.dy);
    final list = tester.getTopLeft(find.byKey(k('due_today_list')));
    expect(list.dy, greaterThan(ovd.dy));
    final overview = tester.getTopLeft(find.byKey(k('business_overview')));
    expect(overview.dy, greaterThan(list.dy));
    // Collapsed: the business figures are not on screen.
    expect(find.byKey(k('kpi_net_disbursed')), findsNothing);
    expect(find.byKey(k('collections_chart')), findsNothing);
    expect(find.byKey(k('dashboard_vault')), findsNothing);

    await openBusinessOverview(tester);
    final net = tester.getTopLeft(find.byKey(k('kpi_net_disbursed')));
    final rec = tester.getTopLeft(find.byKey(k('kpi_receivable')));
    final tot = tester.getTopLeft(find.byKey(k('kpi_collected')));
    expect(rec.dy, net.dy);
    expect(tot.dy, greaterThan(net.dy));
    final chart = tester.getTopLeft(find.byKey(k('collections_chart')));
    final breakdown = tester.getTopLeft(find.byKey(k('receivable_breakdown')));
    expect(chart.dy, greaterThan(tot.dy));
    expect(breakdown.dy, greaterThan(chart.dy));
    expect(find.byKey(k('dashboard_vault')), findsOneWidget);
    expect(find.text('12M'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the overview state is kept for the session', (
    WidgetTester tester,
  ) async {
    await pumpLedgerScreen(
      tester,
      const HomeScreen(),
      width: 360,
      height: 2600,
      seed: aggregatesFixture(),
      wrapInScaffold: false,
    );
    expect(find.byKey(k('collections_chart')), findsNothing);
    await openBusinessOverview(tester);
    expect(find.byKey(k('collections_chart')), findsOneWidget);
    // Switch tabs: the Today body is rebuilt, the section stays open.
    final bar = find.byType(NavigationBar);
    await tester.tap(find.descendant(of: bar, matching: find.text('Calendar')));
    await pumpFrames(tester);
    expect(find.byType(DashboardScreen), findsNothing);
    await tester.tap(find.descendant(of: bar, matching: find.text('Today')));
    await pumpFrames(tester);
    expect(find.byKey(k('collections_chart')), findsOneWidget);
  });

  for (final width in <double>[1024, 1280]) {
    testWidgets('expanded ${width.toInt()} owner: today 8 | overview 4, '
        'open, 4-up strip, 12M option', (WidgetTester tester) async {
      await pumpDashboard(tester, width: width, height: 2000);
      final ys = <double>{
        for (final key in <String>[
          'kpi_due_today',
          'kpi_collected_today',
          'kpi_overdue',
          'kpi_promised_today',
        ])
          tester.getTopLeft(find.byKey(k(key))).dy,
      };
      expect(ys, hasLength(1));
      final list = tester.getRect(find.byKey(k('due_today_list')));
      final overview = tester.getRect(find.byKey(k('business_overview')));
      expect(overview.left, greaterThan(list.right));
      expect(list.width, greaterThan(overview.width * 1.8));
      // Open by default: the business figures are in the side column.
      expect(find.byKey(k('kpi_net_disbursed')), findsOneWidget);
      expect(find.byKey(k('collections_chart')), findsOneWidget);
      expect(find.byKey(k('receivable_breakdown')), findsOneWidget);
      expect(find.byKey(k('dashboard_vault')), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(k('collections_chart'))).dx,
        greaterThan(list.right),
      );
      expect(find.text('12M'), findsOneWidget);
      // The rail FAB carries "New loan" on expanded windows.
      expect(find.byKey(k('dashboard_new_loan')), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('12M'));
      await pumpFrames(tester);
      expect(find.text('Collections · last 12 months'), findsOneWidget);
    });
  }

  for (final width in <double>[360, 1280]) {
    testWidgets('collector @${width.toInt()}: no Business overview and no '
        'business / Vault providers', (WidgetTester tester) async {
      await pumpDashboard(tester, width: width, role: Role.collector);
      expect(find.byKey(k('kpi_due_today')), findsOneWidget);
      expect(find.byKey(k('kpi_collected_today')), findsOneWidget);
      expect(find.byKey(k('kpi_overdue')), findsOneWidget);
      expect(find.byKey(k('kpi_promised_today')), findsOneWidget);
      expect(find.byKey(k('due_today_list')), findsOneWidget);
      expect(find.byKey(k('business_overview')), findsNothing);
      expect(find.text('Business overview'), findsNothing);
      for (final key in <String>[
        'kpi_net_disbursed',
        'kpi_receivable',
        'kpi_collected',
        'collections_chart',
        'receivable_breakdown',
        'interest_earned_card',
        'dashboard_vault',
      ]) {
        expect(
          find.byKey(k(key), skipOffstage: false),
          findsNothing,
          reason: key,
        );
      }
      expect(find.byType(CollectionsChart, skipOffstage: false), findsNothing);
      expect(find.byType(VaultCard, skipOffstage: false), findsNothing);
      final c = containerOf(tester);
      for (final p in ChartPeriod.values) {
        expect(c.exists(collectionsSeriesProvider(p)), isFalse);
      }
      expect(c.exists(vaultBalancesProvider), isFalse);
      // The today column spans the full width for a collector.
      expect(
        tester.getSize(find.byKey(k('due_today_list'))).width,
        greaterThan(width / 2),
      );
      expect(find.byKey(k('dashboard_new_loan')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('owner sanity: the overview attaches the chart series', (
    WidgetTester tester,
  ) async {
    await pumpDashboard(tester, width: 1280, height: 2000);
    expect(
      containerOf(tester).exists(collectionsSeriesProvider(ChartPeriod.weeks8)),
      isTrue,
    );
  });

  testWidgets('6M toggle and the collection-rate summary', (
    WidgetTester tester,
  ) async {
    await pumpDashboard(tester, width: 400);
    await openBusinessOverview(tester);
    await tester.tap(find.text('6M'));
    await pumpFrames(tester);
    expect(find.text('Collections · last 6 months'), findsOneWidget);
    // Jun–Nov: due Sep ₹30,000 (c3) + Oct ₹20,000 + Nov ₹60,000;
    // collected ₹45,000.
    expect(
      find.text('6 months collection rate 40% · ₹45,000 of ₹1,10,000'),
      findsOneWidget,
    );
  });

  testWidgets('tapping a bar shows the tooltip', (WidgetTester tester) async {
    await pumpDashboard(tester, width: 400);
    await openBusinessOverview(tester);
    final chart = find.byKey(k('collections_chart'));
    await tester.ensureVisible(chart);
    await pumpFrames(tester);
    // The last (current) week's bar sits at the right edge of the plot.
    final plot = find.descendant(
      of: chart,
      matching: find.byWidgetPredicate(
        (Widget wd) => wd.runtimeType.toString() == 'BarChart',
      ),
    );
    final p = tester.getRect(plot);
    await tester.tapAt(Offset(p.right - 20, p.bottom - 40));
    await pumpFrames(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Due today filters', (WidgetTester tester) async {
    await pumpDashboard(tester, width: 400);
    expect(find.text('All (2)'), findsOneWidget);
    expect(find.text('Pending (2)'), findsOneWidget);
    expect(find.text('Collected (0)'), findsOneWidget);

    await tester.tap(find.byKey(k('due_filter_collected')));
    await pumpFrames(tester);
    expect(find.byKey(k('due_row_c1_2')), findsNothing);
    expect(find.text('Nothing collected yet today.'), findsOneWidget);

    await tester.tap(find.byKey(k('due_filter_pending')));
    await pumpFrames(tester);
    expect(find.byKey(k('due_row_c1_2')), findsOneWidget);
    expect(find.byKey(k('due_row_c2_3')), findsOneWidget);
  });

  testWidgets('selected chip uses primarySubtle (theme), not a navy fill', (
    WidgetTester tester,
  ) async {
    await pumpDashboard(tester, width: 400);
    final theme = Theme.of(tester.element(find.byKey(k('due_filter_all'))));
    expect(theme.chipTheme.selectedColor, const Color(0xFFEDF2F7));
    final chip = tester.widget<ChoiceChip>(find.byKey(k('due_filter_all')));
    expect(chip.selected, isTrue);
    expect(chip.selectedColor, isNull);
  });

  testWidgets('Record opens the payment route; Call opens the dialer', (
    WidgetTester tester,
  ) async {
    final launches = LaunchLog();
    await pumpDashboard(tester, width: 400, launches: launches);
    await tester.tap(find.byKey(k('due_call_c1_2')));
    await pumpFrames(tester);
    expect(launches.launched.single.toString(), 'tel:+919812345678');

    await tester.tap(find.byKey(k('due_record_c1_2')));
    await pumpFrames(tester);
    expect(find.byKey(k('contract_pay_c1')), findsOneWidget);
  });

  group('KPI tile tap-through', () {
    testWidgets('Overdue opens the tracker', (WidgetTester tester) async {
      await pumpDashboard(tester, width: 400);
      await tester.tap(find.byKey(k('kpi_overdue')));
      await pumpFrames(tester);
      expect(find.byType(OverdueScreen), findsOneWidget);
    });

    testWidgets('Collected today filters the list to Collected', (
      WidgetTester tester,
    ) async {
      await pumpDashboard(tester, width: 400);
      await tester.tap(find.byKey(k('kpi_collected_today')));
      await pumpFrames(tester);
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(k('due_filter_collected')))
            .selected,
        isTrue,
      );
      expect(find.byKey(k('due_row_c1_2')), findsNothing);
      expect(find.text('Nothing collected yet today.'), findsOneWidget);

      // Due today goes back to All and scrolls to the list.
      await tester.tap(find.byKey(k('kpi_due_today')));
      await pumpFrames(tester);
      expect(
        tester.widget<ChoiceChip>(find.byKey(k('due_filter_all'))).selected,
        isTrue,
      );
      expect(find.byKey(k('due_row_c1_2')), findsOneWidget);
    });

    testWidgets('Due today scrolls the list into view', (
      WidgetTester tester,
    ) async {
      // A short window: the list starts below the fold.
      await pumpDashboard(tester, width: 360, height: 500);
      final before = tester.getTopLeft(find.byKey(k('due_today_list'))).dy;
      await tester.tap(find.byKey(k('kpi_due_today')));
      await tester.pumpAndSettle();
      final after = tester.getTopLeft(find.byKey(k('due_today_list'))).dy;
      expect(after, lessThan(before));
    });

    testWidgets('Promised today without promises is not tappable', (
      WidgetTester tester,
    ) async {
      await pumpDashboard(tester, width: 400);
      await tester.tap(find.byKey(k('kpi_promised_today')));
      await pumpFrames(tester);
      expect(find.byKey(k('due_today_promises')), findsNothing);
      expect(find.byType(DashboardScreen), findsOneWidget);
    });
  });

  testWidgets('excess on a closed contract shows the excess row', (
    WidgetTester tester,
  ) async {
    await pumpDashboard(
      tester,
      width: 400,
      seed: withClosedExcess(aggregatesFixture()),
    );
    final row = find.byKey(k('excess_review'));
    expect(row, findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('₹800')), findsWidgets);
    expect(
      find.descendant(
        of: row,
        matching: find.text('1 loan has excess to review'),
      ),
      findsOneWidget,
    );
    // Above the KPI strip.
    expect(
      tester.getTopLeft(row).dy,
      lessThan(tester.getTopLeft(find.byKey(k('kpi_due_today'))).dy),
    );
    await tester.tap(find.byKey(k('excess_c9')));
    await pumpFrames(tester);
    expect(find.byKey(k('contract_detail_c9')), findsOneWidget);
  });

  testWidgets('several loans with excess: the row opens a list', (
    WidgetTester tester,
  ) async {
    final seed = withClosedExcess(aggregatesFixture());
    final c = contractFor(
      'b1',
      'c10',
      loanNo: 10,
      sanctionedRs: 10000,
      installmentRs: 10000,
      firstDue: d(2023, 9, 12),
      status: ContractStatus.closed,
      totalPaidRs: 10500,
    );
    seed.contracts.add(c);
    seed.transactions.addAll(<LedgerTransaction>[
      txFor(c, 't-c10-p1', 10000, d(2023, 9, 12)),
      txFor(c, 't-c10-p2', 500, d(2023, 11, 6)),
    ]);
    await pumpDashboard(tester, width: 400, seed: seed);
    expect(find.text('2 loans have excess to review'), findsOneWidget);
    expect(find.text('₹1,300'), findsOneWidget);
    await tester.tap(find.byKey(k('excess_review')));
    await pumpFrames(tester);
    expect(find.byKey(k('excess_review_list')), findsOneWidget);
    await tester.tap(find.byKey(k('excess_c10')));
    await pumpFrames(tester);
    expect(find.byKey(k('contract_detail_c10')), findsOneWidget);
  });

  for (final role in Role.values) {
    testWidgets('excess copy for ${role.name}s', (WidgetTester tester) async {
      await pumpDashboard(
        tester,
        width: 400,
        role: role,
        seed: withClosedExcess(aggregatesFixture()),
      );
      final ask = find.textContaining('Ask an owner to review and reverse');
      final open = find.textContaining('Open the loan to review and reverse');
      expect(ask, role == Role.collector ? findsOneWidget : findsNothing);
      expect(open, role == Role.owner ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('extension rows read "Added · missed on {date}"', (
    WidgetTester tester,
  ) async {
    // c2's 31 Oct shortfall is re-planned at the end (2 Jan 2024); its
    // card shows the source in the calendar / due lists.
    await pumpLedgerScreen(
      tester,
      const DueRowCardHost(),
      width: 400,
      seed: aggregatesFixture(),
    );
    expect(
      find.textContaining('Added · missed on 31 Oct (Inst. 2)'),
      findsOneWidget,
    );
  });

  for (final role in Role.values) {
    testWidgets('no excess row without excess (${role.name})', (
      WidgetTester tester,
    ) async {
      await pumpDashboard(tester, width: 400, role: role);
      expect(find.byKey(k('excess_review')), findsNothing);
      expect(
        find.byKey(k('dashboard_new_loan')),
        role == Role.owner ? findsOneWidget : findsNothing,
      );
    });
  }

  testWidgets('empty book: zero tiles, empty due list', (
    WidgetTester tester,
  ) async {
    await pumpDashboard(tester, width: 400, seed: LedgerSeed());
    expect(inKpi('kpi_due_today', '₹0'), findsOneWidget);
    expect(inKpi('kpi_due_today', 'Nothing due today'), findsOneWidget);
    expect(inKpi('kpi_overdue', 'Nothing overdue'), findsOneWidget);
    expect(find.text('No collections are due today.'), findsOneWidget);
    await openBusinessOverview(tester);
    expect(inKpi('kpi_net_disbursed', '₹0'), findsOneWidget);
  });

  for (final width in <double>[360, 400, 1024, 1280]) {
    testWidgets('survives text scale 1.3 @${width.toInt()}', (
      WidgetTester tester,
    ) async {
      await pumpDashboard(
        tester,
        width: width,
        height: 3600,
        textScale: 1.3,
        seed: withClosedExcess(aggregatesFixture()),
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(k('due_row_c2_3')), findsOneWidget);
      // 2×2 at large text, whatever the width.
      expect(
        tester.getTopLeft(find.byKey(k('kpi_overdue'))).dy,
        greaterThan(tester.getTopLeft(find.byKey(k('kpi_due_today'))).dy),
      );
      await openBusinessOverview(tester);
      expect(tester.takeException(), isNull);
    });
  }
}

/// Renders the extension row of c2 (2 Jan 2024) through [DueRowCard].
class DueRowCardHost extends ConsumerWidget {
  const DueRowCardHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const day = CivilDate(2024, 1, 2);
    final items = ref.watch(dueItemsProvider(day, day));
    if (items == null) return const SizedBox.shrink();
    return ListView(
      children: <Widget>[
        for (final i in items)
          if (i.isExtension) DueRowCard(item: i),
      ],
    );
  }
}
