import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/core/time/clock_provider.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart'
    hide promiseDashboardStats;
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/contracts/application/ledger_providers.dart';
import 'package:nordic_ledger/features/dashboard/application/portfolio_providers.dart';
import 'package:nordic_ledger/features/dashboard/application/promise_dashboard_providers.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:nordic_ledger/features/dashboard/presentation/widgets/promises_card.dart';
import 'package:nordic_ledger/features/promises/application/promise_providers.dart';

import '../../domain/ledger/ledger_fixtures.dart' show rs;
import '../../domain/ledger/promise_fixtures.dart';
import 'dashboard_test_support.dart';

// Sprint 6 Task 14 (G-4): the dashboard Promises card. aggregatesFixture,
// today Tue 7 Nov 2023, plus (November):
// - pr1 c2 Loan #05 ₹5,000, recorded 5 Nov, promised today, nothing paid
//   → due today "1 promise · ₹5,000";
// - pr2 c1 Loan #04 ₹3,000, 1–3 Nov, ₹3,000 paid 2 Nov → kept 2 Nov;
// - pr3 c2 ₹2,000, 1–2 Nov, the 1 Nov ₹2,000 was reversed → broken 3 Nov;
// - pr4 c1 ₹1,000, 3–4 Nov, nothing paid → broken 5 Nov.
// Kept 1 · 33%, broken 2 · 67%; promised ₹11,000, collected ₹3,000.

LedgerSeed _seed({bool secondDueToday = false}) {
  final seed = aggregatesFixture();
  final c1 = seed.contracts.firstWhere((Contract c) => c.id == 'c1');
  seed.transactions.add(txFor(c1, 't-c1-p2', 3000, d(2023, 11, 2)));
  seed.promises.addAll(<Promise>[
    promiseDoc(
      'pr1',
      contractId: 'c2',
      loanNo: 5,
      amount: rs(5000),
      recordedOn: d(2023, 11, 5),
      promisedOn: kToday,
    ),
    promiseDoc(
      'pr2',
      contractId: 'c1',
      loanNo: 4,
      amount: rs(3000),
      recordedOn: d(2023, 11, 1),
      promisedOn: d(2023, 11, 3),
    ),
    promiseDoc(
      'pr3',
      contractId: 'c2',
      loanNo: 5,
      amount: rs(2000),
      recordedOn: d(2023, 11, 1),
      promisedOn: d(2023, 11, 2),
    ),
    promiseDoc(
      'pr4',
      contractId: 'c1',
      loanNo: 4,
      amount: rs(1000),
      recordedOn: d(2023, 11, 3),
      promisedOn: d(2023, 11, 4),
    ),
    if (secondDueToday)
      promiseDoc(
        'pr5',
        contractId: 'c1',
        loanNo: 4,
        amount: rs(10000),
        recordedOn: d(2023, 11, 6),
        promisedOn: kToday,
      ),
  ]);
  return seed;
}

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  double textScale = 1,
  Role role = Role.owner,
  LedgerSeed? seed,
}) async {
  await pumpLedgerScreen(
    tester,
    const DashboardScreen(),
    width: width,
    // The dashboard column plus the card at 1.3×.
    height: 3200,
    role: role,
    seed: seed ?? _seed(),
    textScale: textScale,
  );
}

Finder _in(String key, String text) => find.descendant(
  of: find.byKey(k(key)),
  matching: find.text(text),
  matchRoot: true,
);

PromiseDashboardStats _stats({
  int dueToday = 0,
  int kept = 0,
  int broken = 0,
  int withdrawn = 0,
  int recorded = 0,
}) => PromiseDashboardStats(
  monthStart: d(2023, 11, 1),
  dueToday: <DueTodayPromise>[
    for (var i = 0; i < dueToday; i++)
      DueTodayPromise(
        promiseId: 'p$i',
        contractId: 'c$i',
        borrowerName: 'Borrower $i',
        loanNo: i + 1,
        remaining: rs(2500),
        reasonCode: PromiseReason.notHome,
      ),
  ],
  kept: kept,
  broken: broken,
  withdrawn: withdrawn,
  recordedThisMonth: recorded,
  promisedThisMonth: rs(4000) * recorded,
  collectedThisMonth: rs(1000) * recorded,
);

Future<void> _pumpCard(
  WidgetTester tester,
  PromiseDashboardStats stats, {
  ValueChanged<String>? onOpen,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 900);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: PromisesCard(stats: stats, onOpenLoan: onOpen ?? (_) {}),
        ),
      ),
    ),
  );
}

void main() {
  for (final width in <double>[360, 1024]) {
    for (final scale in <double>[1, 1.3]) {
      final w = width.toInt();
      testWidgets('values: due today, kept / broken rows, bar @$w ×$scale', (
        WidgetTester tester,
      ) async {
        await _pump(tester, width: width, textScale: scale);
        final card = find.byKey(k('promises_card'));
        await tester.ensureVisible(card);
        expect(card, findsOneWidget);
        expect(_in('promises_card', 'Promises'), findsOneWidget);
        expect(
          _in('promises_due_today_detail', '1 promise · ₹5,000'),
          findsOneWidget,
        );
        expect(_in('promises_kept', 'Kept'), findsOneWidget);
        expect(_in('promises_kept', '1 · 33%'), findsOneWidget);
        expect(_in('promises_broken', 'Broken'), findsOneWidget);
        expect(_in('promises_broken', '2 · 67%'), findsOneWidget);
        // Status is never colour alone: each row has its own icon.
        expect(
          find.descendant(
            of: find.byKey(k('promises_kept')),
            matching: find.byIcon(Icons.check_circle_outline),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(k('promises_broken')),
            matching: find.byIcon(Icons.link_off),
          ),
          findsOneWidget,
        );
        expect(_in('promises_collected', '₹3,000'), findsOneWidget);
        expect(_in('promises_promised', '₹11,000'), findsOneWidget);
        // The collected bar is 3,000 / 11,000 of the promised bar.
        final fill = tester.widget<FractionallySizedBox>(
          find.byKey(k('promises_collected_fill')),
        );
        expect(fill.widthFactor, closeTo(0.2727, 0.0001));
        // The due-today row is a 48dp touch target.
        expect(
          tester.getSize(find.byKey(k('promises_due_today'))).height,
          greaterThanOrEqualTo(AppSizes.minTouchTarget),
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('placed below the due list in the today column, compact and '
      'expanded; Promised today tile shows the same figures', (
    WidgetTester tester,
  ) async {
    await _pump(tester, width: 360);
    final list = tester.getTopLeft(find.byKey(k('due_today_list')));
    final card = tester.getTopLeft(find.byKey(k('promises_card')));
    expect(card.dy, greaterThan(list.dy));
    expect(
      card.dy,
      lessThan(tester.getTopLeft(find.byKey(k('business_overview'))).dy),
    );
    expect(_in('kpi_promised_today', '₹5,000'), findsOneWidget);
    expect(_in('kpi_promised_today', '1 promise'), findsOneWidget);

    await _pump(tester, width: 1024);
    final a = tester.getTopLeft(find.byKey(k('due_today_list')));
    final c = tester.getTopLeft(find.byKey(k('promises_card')));
    expect(c.dx, a.dx);
    expect(c.dy, greaterThan(a.dy));
    // The Business overview is the side column on expanded.
    expect(
      tester.getTopLeft(find.byKey(k('business_overview'))).dx,
      greaterThan(c.dx),
    );
  });

  for (final width in <double>[360, 1024]) {
    testWidgets('Promised today tile: one promise opens its loan '
        '@${width.toInt()}', (WidgetTester tester) async {
      await _pump(tester, width: width);
      await tester.tap(find.byKey(k('kpi_promised_today')));
      await pumpFrames(tester);
      expect(find.byKey(k('due_today_promises')), findsNothing);
      expect(find.byKey(k('contract_detail_c2')), findsOneWidget);
    });

    testWidgets('Promised today tile: several open the list '
        '@${width.toInt()}', (WidgetTester tester) async {
      await _pump(tester, width: width, seed: _seed(secondDueToday: true));
      expect(_in('kpi_promised_today', '₹15,000'), findsOneWidget);
      expect(_in('kpi_promised_today', '2 promises'), findsOneWidget);
      await tester.tap(find.byKey(k('kpi_promised_today')));
      await pumpFrames(tester);
      expect(find.byKey(k('due_today_promises')), findsOneWidget);
      await tester.tap(find.byKey(k('due_today_promise_c2')));
      await pumpFrames(tester);
      expect(find.byKey(k('contract_detail_c2')), findsOneWidget);
    });
  }

  testWidgets('semantics summary of the month', (WidgetTester tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, width: 360);
    expect(
      tester.getSemantics(find.byKey(k('promises_month_semantics'))),
      matchesSemantics(
        label:
            'This month: kept 1, 33%; broken 2, 67%. '
            'Collected ₹3,000 of ₹11,000 promised.',
      ),
    );
    expect(
      find.bySemanticsLabel('Due today: 1 promise, ₹5,000'),
      findsOneWidget,
    );
    handle.dispose();
  });

  for (final width in <double>[360, 1024]) {
    for (final scale in <double>[1, 1.3]) {
      final w = width.toInt();
      testWidgets('one promise due today: straight to its loan @$w ×$scale', (
        WidgetTester tester,
      ) async {
        await _pump(tester, width: width, textScale: scale);
        await tester.ensureVisible(find.byKey(k('promises_due_today')));
        await tester.tap(find.byKey(k('promises_due_today')));
        await pumpFrames(tester);
        expect(find.byKey(k('due_today_promises')), findsNothing);
        expect(find.byKey(k('contract_detail_c2')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('several due today: the list, a row opens its loan '
          '@$w ×$scale', (WidgetTester tester) async {
        await _pump(
          tester,
          width: width,
          textScale: scale,
          seed: _seed(secondDueToday: true),
        );
        expect(
          _in('promises_due_today_detail', '2 promises · ₹15,000'),
          findsOneWidget,
        );
        await tester.ensureVisible(find.byKey(k('promises_due_today')));
        await tester.tap(find.byKey(k('promises_due_today')));
        await pumpFrames(tester);
        final list = find.byKey(k('due_today_promises'));
        expect(list, findsOneWidget);
        // Bottom sheet on compact, dialog on expanded.
        expect(
          find.ancestor(of: list, matching: find.byType(Dialog)),
          width < 600 ? findsNothing : findsOneWidget,
        );
        expect(
          find.ancestor(of: list, matching: find.byType(BottomSheet)),
          width < 600 ? findsOneWidget : findsNothing,
        );
        expect(_in('due_today_promises', 'Promises due today'), findsOneWidget);
        // By loan number: Loan #04 (₹10,000) then Loan #05 (₹5,000).
        final r1 = find.byKey(k('due_today_promise_c1'));
        final r2 = find.byKey(k('due_today_promise_c2'));
        expect(tester.getTopLeft(r1).dy, lessThan(tester.getTopLeft(r2).dy));
        expect(_in('due_today_promise_c1', 'Anita Sharma'), findsOneWidget);
        expect(
          _in('due_today_promise_c1', 'Loan #04 · Not at home'),
          findsOneWidget,
        );
        expect(_in('due_today_promise_c1', '₹10,000'), findsOneWidget);
        expect(
          _in('due_today_promise_c2', 'Loan #05 · Not at home'),
          findsOneWidget,
        );
        expect(_in('due_today_promise_c2', '₹5,000'), findsOneWidget);
        for (final r in <Finder>[r1, r2]) {
          expect(
            tester.getSize(r).height,
            greaterThanOrEqualTo(AppSizes.minTouchTarget),
          );
        }
        expect(tester.takeException(), isNull);

        await tester.tap(r2);
        await pumpFrames(tester);
        expect(find.byKey(k('due_today_promises')), findsNothing);
        expect(find.byKey(k('contract_detail_c2')), findsOneWidget);
      });
    }
  }

  testWidgets('due-today list rows carry a semantics label', (
    WidgetTester tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, width: 360, seed: _seed(secondDueToday: true));
    await tester.ensureVisible(find.byKey(k('promises_due_today')));
    await tester.tap(find.byKey(k('promises_due_today')));
    await pumpFrames(tester);
    expect(
      find.bySemanticsLabel(
        'Anita Sharma, Loan #05, ₹5,000 to collect, Not at home',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  for (final width in <double>[360, 1024]) {
    testWidgets('a collector sees the same card @${width.toInt()}', (
      WidgetTester tester,
    ) async {
      await _pump(tester, width: width, role: Role.collector);
      await tester.ensureVisible(find.byKey(k('promises_card')));
      expect(_in('promises_kept', '1 · 33%'), findsOneWidget);
      expect(
        _in('promises_due_today_detail', '1 promise · ₹5,000'),
        findsOneWidget,
      );
    });

    testWidgets('empty state: no promises @${width.toInt()} ×1.3', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        width: width,
        textScale: 1.3,
        seed: aggregatesFixture(),
      );
      await tester.ensureVisible(find.byKey(k('promises_card')));
      expect(_in('promises_empty', 'No promises this month'), findsOneWidget);
      expect(find.byKey(k('promises_due_today')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  group('card states', () {
    testWidgets('due today only: none this month, the list opens a loan', (
      WidgetTester tester,
    ) async {
      String? opened;
      await _pumpCard(
        tester,
        _stats(dueToday: 2),
        onOpen: (String id) => opened = id,
      );
      expect(find.text('2 promises · ₹5,000'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      expect(find.byKey(k('promises_month_empty')), findsOneWidget);
      expect(find.byKey(k('promises_bar')), findsNothing);
      await tester.tap(find.byKey(k('promises_due_today')));
      await tester.pumpAndSettle();
      expect(opened, isNull);
      await tester.tap(find.byKey(k('due_today_promise_c1')));
      await tester.pumpAndSettle();
      expect(opened, 'c1');
      expect(find.byKey(k('due_today_promises')), findsNothing);
    });

    testWidgets('one due today: opens the loan directly', (
      WidgetTester tester,
    ) async {
      String? opened;
      await _pumpCard(
        tester,
        _stats(dueToday: 1),
        onOpen: (String id) => opened = id,
      );
      await tester.tap(find.byKey(k('promises_due_today')));
      await tester.pumpAndSettle();
      expect(opened, 'c0');
      expect(find.byKey(k('due_today_promises')), findsNothing);
    });

    testWidgets('nothing due today: "None", not tappable', (
      WidgetTester tester,
    ) async {
      var taps = 0;
      await _pumpCard(
        tester,
        _stats(recorded: 1),
        onOpen: (String _) => taps++,
      );
      expect(_in('promises_due_today_detail', 'None'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
      await tester.tap(find.byKey(k('promises_due_today')));
      expect(taps, 0);
      // Nothing resolved yet: counts without a %.
      expect(_in('promises_kept', '0'), findsOneWidget);
      expect(_in('promises_broken', '0'), findsOneWidget);
      expect(_in('promises_collected', '₹1,000'), findsOneWidget);
      expect(_in('promises_promised', '₹4,000'), findsOneWidget);
    });

    testWidgets('withdrawn note, outside the %', (WidgetTester tester) async {
      await _pumpCard(tester, _stats(kept: 3, broken: 1, withdrawn: 2));
      expect(_in('promises_kept', '3 · 75%'), findsOneWidget);
      expect(_in('promises_broken', '1 · 25%'), findsOneWidget);
      expect(
        _in('promises_withdrawn', '2 withdrawn, not counted in the %'),
        findsOneWidget,
      );
    });
  });

  group('summary text', () {
    test('no month activity', () {
      expect(
        promisesMonthSummary(_stats(dueToday: 1)),
        'This month: no promises.',
      );
    });

    test('recorded only, then withdrawn', () {
      expect(
        promisesMonthSummary(_stats(recorded: 2)),
        'This month: kept 0; broken 0. '
        'Collected ₹2,000 of ₹8,000 promised.',
      );
      expect(
        promisesMonthSummary(_stats(kept: 1, broken: 1, withdrawn: 1)),
        'This month: kept 1, 50%; broken 1, 50%; 1 withdrawn. '
        'Collected ₹0 of ₹0 promised.',
      );
    });

    test('promise counts', () {
      expect(promiseCount(1), '1 promise');
      expect(promiseCount(4), '4 promises');
    });
  });

  group('promiseDashboardStatsProvider', () {
    List<Override> overrides(AsyncValue<List<Promise>> promises) => <Override>[
      clockProvider.overrideWithValue(FixedClock.ist(2023, 11, 7, 10)),
      activeCompanyIdProvider.overrideWithValue(
        const AsyncData<String?>('co1'),
      ),
      activeProjectionsProvider.overrideWithValue(
        const AsyncData<Map<String, ContractProjection>>(
          <String, ContractProjection>{},
        ),
      ),
      activeTransactionsProvider.overrideWithValue(
        const AsyncData<List<LedgerTransaction>>(<LedgerTransaction>[]),
      ),
      historyContractsProvider.overrideWithValue(
        const AsyncData<List<Contract>>(<Contract>[]),
      ),
      historyTransactionsProvider.overrideWithValue(
        const AsyncData<List<LedgerTransaction>>(<LedgerTransaction>[]),
      ),
      companyPromisesProvider.overrideWithValue(promises),
    ];

    PromiseDashboardStats? read(AsyncValue<List<Promise>> promises) {
      final container = ProviderContainer(overrides: overrides(promises));
      addTearDown(container.dispose);
      return container.read(promiseDashboardStatsProvider);
    }

    test('promises listener in error or loading: null (card hidden)', () {
      expect(
        read(AsyncError<List<Promise>>(StateError('denied'), StackTrace.empty)),
        isNull,
      );
      expect(read(const AsyncLoading<List<Promise>>()), isNull);
    });

    test('delivered: the stats (empty here)', () {
      final s = read(const AsyncData<List<Promise>>(<Promise>[]));
      expect(s, isNotNull);
      expect(s!.isEmpty, isTrue);
      expect(s.monthStart, d(2023, 11, 1));
      expect(s.dueTodayAmount, Money.zero);
    });
  });
}
