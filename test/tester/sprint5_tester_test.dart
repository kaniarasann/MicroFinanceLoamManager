// UX redesign Sprint 5 — Tester gap tests for the rebuilt Today
// (Dashboard) and Loan detail screens (D1, D2, D6–D8, B2/B4).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/core/money/inr_format.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/core/widgets/notice_stack.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/application/contract_notices.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/contracts/presentation/screens/contract_detail_screen.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/contract_notice_list.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/loan_summary_header.dart';
import 'package:nordic_ledger/features/dashboard/application/portfolio_providers.dart';
import 'package:nordic_ledger/features/dashboard/application/promise_dashboard_providers.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:nordic_ledger/features/dashboard/presentation/widgets/collections_chart.dart';
import 'package:nordic_ledger/features/vault/presentation/widgets/vault_card.dart';

import '../domain/ledger/ledger_fixtures.dart' as lf;
import '../domain/ledger/promise_fixtures.dart';
import '../features/contracts/contract_test_support.dart' as cs;
import '../features/contracts/contract_widget_harness.dart' as ch;
import '../features/contracts/interest_widget_harness.dart' as iw;
import '../features/contracts/loan_detail_test_helpers.dart';
import '../features/dashboard/dashboard_test_support.dart';

Future<void> _pumpToday(
  WidgetTester tester, {
  double width = 360,
  Role role = Role.owner,
  LedgerSeed? seed,
  double textScale = 1,
}) => pumpLedgerScreen(
  tester,
  const DashboardScreen(),
  width: width,
  height: 2600,
  role: role,
  seed: seed ?? aggregatesFixture(),
  textScale: textScale,
);

Finder _inKpi(String key, String text) =>
    find.descendant(of: find.byKey(k(key)), matching: find.text(text));

ProviderContainer _today(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(DashboardScreen)));

/// An upfront loan with no payments, viewed late enough to be overdue.
ContractView _view(Contract c, List<LedgerTransaction> txs, CivilDate today) {
  final inst = lf.scheduleFor(c);
  return ContractView(
    projection: projectAny(
      contract: c,
      installments: inst,
      transactions: txs,
      today: today,
    ),
    installments: inst,
    transactions: txs,
  );
}

Future<void> _pumpNotices(
  WidgetTester tester,
  ContractView view,
  List<ContractNotice> notices,
) async {
  final router = GoRouter(
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext c, GoRouterState s) => Scaffold(
          body: ListView(
            children: <Widget>[
              ContractNoticeList(view: view, notices: notices),
            ],
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.light, routerConfig: router),
  );
  await tester.pump();
}

ContractNotice _n(ContractNoticeKind kind) => ContractNotice(
  kind: kind,
  severity: noticeSeverityOf(kind),
  tone: NoticeTone.info,
  title: 'T ${kind.name}',
);

void main() {
  group('Today (Task 11)', () {
    for (final width in <double>[360, 1280]) {
      testWidgets('T1 collector @${width.toInt()}: no owner oversight text '
          'or widget anywhere in the tree', (WidgetTester tester) async {
        await _pumpToday(tester, width: width, role: Role.collector);
        for (final text in <String>[
          'Business overview',
          'Net disbursed',
          'Sanctioned receivable',
          'Total collected',
          'Interest earned',
        ]) {
          expect(
            find.textContaining(text, skipOffstage: false),
            findsNothing,
            reason: text,
          );
        }
        expect(
          find.byType(CollectionsChart, skipOffstage: false),
          findsNothing,
        );
        expect(find.byType(VaultCard, skipOffstage: false), findsNothing);
        // Today's work is all there.
        for (final key in <String>[
          'kpi_due_today',
          'kpi_collected_today',
          'kpi_overdue',
          'kpi_promised_today',
        ]) {
          expect(find.byKey(k(key)), findsOneWidget, reason: key);
        }
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('T2 owner compact: overview collapsed; KPI strip equals '
        'PortfolioMetrics / PromiseDashboardStats', (
      WidgetTester tester,
    ) async {
      final seed = aggregatesFixture();
      seed.promises.add(
        promiseDoc(
          'pr-t2',
          contractId: 'c1',
          amount: lf.rs(10000),
          recordedOn: d(2023, 11, 6),
          promisedOn: d(2023, 11, 7),
          loanNo: 4,
        ),
      );
      await _pumpToday(tester, seed: seed);
      expect(find.text('Business overview'), findsOneWidget);
      // Collapsed: no business KPI or chart on stage.
      expect(find.byKey(k('kpi_net_disbursed')), findsNothing);
      expect(find.byKey(k('collections_chart')), findsNothing);
      final c = _today(tester);
      final m = c.read(portfolioProvider).requireValue;
      final stats = c.read(promiseDashboardStatsProvider);
      expect(stats, isNotNull);
      expect(
        _inKpi('kpi_due_today', formatInr(m.todayDue.amountDue)),
        findsOneWidget,
      );
      expect(
        _inKpi('kpi_collected_today', formatInr(m.todayDue.received)),
        findsOneWidget,
      );
      expect(_inKpi('kpi_overdue', formatInr(m.totalOverdue)), findsOneWidget);
      expect(stats!.dueTodayCount, 1);
      expect(
        _inKpi('kpi_promised_today', formatInr(stats.dueTodayAmount)),
        findsOneWidget,
      );
      // The strip sits above the (closed) overview.
      expect(
        tester.getTopLeft(find.byKey(k('kpi_due_today'))).dy,
        lessThan(tester.getTopLeft(find.text('Business overview')).dy),
      );
      await openBusinessOverview(tester);
      expect(find.byKey(k('kpi_net_disbursed')), findsOneWidget);
    });

    testWidgets('T3 Overdue tile uses effectiveOverdue: a held promise '
        'removes the loan from the figure', (WidgetTester tester) async {
      // Baseline: c2 is ₹5,000 overdue.
      await _pumpToday(tester);
      expect(_inKpi('kpi_overdue', '₹5,000'), findsOneWidget);

      final seed = aggregatesFixture();
      seed.promises.add(
        promiseDoc(
          'pr-t3',
          contractId: 'c2',
          amount: lf.rs(5000),
          recordedOn: d(2023, 11, 7),
          promisedOn: d(2023, 11, 9),
          loanNo: 5,
        ),
      );
      await _pumpToday(tester, seed: seed);
      final m = _today(tester).read(portfolioProvider).requireValue;
      expect(m.totalOverdue, lessThan(lf.rs(5000)));
      expect(_inKpi('kpi_overdue', formatInr(m.totalOverdue)), findsOneWidget);
      expect(_inKpi('kpi_overdue', '₹5,000'), findsNothing);
    });

    testWidgets('T4 excess row appears only with excess', (
      WidgetTester tester,
    ) async {
      await _pumpToday(tester);
      expect(find.byKey(k('excess_review'), skipOffstage: false), findsNothing);
      await _pumpToday(tester, seed: withClosedExcess(aggregatesFixture()));
      expect(find.byKey(k('excess_review')), findsOneWidget);
    });

    testWidgets('T5 a Paid (collected) due row has no Record button', (
      WidgetTester tester,
    ) async {
      final seed = aggregatesFixture();
      final c1 = seed.contracts.firstWhere((Contract c) => c.id == 'c1');
      seed.transactions.add(txFor(c1, 't-c1-today', 10000, d(2023, 11, 7)));
      await _pumpToday(tester, seed: seed);
      final row = find.byKey(k('due_row_c1_2'));
      expect(row, findsOneWidget);
      expect(find.byKey(k('due_record_c1_2')), findsNothing);
      expect(
        find.descendant(of: row, matching: find.text('Record')),
        findsNothing,
      );
      expect(
        find.descendant(of: row, matching: find.text('Collected')),
        findsWidgets,
      );
      // The other (pending) row still offers Record.
      expect(find.byKey(k('due_record_c2_3')), findsOneWidget);
    });

    testWidgets('T6 owner and collector Today at 360 × 1.3: no overflow', (
      WidgetTester tester,
    ) async {
      for (final role in Role.values) {
        await _pumpToday(tester, role: role, textScale: 1.3);
        expect(tester.takeException(), isNull, reason: role.name);
        if (role == Role.owner) {
          await openBusinessOverview(tester);
          expect(tester.takeException(), isNull);
        }
      }
    });
  });

  group('Loan detail (Task 12)', () {
    testWidgets('T7 ranking: overdue + rolled over to/from → overdue inline, '
        '"2 more notices", ranked order on expand', (
      WidgetTester tester,
    ) async {
      final c = lf.makeContract().copyWith(
        rolledOverToContractId: 'c-next',
        rolledOverFromContractId: 'c-prev',
      );
      final today = lf.d(2023, 12, 20);
      final view = _view(c, const <LedgerTransaction>[], today);
      final notices = contractNoticesFor(view, role: Role.owner, today: today);
      expect(
        notices.map((ContractNotice n) => n.kind).toList(),
        <ContractNoticeKind>[
          ContractNoticeKind.overdue,
          ContractNoticeKind.rolledOverTo,
          ContractNoticeKind.rolledOverFrom,
        ],
      );
      await _pumpNotices(tester, view, notices);
      expect(find.byKey(k('overdue_banner')), findsOneWidget);
      expect(find.byKey(k('rolled_over_to')), findsNothing);
      expect(find.byKey(k('rolled_over_from')), findsNothing);
      expect(find.text(NoticeStack.moreLabel(2)), findsOneWidget);
      await expandNotices(tester);
      final y = <double>[
        for (final key in <String>[
          'overdue_banner',
          'rolled_over_to',
          'rolled_over_from',
        ])
          tester.getTopLeft(find.byKey(k(key))).dy,
      ];
      expect(y[0], lessThan(y[1]));
      expect(y[1], lessThan(y[2]));
    });

    testWidgets('T8 ranking: excess + rolled over → excess on top; overdue '
        '> excess > rolled over by severity', (WidgetTester tester) async {
      final c = lf
          .makeContract(sanctioned: lf.rs(20000), installment: lf.rs(10000))
          .copyWith(rolledOverToContractId: 'c-next');
      final today = lf.d(2023, 12, 20);
      final view = _view(c, <LedgerTransaction>[
        lf.tx(c.id, lf.rs(10000), lf.d(2023, 10, 31)),
        lf.tx(c.id, lf.rs(10800), lf.d(2023, 11, 7)),
      ], today);
      expect(view.projection.hasExcess, isTrue);
      final notices = contractNoticesFor(
        view,
        role: Role.collector,
        today: today,
      );
      expect(
        notices.map((ContractNotice n) => n.kind).toList(),
        <ContractNoticeKind>[
          ContractNoticeKind.excess,
          ContractNoticeKind.rolledOverTo,
        ],
      );
      // Severity ranking for the three-way case (overdue, excess, rolled
      // over cannot co-occur on one upfront projection, so assert the
      // rank order directly and render it).
      expect(
        noticeSeverityOf(ContractNoticeKind.overdue).index,
        lessThan(noticeSeverityOf(ContractNoticeKind.excess).index),
      );
      expect(
        noticeSeverityOf(ContractNoticeKind.excess).index,
        lessThan(noticeSeverityOf(ContractNoticeKind.rolledOverTo).index),
      );
      await _pumpNotices(tester, view, <ContractNotice>[
        _n(ContractNoticeKind.overdue),
        _n(ContractNoticeKind.excess),
        _n(ContractNoticeKind.rolledOverTo),
      ]);
      expect(find.byKey(k('overdue_banner')), findsOneWidget);
      expect(find.byKey(k('excess_banner')), findsNothing);
      expect(find.text('2 more notices'), findsOneWidget);
    });

    testWidgets('T9 collector: no owner overflow items in either ⋮; '
        'Reschedule present for an overdue row', (WidgetTester tester) async {
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: cs.stitchSeed(),
        today: cs.kStitchToday,
        role: Role.collector,
      );
      await expectNoOwnerLoanActions(tester);
      expect(await loanMenuHas(tester, 'menu_reschedule'), isTrue);
      // The action bar's ⋮ mirrors it.
      await tester.tap(find.byKey(k('action_bar_overflow')));
      await tester.pumpAndSettle();
      for (final key in ownerLoanMenuKeys) {
        expect(find.byKey(k(key)), findsNothing, reason: key);
      }
      await closeLoanMenu(tester);
      // Collector keeps the primary action.
      expect(find.byKey(k('record_repayment')), findsOneWidget);
    });

    testWidgets('T10 interest loan (owner): no Reschedule in the ⋮ or on '
        'the Schedule tab', (WidgetTester tester) async {
      await iw.pumpInterest(
        tester,
        contract: iw.interestLoan(),
        today: iw.day(2026, 12, 28),
        txs: iw.referenceTxs(),
      );
      expect(await loanMenuHas(tester, 'menu_reschedule'), isFalse);
      await openLoanTab(tester, 'Schedule');
      expect(find.text('Reschedule'), findsNothing);
      expect(find.textContaining('Reschedule'), findsNothing);
    });

    testWidgets('T11 header: Balance = outstanding and Next due = the '
        'projection next due', (WidgetTester tester) async {
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: cs.stitchSeed(),
        today: cs.kStitchToday,
      );
      final view = ProviderScope.containerOf(
        tester.element(find.byType(ContractDetailScreen)),
      ).read(contractViewProvider('c1')).value!;
      final p = view.projection;
      final header = find.byType(LoanSummaryHeader);
      expect(
        find.descendant(
          of: header,
          matching: find.text(formatInr(p.outstanding)),
        ),
        findsOneWidget,
      );
      final next = p.nextDue;
      expect(next, isNotNull);
      final day = formatCivilDateDayMonth(next!.dueDate);
      final amount = formatInr(next.remaining);
      final hasNext = find.descendant(
        of: header,
        matching: find.byWidgetPredicate((Widget w) {
          final s = w is Text ? (w.data ?? w.textSpan?.toPlainText()) : null;
          return s != null && s.contains(day) && s.contains(amount);
        }),
      );
      expect(hasNext, findsWidgets);
      expect(find.text('Next due'), findsWidgets);
    });

    testWidgets('T12 Files tab has Add for the owner too', (
      WidgetTester tester,
    ) async {
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: cs.stitchSeed(),
        today: cs.kStitchToday,
      );
      await openLoanTab(tester, 'Files');
      final add = find.byKey(k('attachment_add'));
      expect(add, findsOneWidget);
      expect(tester.widget<OutlinedButton>(add).onPressed, isNotNull);
      expect(
        tester.getSize(add).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
    });

    testWidgets('T13 360 × 1.3 Stitch loan (owner + collector): every tab, '
        'no overflow', (WidgetTester tester) async {
      for (final role in Role.values) {
        await ch.pumpContracts(
          tester,
          initial: '/contracts/c1',
          width: 360,
          height: 2400,
          textScale: 1.3,
          role: role,
          seed: cs.stitchSeed(),
          today: cs.kStitchToday,
        );
        expect(tester.takeException(), isNull);
        for (final tab in <String>[
          'Schedule',
          'History',
          'Files',
          'Overview',
        ]) {
          await openLoanTab(tester, tab);
          expect(tester.takeException(), isNull, reason: '${role.name} $tab');
        }
        await expandNotices(tester);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('T14 1280: the timeline pane opens beside the summary and '
        'closes', (WidgetTester tester) async {
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        width: 1280,
        height: 1600,
        seed: cs.stitchSeed(),
        today: cs.kStitchToday,
      );
      expect(find.byKey(k('contract_summary_pane')), findsOneWidget);
      expect(find.byKey(k('timeline_pane')), findsNothing);
      await tester.tap(find.byKey(k('open_timeline')));
      await pumpFrames(tester);
      expect(find.byKey(k('timeline_pane')), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(k('timeline_pane'))).dx,
        greaterThan(
          tester.getTopLeft(find.byKey(k('contract_summary_pane'))).dx,
        ),
      );
      // History hides its own link while the pane is open.
      await openLoanTab(tester, 'History');
      expect(find.byKey(k('history_open_timeline')), findsNothing);
      await tester.tap(find.byKey(k('close_timeline')));
      await pumpFrames(tester);
      expect(find.byKey(k('timeline_pane')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
