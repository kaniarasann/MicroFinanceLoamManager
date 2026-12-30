import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/step_flow_driver.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/application/borrower_providers.dart';
import 'package:nordic_ledger/features/borrowers/application/reliability_providers.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_row.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/reliability_card.dart';
import 'package:nordic_ledger/features/contracts/application/ledger_providers.dart';

import '../../domain/ledger/ledger_fixtures.dart' show d;
import '../contracts/contract_test_support.dart' as ct;
import '../contracts/contract_widget_harness.dart' as cw;
import 'borrower_test_support.dart';
import 'borrowers_screen_test.dart' show k, pumpBorrowers, pumpFrames;

final CivilDate _today = d(2026, 12, 14);

ScoredDue _due(CivilDate on, {int lateDays = 0, bool missed = false}) =>
    ScoredDue(
      dueDate: on,
      due: const Money.fromRupees(1000),
      clearedOn: missed ? null : on.addDays(lateDays),
    );

/// The Stitch P4 golden: on time J–D 2,2,1,2,1,2,1,2,1,2,1,2 = 19; late in
/// Mar and Sep; missed in Jul; one broken promise in Jul → 86% Fair.
ReliabilityScore goldenScore() {
  const onTime = <int>[2, 2, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2];
  final dues = <ScoredDue>[
    for (var m = 1; m <= 12; m++)
      for (var i = 0; i < onTime[m - 1]; i++) _due(d(2026, m, 5 + i)),
    _due(d(2026, 3, 20), lateDays: 3),
    _due(d(2026, 9, 20), lateDays: 7),
    _due(d(2026, 7, 20), missed: true),
  ];
  return scoreBorrower(
    loans: <ScoredLoan>[
      ScoredLoan(contractId: 'c1', kind: ContractKind.upfront, dues: dues),
    ],
    promises: <ScoredPromise>[
      ScoredPromise(promisedOn: d(2026, 7, 10), outcome: PromiseOutcome.broken),
    ],
    today: _today,
  );
}

/// [onTime] / [late] / [missed] dues, all in November 2026.
ReliabilityScore scoreOf({int onTime = 0, int late = 0, int missed = 0}) {
  var day = 1;
  CivilDate next() => d(2026, 11, day++);
  return scoreBorrower(
    loans: <ScoredLoan>[
      ScoredLoan(
        contractId: 'c1',
        kind: ContractKind.upfront,
        dues: <ScoredDue>[
          for (var i = 0; i < onTime; i++) _due(next()),
          for (var i = 0; i < late; i++) _due(next(), lateDays: 2),
          for (var i = 0; i < missed; i++) _due(next(), missed: true),
        ],
      ),
    ],
    promises: const <ScoredPromise>[],
    today: _today,
  );
}

AsyncValue<BorrowerReliability> ready(ReliabilityScore s) =>
    AsyncData<BorrowerReliability>(
      BorrowerReliability(score: s, today: _today),
    );

Future<void> pumpHost(
  WidgetTester tester, {
  required Widget child,
  required List<Override> overrides,
  double width = 360,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 2400);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (BuildContext c, Widget? w) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: w!,
        ),
        home: Scaffold(
          body: ListView(
            padding: AppInsets.cardCompact,
            children: <Widget>[child],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

String _rowTotal(WidgetTester tester, String rowKey) => tester
    .widget<Text>(
      find.descendant(
        of: find.byKey(k(rowKey)),
        matching: find.byKey(k('outcome_row_total')),
      ),
    )
    .data!;

void main() {
  group('domain golden used by the UI', () {
    test('19 / 2 / 1 / 1 → 86% Fair, months sum to the totals', () {
      final s = goldenScore();
      expect(s.percent, 86);
      expect(s.band, ReliabilityBand.fair);
      expect(
        <int>[s.onTime, s.late, s.missed, s.brokenPromises, s.duesCounted],
        <int>[19, 2, 1, 1, 22],
      );
      int sum(int Function(MonthOutcome) f) =>
          s.monthly.fold<int>(0, (int a, MonthOutcome m) => a + f(m));
      expect(sum((MonthOutcome m) => m.onTime), 19);
      expect(sum((MonthOutcome m) => m.late), 2);
      expect(sum((MonthOutcome m) => m.missed), 1);
      expect(sum((MonthOutcome m) => m.brokenPromises), 1);
    });
  });

  for (final (double w, double scale) in <(double, double)>[
    (360, 1),
    (360, 1.3),
    (1024, 1),
    (1024, 1.3),
  ]) {
    testWidgets(
      'profile card golden 86% Fair, rows and explainer @$w ×$scale',
      (WidgetTester tester) async {
        final s = goldenScore();
        await pumpHost(
          tester,
          width: w,
          textScale: scale,
          overrides: <Override>[
            borrowerReliabilityProvider('b1').overrideWithValue(ready(s)),
          ],
          child: const ReliabilityCard(
            borrowerId: 'b1',
            borrowerName: 'Suresh Verma',
            initiallyExpanded: true,
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(k('reliability_card')), findsOneWidget);
        expect(find.text('86%'), findsOneWidget);
        expect(find.text('Fair'), findsOneWidget);
        expect(find.byIcon(Icons.schedule), findsOneWidget);
        expect(
          find.text('Last 12 months · 22 dues · this company only'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp(r'^Reliability 86%, Fair\.')),
          findsOneWidget,
        );

        // Separate labelled rows; totals equal the score and the months.
        expect(_rowTotal(tester, 'outcome_row_markers'), '1');
        expect(_rowTotal(tester, 'outcome_row_0'), '19');
        expect(_rowTotal(tester, 'outcome_row_1'), '2');
        expect(_rowTotal(tester, 'outcome_row_2'), '1');
        expect(find.text('On time'), findsOneWidget);
        expect(find.text('Late (1–7 days)'), findsOneWidget);
        expect(find.text('Missed'), findsOneWidget);
        expect(find.text('Broken promises'), findsOneWidget);
        // One diamond, in July (index 6).
        expect(find.byKey(k('outcome_marker_6')), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (Widget x) =>
                x.key is ValueKey<String> &&
                (x.key! as ValueKey<String>).value.startsWith(
                  'outcome_marker_',
                ),
          ),
          findsOneWidget,
        );

        // Tap July in the Missed row: the tooltip line.
        await tester.tap(
          find.descendant(
            of: find.byKey(k('outcome_row_2')),
            matching: find.byKey(k('outcome_month_6')),
          ),
        );
        await tester.pump();
        expect(
          find.text('Jul 2026: 1 on time, 0 late, 1 missed, 1 broken promise'),
          findsOneWidget,
        );

        // Explainer: counts, formula with the numbers, window, advisory.
        await tester.ensureVisible(find.byKey(k('reliability_how')));
        await tester.tap(find.byKey(k('reliability_how')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(k('reliability_explainer')), findsOneWidget);
        if (w >= 840) expect(find.byType(Dialog), findsOneWidget);
        String value(String row) => tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(k(row)),
                matching: find.byKey(k('explainer_value')),
              ),
            )
            .data!;
        expect(value('explainer_on_time'), '19 × 1 = 19');
        expect(value('explainer_late'), '2 × 0.5 = 1');
        expect(value('explainer_missed'), '1 × 0 = 0');
        expect(value('explainer_dues'), '22');
        expect(value('explainer_broken'), '1 × −5 = −5 points');
        expect(
          find.text('(19 + 2 × 0.5) ÷ 22 = 90.9% − 5 = 86%'),
          findsOneWidget,
        );
        expect(
          tester.widget<Text>(find.byKey(k('explainer_score'))).data,
          '86%',
        );
        expect(find.text('1 Jan 2026 – 14 Dec 2026'), findsOneWidget);
        expect(
          find.textContaining(
            'This company only. Advisory, never blocks a loan.',
          ),
          findsOneWidget,
        );
        await tester.ensureVisible(
          find.byKey(k('reliability_explainer_close')),
        );
        await tester.tap(find.byKey(k('reliability_explainer_close')));
        await tester.pumpAndSettle();
        expect(find.byKey(k('reliability_explainer')), findsNothing);
      },
    );
  }

  for (final double w in <double>[360, 1024]) {
    testWidgets('Reliable and Risky states @$w ×1.3', (
      WidgetTester tester,
    ) async {
      await pumpHost(
        tester,
        width: w,
        textScale: 1.3,
        overrides: <Override>[
          borrowerReliabilityProvider(
            'b1',
          ).overrideWithValue(ready(scoreOf(onTime: 10))),
          borrowerReliabilityProvider(
            'b2',
          ).overrideWithValue(ready(scoreOf(onTime: 3, missed: 3))),
        ],
        child: const Column(
          children: <Widget>[
            ReliabilityCard(borrowerId: 'b1', initiallyExpanded: true),
            ReliabilityCard(borrowerId: 'b2', initiallyExpanded: true),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Reliable'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('Risky'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    });

    testWidgets('new borrower: no percentage @$w', (WidgetTester tester) async {
      await pumpHost(
        tester,
        width: w,
        textScale: 1.3,
        overrides: <Override>[
          borrowerReliabilityProvider(
            'b1',
          ).overrideWithValue(ready(scoreOf(onTime: 2))),
        ],
        child: const ReliabilityCard(borrowerId: 'b1', initiallyExpanded: true),
      );
      expect(tester.takeException(), isNull);
      expect(find.byKey(k('score_gauge_percent')), findsNothing);
      expect(find.text('New borrower: not enough history'), findsOneWidget);
      expect(
        find.text('Needs at least 3 dues in the last 12 months.'),
        findsOneWidget,
      );
      expect(_rowTotal(tester, 'outcome_row_0'), '2');
      await tester.tap(find.byKey(k('reliability_how')));
      await tester.pumpAndSettle();
      expect(find.byKey(k('explainer_formula')), findsNothing);
      expect(find.byKey(k('explainer_score')), findsNothing);
    });
  }

  testWidgets('no dues at all: the empty chart state', (
    WidgetTester tester,
  ) async {
    await pumpHost(
      tester,
      overrides: <Override>[
        borrowerReliabilityProvider('b1').overrideWithValue(ready(scoreOf())),
      ],
      child: const ReliabilityCard(borrowerId: 'b1', initiallyExpanded: true),
    );
    expect(find.byKey(k('outcome_rows_empty')), findsOneWidget);
    expect(find.text('No dues in the last 12 months.'), findsOneWidget);
  });

  testWidgets('unavailable: a neutral state, no error', (
    WidgetTester tester,
  ) async {
    await pumpHost(
      tester,
      overrides: <Override>[
        borrowerReliabilityProvider('b1').overrideWithValue(
          AsyncData<BorrowerReliability>(
            BorrowerReliability.unavailable(_today),
          ),
        ),
      ],
      child: const ReliabilityCard(borrowerId: 'b1', initiallyExpanded: true),
    );
    expect(find.text('Score unavailable'), findsOneWidget);
    expect(find.byKey(k('score_gauge')), findsNothing);
  });

  group('list pill', () {
    BorrowerListItem item(String id) => BorrowerListItem(
      borrowerDoc(id, 'Suresh Verma', '+919845012890'),
      const BorrowerListStats(
        activeCount: 2,
        outstanding: Money.fromRupees(9996),
        standing: Standing.onTrack,
        maxDaysOverdue: 0,
        dueThisWeek: false,
      ),
    );

    for (final (double w, double scale) in <(double, double)>[
      (360, 1),
      (360, 1.3),
      (412, 1),
      (1024, 1.3),
    ]) {
      testWidgets('86% / New badges keep the row height @$w ×$scale', (
        WidgetTester tester,
      ) async {
        await pumpHost(
          tester,
          width: w,
          textScale: scale,
          overrides: <Override>[
            borrowerReliabilityProvider(
              'b1',
            ).overrideWithValue(ready(goldenScore())),
            borrowerReliabilityProvider(
              'b2',
            ).overrideWithValue(ready(scoreOf(onTime: 1))),
            borrowerReliabilityProvider(
              'b3',
            ).overrideWithValue(const AsyncLoading<BorrowerReliability>()),
          ],
          child: Column(
            children: <Widget>[
              BorrowerRow(key: k('r1'), item: item('b1'), onTap: () {}),
              BorrowerRow(key: k('r2'), item: item('b2'), onTap: () {}),
              BorrowerRow(key: k('r3'), item: item('b3'), onTap: () {}),
            ],
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('86%'), findsOneWidget);
        expect(find.text('New'), findsOneWidget);
        expect(find.byKey(k('reliability_pill_b1')), findsOneWidget);
        expect(find.byKey(k('reliability_pill_b3')), findsNothing);
        expect(
          find.bySemanticsLabel(RegExp('Reliability 86%, Fair')),
          findsOneWidget,
        );
        // Same height with a badge (b1, b2) as without (b3, loading).
        final h3 = tester.getSize(find.byKey(k('r3'))).height;
        expect(tester.getSize(find.byKey(k('r1'))).height, h3);
        expect(tester.getSize(find.byKey(k('r2'))).height, h3);
      });
    }
  });

  group('create loan', () {
    const newLoan = '/contracts/new?borrowerId=b1';
    LedgerSeed oneBorrower() => LedgerSeed()..borrowers.add(ct.anita());

    for (final (double w, double scale) in <(double, double)>[
      (360, 1.3),
      (412, 1),
      (1024, 1),
    ]) {
      testWidgets('gauge + links after a borrower is picked @$w ×$scale', (
        WidgetTester tester,
      ) async {
        await cw.pumpContracts(
          tester,
          initial: newLoan,
          width: w,
          textScale: scale,
          seed: oneBorrower(),
          extraOverrides: <Override>[
            borrowerReliabilityProvider(
              'b1',
            ).overrideWithValue(ready(goldenScore())),
          ],
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(k('reliability_summary_card')), findsOneWidget);
        expect(find.text('86%'), findsOneWidget);
        expect(find.text('Fair'), findsOneWidget);
        expect(
          find.text('19 on time · 2 late · 1 missed · 1 broken promise'),
          findsOneWidget,
        );
        expect(find.byKey(k('reliability_view_details')), findsOneWidget);
        expect(find.byKey(k('reliability_how')), findsOneWidget);
        expect(
          find.text('Advisory only. It never blocks a loan.'),
          findsOneWidget,
        );

        // Owner feedback (live S.P. Finance): the links start flush with
        // the counts text, not indented by button padding, and keep a
        // 48 dp tap target.
        final counts = tester.getRect(
          find.byKey(k('reliability_summary_counts')),
        );
        Rect textOf(String key, String label) => tester.getRect(
          find.descendant(of: find.byKey(k(key)), matching: find.text(label)),
        );
        final how = textOf('reliability_how', 'How is this calculated?');
        final view = textOf('reliability_view_details', 'View details →');
        expect(how.left, moreOrLessEquals(counts.left, epsilon: 0.5));
        // View details sits beside it on one line, or (too narrow) starts
        // the next line flush with the text.
        if (view.top < how.bottom) {
          expect(view.left, greaterThan(how.right));
        } else {
          expect(view.left, moreOrLessEquals(counts.left, epsilon: 0.5));
        }
        for (final key in <String>[
          'reliability_how',
          'reliability_view_details',
        ]) {
          expect(
            tester.getSize(find.byKey(k(key))).height,
            greaterThanOrEqualTo(48),
          );
        }
        // Phone: the gauge is centred above the details. Wide: beside them.
        final card = tester.getRect(find.byKey(k('reliability_summary_card')));
        final gauge = tester.getRect(find.byKey(k('score_gauge')));
        if (w < 600) {
          expect(gauge.center.dx, moreOrLessEquals(card.center.dx, epsilon: 1));
          expect(gauge.bottom, lessThanOrEqualTo(counts.top));
        } else {
          expect(gauge.right, lessThan(counts.left));
          expect(gauge.top, lessThan(counts.top));
          expect(gauge.bottom, greaterThan(counts.top));
        }
      });
    }

    // With the bundled fonts (the test font is far wider), both links fit
    // on one line on an ordinary phone.
    for (final width in <double>[412, 360]) {
      testWidgets('links share one line with real fonts @${width.toInt()}', (
        WidgetTester tester,
      ) async {
        await tester.runAsync(() async {
          for (final (family, asset) in <(String, String)>[
            ('Inter', 'assets/fonts/inter/Inter-Variable.ttf'),
            (
              'PlusJakartaSans',
              'assets/fonts/plus_jakarta_sans/PlusJakartaSans-Variable.ttf',
            ),
          ]) {
            await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
          }
        });
        await cw.pumpContracts(
          tester,
          initial: newLoan,
          width: width,
          seed: oneBorrower(),
          extraOverrides: <Override>[
            borrowerReliabilityProvider(
              'b1',
            ).overrideWithValue(ready(goldenScore())),
          ],
        );
        final how = tester.getRect(find.byKey(k('reliability_how')));
        final view = tester.getRect(find.byKey(k('reliability_view_details')));
        expect(view.top, moreOrLessEquals(how.top, epsilon: 0.5));
        expect(view.left, greaterThan(how.right));
        expect(tester.takeException(), isNull);
      });
    }

    for (final (String name, AsyncValue<BorrowerReliability> value)
        in <(String, AsyncValue<BorrowerReliability>)>[
          ('Risky', ready(scoreOf(onTime: 1, missed: 5))),
          ('loading', const AsyncLoading<BorrowerReliability>()),
        ]) {
      testWidgets('a $name score never blocks submit', (
        WidgetTester tester,
      ) async {
        final db = await cw.pumpContracts(
          tester,
          initial: newLoan,
          seed: oneBorrower(),
          extraOverrides: <Override>[
            borrowerReliabilityProvider('b1').overrideWithValue(value),
          ],
        );
        await showStep(tester, 'amount');
        await cw.typeInto(tester, 'sanctioned_field', '100000');
        await cw.typeInto(tester, 'upfront_flat_field', '7000');
        await showStep(tester, 'schedule');
        await cw.typeInto(tester, 'installment_field', '10000');
        await showStep(tester, 'review');
        await tester.tap(find.byKey(k('create_contract_submit')));
        await cw.pumpFrames(tester);
        final contracts = await tester.runAsync(
          () => db.collection('companies/$kCid/contracts').get(),
        );
        expect(contracts!.docs, hasLength(1));
        expect(find.text('Loan created · ₹93,000 disbursed'), findsOneWidget);
      });
    }
  });

  testWidgets('a collector sees the profile Reliability card', (
    WidgetTester tester,
  ) async {
    await pumpBorrowers(
      tester,
      width: 400,
      role: Role.collector,
      seed: aggregatesFixture(),
    );
    await tester.tap(find.byKey(k('borrower_row_b1')));
    await tester.pumpAndSettle();
    await pumpFrames(tester);
    expect(find.byKey(k('reliability_card')), findsOneWidget);
    // Collapsed by default: the header (with the score pill) only.
    expect(find.byKey(k('reliability_toggle')), findsOneWidget);
    expect(find.byKey(k('score_gauge')), findsNothing);
    await tester.ensureVisible(find.byKey(k('reliability_toggle')));
    await tester.tap(find.byKey(k('reliability_toggle')));
    await pumpFrames(tester);
    expect(find.byKey(k('score_gauge')), findsOneWidget);
    expect(find.byKey(k('reliability_how')), findsOneWidget);
    expect(find.byKey(k('borrower_new_loan')), findsNothing);
  });

  group('borrowerReliabilityProvider', () {
    Future<ProviderContainer> container(List<Override> extra) async {
      final db = FakeFirebaseFirestore();
      await aggregatesFixture().writeTo(db);
      final c = ProviderContainer(
        overrides: <Override>[...borrowerOverrides(db), ...extra],
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<BorrowerReliability> settled(ProviderContainer c) async {
      final sub = c.listen(borrowerReliabilityProvider('b1'), (_, _) {});
      addTearDown(sub.close);
      for (var i = 0; i < 20 && !sub.read().hasValue; i++) {
        await settle();
      }
      return sub.read().requireValue;
    }

    test('scores active and closed loans from the live streams', () async {
      final r = await settled(await container(const <Override>[]));
      final s = r.score!;
      expect(r.partial, isFalse);
      expect(r.windowStart, d(2022, 12, 1));
      // c1: 31 Oct on time (7 Nov due today, open: not counted). c2: 24
      // Oct on time, 31 Oct unpaid → missed. c3 (rolled over, from the
      // history streams): 5 / 12 / 19 Sep all paid on 30 Sep → 25 / 18 /
      // 11 days late → missed.
      expect(<int>[s.onTime, s.late, s.missed], <int>[2, 0, 4]);
      expect(s.percent, 33);
      expect(s.band, ReliabilityBand.risky);
    });

    test('a history error scores from the active loans (partial)', () async {
      final c = await container(<Override>[
        borrowerHistoryContractsProvider('b1').overrideWith(
          (Ref ref) => Stream<List<Contract>>.error(StateError('denied')),
        ),
      ]);
      final r = await settled(c);
      expect(r.partial, isTrue);
      final s = r.score!;
      expect(<int>[s.onTime, s.late, s.missed], <int>[2, 0, 1]);
    });

    test(
      'an active-ledger error gives "Score unavailable", never throws',
      () async {
        final c = await container(<Override>[
          activeProjectionsProvider.overrideWithValue(
            AsyncError<Map<String, ContractProjection>>(
              StateError('denied'),
              StackTrace.empty,
            ),
          ),
        ]);
        final r = await settled(c);
        expect(r.isAvailable, isFalse);
        expect(r.score, isNull);
      },
    );
  });

  testWidgets('the card shows the fallback state on a ledger error', (
    WidgetTester tester,
  ) async {
    final db = FakeFirebaseFirestore();
    await tester.runAsync(() => aggregatesFixture().writeTo(db));
    await pumpHost(
      tester,
      overrides: <Override>[
        ...borrowerOverrides(db),
        activeProjectionsProvider.overrideWithValue(
          AsyncError<Map<String, ContractProjection>>(
            StateError('denied'),
            StackTrace.empty,
          ),
        ),
      ],
      child: const ReliabilityCard(borrowerId: 'b1', initiallyExpanded: true),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(k('reliability_unavailable')), findsOneWidget);
  });
}
