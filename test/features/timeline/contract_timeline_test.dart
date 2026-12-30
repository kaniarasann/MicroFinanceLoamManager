import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/money/inr_format.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/core/widgets/charts/balance_line_chart.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/contracts/presentation/screens/contract_detail_screen.dart';
import 'package:nordic_ledger/features/timeline/application/timeline_providers.dart';
import 'package:nordic_ledger/features/timeline/presentation/screens/contract_timeline_screen.dart';
import 'package:nordic_ledger/features/timeline/presentation/widgets/timeline_entry_tile.dart';

import '../../domain/ledger/promise_fixtures.dart';
import '../contracts/contract_widget_harness.dart' show pumpFrames;
import '../contracts/interest_test_support.dart';

Key k(String v) => ValueKey<String>(v);

/// Sprint 5 Task 11: the loan timeline screen / pane, its balance chart
/// and [contractTimelineProvider].

Attachment _receipt(String id, {required String contractId}) => Attachment(
  id: id,
  parentKind: AttachmentParentKind.contract,
  parentId: contractId,
  contractId: contractId,
  borrowerId: 'b1',
  kind: AttachmentKind.image,
  contentType: 'image/jpeg',
  fileName: '$id.jpg',
  sizeBytes: 1000,
  caption: 'Signed agreement',
  storagePath: 'companies/$kCid/attachments/$id',
  createdBy: kOwnerUid,
  createdByName: 'Ravi',
  clientCreatedAt: DateTime.utc(2023, 10, 24, 6, 30),
  deviceId: 'dev',
);

/// The Stitch loan (₹1,00,000, viewed 3 Dec 2023) with tx-4 reversed on
/// 22 Nov, an open promise and one attachment.
LedgerSeed _upfrontSeed() {
  final seed = stitchSeed();
  final c = seed.contracts.single;
  seed.transactions.add(
    txFor(
      c,
      'tx-r',
      6000,
      d(2023, 11, 22),
      type: TxType.reversal,
      reversesTxId: 'tx-4',
    ),
  );
  seed.promises.add(
    promiseDoc(
      'pr-1',
      contractId: 'c1',
      amount: rs(3500),
      recordedOn: d(2023, 12, 1),
      promisedOn: d(2023, 12, 5),
    ),
  );
  return seed;
}

/// Pumps `/contracts/:id` and `/contracts/:id/timeline` at [initial].
Future<FakeFirebaseFirestore> _pump(
  WidgetTester tester, {
  required String initial,
  required Future<void> Function(FakeFirebaseFirestore db) seed,
  required CivilDate today,
  double width = 360,
  double height = 2400,
  double textScale = 1,
  Role role = Role.owner,
  List<Override> extra = const <Override>[],
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.reset);
  final db = FakeFirebaseFirestore();
  await tester.runAsync(() => seed(db));
  final router = GoRouter(
    initialLocation: initial,
    routes: <RouteBase>[
      GoRoute(
        path: '/contracts/:id',
        builder: (BuildContext c, GoRouterState s) =>
            ContractDetailScreen(contractId: s.pathParameters['id']!),
        routes: <RouteBase>[
          GoRoute(
            path: 'timeline',
            builder: (BuildContext c, GoRouterState s) =>
                ContractTimelineScreen(contractId: s.pathParameters['id']!),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...contractOverrides(db, role: role, today: today),
        ...extra,
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        builder: (BuildContext c, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await pumpFrames(tester);
  return db;
}

Future<void> _seedUpfront(FakeFirebaseFirestore db) async {
  await seedCompany(db);
  await _upfrontSeed().writeTo(db);
  await TypedRefs(
    db,
  ).attachment(kCid, 'att-1').set(_receipt('att-1', contractId: 'c1'));
}

/// The interest reference loan (₹10,000 at 2% weekly from 30 Nov 2026):
/// payments, ₹196 added to principal, a rate change that was undone.
final CivilDate _interestToday = day(2026, 12, 29);

Future<void> _seedInterest(FakeFirebaseFirestore db) => seedInterest(
  db,
  interestLoan(),
  txs: <LedgerTransaction>[
    ...referenceTxs(),
    itx('p4', 500, day(2026, 12, 28)),
  ],
  events: <ContractEvent>[
    ownerEvent(
      'k',
      ContractEventType.interestCapitalise,
      day(2026, 12, 23),
      period: day(2026, 12, 21),
    ),
    ownerEvent(
      'rc',
      ContractEventType.rateChange,
      day(2026, 12, 24),
      from: day(2027, 1, 4),
      before: 200,
      after: 150,
    ),
    ownerEvent(
      'rcu',
      ContractEventType.eventReversal,
      day(2026, 12, 25),
      reverses: 'rc',
    ),
  ],
);

Finder _tileOf(String id) => find.byWidgetPredicate(
  (Widget w) => w is TimelineEntryTile && w.entry.id == id,
);

bool _highlighted(WidgetTester tester, String id) =>
    tester.widget<TimelineEntryTile>(_tileOf(id)).highlighted;

LoanTimeline _timelineOf(WidgetTester tester) {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(BalanceLineChart)),
  );
  return container.read(contractTimelineProvider('c1')).requireValue!;
}

void main() {
  group('upfront loan', () {
    for (final (double width, double scale) in <(double, double)>[
      (360, 1),
      (360, 1.3),
      (1024, 1.3),
    ]) {
      testWidgets(
        'list, effect lines, pills and chart @${width.toInt()} ×$scale',
        (WidgetTester tester) async {
          await _pump(
            tester,
            initial: '/contracts/c1/timeline',
            seed: _seedUpfront,
            today: kStitchToday,
            width: width,
            textScale: scale,
          );
          expect(find.text('Loan timeline'), findsOneWidget);
          // Days, newest first.
          final headers = <(String, String)>[
            ('2023-12-01', '1 Dec'),
            ('2023-11-22', '22 Nov'),
            ('2023-11-21', '21 Nov'),
            ('2023-11-14', '14 Nov'),
            ('2023-11-07', '7 Nov'),
            ('2023-10-31', '31 Oct'),
            ('2023-10-24', '24 Oct'),
          ];
          final ys = <double>[
            for (final (String key, String label) in headers)
              tester
                  .getTopLeft(
                    find.descendant(
                      of: find.byKey(k('day_$key')),
                      matching: find.text(label),
                      matchRoot: true,
                    ),
                  )
                  .dy,
          ];
          for (var i = 1; i < ys.length; i++) {
            expect(ys[i], greaterThan(ys[i - 1]), reason: headers[i].$2);
          }

          expect(find.text('Loan created'), findsOneWidget);
          expect(
            find.text('Balance ₹1,00,000 → ₹90,000 · clears installment 1'),
            findsOneWidget,
          );
          expect(
            find.text('Promised ₹3,500 for 5 Dec · Not at home'),
            findsOneWidget,
          );
          expect(find.text('Payment reversed'), findsOneWidget);
          expect(find.text('Balance ₹64,000 → ₹70,000'), findsOneWidget);
          expect(find.text('File added'), findsOneWidget);
          expect(find.text('att-1.jpg · Signed agreement'), findsOneWidget);
          // Reversed pill + link to the reversal.
          expect(find.text('Reversed'), findsOneWidget);
          expect(find.byKey(k('link_tx-4')), findsOneWidget);
          expect(find.text('See reversal →'), findsOneWidget);
          expect(find.text('See original →'), findsOneWidget);
          expect(
            find.textContaining(RegExp(r'^Suresh · [0-9]{2}:[0-9]{2} · Cash$')),
            findsWidgets,
          );

          // Chart: series end = loan outstanding.
          expect(find.byType(BalanceLineChart), findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(k('balance_end')),
              matching: find.text('₹70,000'),
            ),
            findsOneWidget,
          );
          expect(find.text('Payment'), findsWidgets);
          expect(find.byKey(k('balance_chart_legend')), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('entries are grouped under month headers', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/c1/timeline',
        seed: _seedUpfront,
        today: kStitchToday,
      );
      final months = <(String, String)>[
        ('2023-12', 'December 2023'),
        ('2023-11', 'November 2023'),
        ('2023-10', 'October 2023'),
      ];
      final ys = <double>[
        for (final (String key, String label) in months)
          tester
              .getTopLeft(
                find.descendant(
                  of: find.byKey(k('month_$key')),
                  matching: find.text(label),
                ),
              )
              .dy,
      ];
      for (var i = 1; i < ys.length; i++) {
        expect(ys[i], greaterThan(ys[i - 1]), reason: months[i].$2);
      }
      // A month's first day sits below its header, above the next month.
      final nov22 = tester.getTopLeft(find.byKey(k('day_2023-11-22'))).dy;
      expect(nov22, greaterThan(ys[1]));
      expect(nov22, lessThan(ys[2]));
      expect(find.byKey(k('timeline_rail_2023-11')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('balance shows only on balance-changing rows', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/c1/timeline',
        seed: _seedUpfront,
        today: kStitchToday,
      );
      String bal(String id) =>
          tester.widget<Text>(find.byKey(k('bal_$id'))).data!;
      // Created: the sanctioned amount; the reversal: the balance after it.
      expect(bal('created:c1'), 'Bal ₹1,00,000');
      expect(bal('tx-r'), 'Bal ₹70,000');
      // A promise and a file move no balance.
      expect(find.byKey(k('bal_pr-1')), findsNothing);
      expect(find.byKey(k('bal_att-1')), findsNothing);
    });

    testWidgets('a reversed row shows no balance and keeps its tag', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/c1/timeline',
        seed: _seedUpfront,
        today: kStitchToday,
      );
      expect(find.byKey(k('bal_tx-4')), findsNothing);
      expect(
        find.descendant(of: _tileOf('tx-4'), matching: find.text('Reversed')),
        findsOneWidget,
      );
      expect(find.byKey(k('bal_tx-3')), findsOneWidget);
    });

    testWidgets('semantics summary of the chart', (WidgetTester tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        initial: '/contracts/c1/timeline',
        seed: _seedUpfront,
        today: kStitchToday,
      );
      expect(
        find.bySemanticsLabel(
          'Balance from ₹1,00,000 on 24 Oct to ₹70,000 today; 4 payments',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('G-5: the chart plots balanceSeries exactly', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/c1/timeline',
        seed: _seedUpfront,
        today: kStitchToday,
      );
      final chart = tester.widget<BalanceLineChart>(
        find.byType(BalanceLineChart),
      );
      final s = _timelineOf(tester).balanceSeries;
      expect(
        chart.points.map((LinePoint p) => (p.date, p.value, p.id)).toList(),
        s.points
            .map((BalancePoint p) => (p.date, p.balance, p.entryId))
            .toList(),
      );
      expect(
        chart.markers.map((LineMarker m) => (m.id, m.date, m.value)).toList(),
        s.markers
            .map((BalanceMarker m) => (m.entryId, m.date, m.balance))
            .toList(),
      );
      // The same number as the loan detail's outstanding.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(BalanceLineChart)),
      );
      final view = container.read(contractViewProvider('c1')).requireValue!;
      expect(s.end, view.projection.outstanding);
      expect(find.text(formatInr(view.projection.outstanding)), findsWidgets);
    });

    testWidgets('a marker tap shows its tooltip and scrolls to the entry', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/c1/timeline',
        seed: _seedUpfront,
        today: kStitchToday,
        height: 700,
      );
      final scrollable = tester.state<ScrollableState>(
        find.descendant(
          of: find.byKey(k('timeline_scroll')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(scrollable.position.pixels, 0);
      tester
          .widget<BalanceLineChart>(find.byType(BalanceLineChart))
          .onMarkerTap!('tx-1');
      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, greaterThan(0));
      expect(_highlighted(tester, 'tx-1'), isTrue);
      expect(
        tester
            .widget<BalanceLineChart>(find.byType(BalanceLineChart))
            .selectedId,
        'tx-1',
      );
      expect(tester.getTopLeft(_tileOf('tx-1')).dy, lessThan(700));
    });

    testWidgets('"See reversal →" jumps to and highlights the reversal', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/c1/timeline',
        seed: _seedUpfront,
        today: kStitchToday,
      );
      expect(_highlighted(tester, 'tx-r'), isFalse);
      await tester.ensureVisible(find.byKey(k('link_tx-4')));
      await tester.tap(find.byKey(k('link_tx-4')));
      await tester.pumpAndSettle();
      expect(_highlighted(tester, 'tx-r'), isTrue);
      await tester.ensureVisible(find.byKey(k('link_tx-r')));
      await tester.tap(find.byKey(k('link_tx-r')));
      await tester.pumpAndSettle();
      expect(_highlighted(tester, 'tx-4'), isTrue);
      expect(_highlighted(tester, 'tx-r'), isFalse);
    });

    testWidgets('empty state: no balance events yet', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/c1/timeline',
        seed: (FakeFirebaseFirestore db) async {
          await seedCompany(db);
          final seed = LedgerSeed()..borrowers.add(anita());
          final c = contractFor(
            'b1',
            'c1',
            loanNo: 4,
            sanctionedRs: 10000,
            installmentRs: 1000,
            firstDue: d(2023, 12, 5),
          );
          seed.contracts.add(c);
          seed.transactions.add(
            txFor(c, 'tx-d', 9300, d(2023, 11, 28), type: TxType.disbursement),
          );
          await seed.writeTo(db);
        },
        today: kStitchToday,
      );
      expect(find.byKey(k('balance_chart_empty')), findsOneWidget);
      expect(
        find.text(
          'No payments or changes yet. The line starts with the first one.',
        ),
        findsOneWidget,
      );
      expect(find.text('Loan created'), findsOneWidget);
      expect(find.byKey(k('balance_summary')), findsNothing);
    });
  });

  group('interest loan', () {
    for (final (double width, double scale) in <(double, double)>[
      (360, 1.3),
      (1024, 1),
    ]) {
      testWidgets('effect lines and Undone link @${width.toInt()} ×$scale', (
        WidgetTester tester,
      ) async {
        await _pump(
          tester,
          initial: '/contracts/c1/timeline',
          seed: _seedInterest,
          today: _interestToday,
          width: width,
          textScale: scale,
        );
        expect(
          find.text('Payment ₹400 · interest ₹200 · principal ₹200'),
          findsOneWidget,
        );
        expect(
          find.text('Added ₹196 to principal · principal ₹9,800 → ₹9,996'),
          findsOneWidget,
        );
        expect(find.text('Rate 2% → 1.5% from 4 Jan 2027'), findsOneWidget);
        expect(find.text('Undid the rate change'), findsOneWidget);
        expect(find.text('Undone'), findsOneWidget);
        expect(find.text('See undo →'), findsOneWidget);
        expect(find.text('Principal outstanding'), findsOneWidget);
        expect(find.text('Yesterday · 28 Dec'), findsOneWidget);

        await tester.ensureVisible(find.byKey(k('link_rc')));
        await tester.tap(find.byKey(k('link_rc')));
        await tester.pumpAndSettle();
        expect(_highlighted(tester, 'rcu'), isTrue);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('semantics: principal summary', (WidgetTester tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        initial: '/contracts/c1/timeline',
        seed: _seedInterest,
        today: _interestToday,
      );
      final s = _timelineOf(tester).balanceSeries;
      expect(
        find.bySemanticsLabel(
          'Principal from ₹10,000 on 30 Nov to ${formatInr(s.end)} today; '
          '3 payments',
        ),
        findsOneWidget,
      );
      handle.dispose();
    });
  });

  group('entry from the loan detail', () {
    testWidgets('compact: the Timeline action opens the route (collector)', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/c1',
        seed: _seedUpfront,
        today: kStitchToday,
        role: Role.collector,
      );
      expect(find.byType(ContractTimelineScreen), findsNothing);
      await tester.tap(find.byKey(k('open_timeline')));
      await pumpFrames(tester);
      expect(find.byType(ContractTimelineScreen), findsOneWidget);
      expect(find.text('Loan created'), findsOneWidget);
      expect(find.text('Promise to pay'), findsOneWidget);
    });

    testWidgets('expanded: opens in the right pane, not a route', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/c1',
        seed: _seedInterest,
        today: _interestToday,
        width: 1024,
        height: 1400,
      );
      expect(find.byKey(k('timeline_pane')), findsNothing);
      await tester.tap(find.byKey(k('open_timeline')));
      await pumpFrames(tester);
      expect(find.byKey(k('timeline_pane')), findsOneWidget);
      expect(find.byType(ContractTimelineScreen), findsNothing);
      expect(find.byKey(k('contract_summary_pane')), findsOneWidget);
      expect(find.byKey(k('contract_timeline_pane')), findsNothing);
      // The pane sits right of the summary.
      expect(
        tester.getTopLeft(find.byKey(k('timeline_pane'))).dx,
        greaterThan(
          tester.getTopLeft(find.byKey(k('contract_summary_pane'))).dx,
        ),
      );
      expect(
        find.text('Added ₹196 to principal · principal ₹9,800 → ₹9,996'),
        findsOneWidget,
      );
      await tester.tap(find.byKey(k('close_timeline')));
      await pumpFrames(tester);
      expect(find.byKey(k('timeline_pane')), findsNothing);
      // Closed: the loan column takes the full width again.
      expect(find.byKey(k('contract_summary_pane')), findsOneWidget);
    });

    testWidgets('upfront loan detail at 1024 also opens the pane', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/c1',
        seed: _seedUpfront,
        today: kStitchToday,
        width: 1024,
        height: 1400,
        textScale: 1.3,
      );
      await tester.tap(find.byKey(k('open_timeline')));
      await pumpFrames(tester);
      expect(find.byKey(k('timeline_pane')), findsOneWidget);
      expect(find.text('See reversal →'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('contractTimelineProvider', () {
    testWidgets('an attachments failure and slow promises do not block', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/c1/timeline',
        seed: _seedUpfront,
        today: kStitchToday,
        extra: <Override>[
          timelineAttachmentsProvider('c1').overrideWith(
            (Ref ref) =>
                Stream<List<Attachment>>.error(StateError('permission-denied')),
          ),
          timelinePromisesProvider(
            'c1',
          ).overrideWith((Ref ref) => StreamController<List<Promise>>().stream),
        ],
      );
      final t = _timelineOf(tester);
      expect(t.entries, isNotEmpty);
      expect(t.entryById('att-1'), isNull);
      expect(t.entryById('pr-1'), isNull);
      expect(find.text('Payment reversed'), findsOneWidget);
      expect(find.text('File added'), findsNothing);
    });

    testWidgets('Data(null) for a missing loan; screen says not found', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        initial: '/contracts/nope/timeline',
        seed: _seedUpfront,
        today: kStitchToday,
      );
      expect(find.text('Loan not found'), findsOneWidget);
    });
  });

  group('BalanceLineChart', () {
    testWidgets('a real tap on a marker calls back with its id', (
      WidgetTester tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 400);
      addTearDown(tester.view.reset);
      final tapped = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 400,
                child: BalanceLineChart(
                  points: <LinePoint>[
                    LinePoint(d(2023, 10, 1), rs(1000), 'a'),
                    LinePoint(d(2023, 10, 11), rs(500), 'm1'),
                  ],
                  markers: <LineMarker>[
                    LineMarker(
                      id: 'm1',
                      date: d(2023, 10, 11),
                      value: rs(500),
                      glyph: Icons.check,
                      color: AppColors.collected,
                      label: 'Payment',
                      tooltip: '11 Oct · Payment ₹500',
                    ),
                  ],
                  semanticsLabel: 'x',
                  emptyMessage: 'empty',
                  onMarkerTap: tapped.add,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final box = tester.getRect(find.byType(BalanceLineChart));
      // The marker is the last x (right edge); hits use x distance.
      await tester.tapAt(Offset(box.right - 4, box.top + 100));
      await tester.pump();
      expect(tapped, <String>['m1']);
    });
  });
}
