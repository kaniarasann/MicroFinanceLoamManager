import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/status_pill.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
import 'package:nordic_ledger/domain/activity/activity_feed.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/activity/presentation/activity_visuals.dart';
import 'package:nordic_ledger/features/activity/presentation/widgets/activity_detail_pane.dart';
import 'package:nordic_ledger/features/activity/presentation/widgets/activity_tile.dart';

import '../../domain/ledger/interest_fixtures.dart';

/// Sprint 11d (Task 50 C): activity visuals of the four interest-loan
/// actions, their reversals and the interest split of payments.
void main() {
  const actor = ActivityActor(
    uid: 'uid-owner',
    name: 'Kani',
    role: Role.owner,
    deviceId: 'dev',
  );
  final loan = interestLoan(weekday: 2, firstDue: day(2026, 12, 15));
  final now = noonIst(day(2026, 12, 8));
  final today = day(2026, 12, 8);

  final rate = iev(
    'r1',
    ContractEventType.rateChange,
    now,
    from: day(2026, 12, 22),
    before: 200,
    after: 150,
  );
  final rateEntry = ActivityBuilder.interestRateChanged(
    contract: loan,
    event: rate,
    actor: actor,
    now: now,
  );
  final rateUndo = ActivityBuilder.contractEventReversed(
    contract: loan,
    original: rate,
    reversal: iev('u1', ContractEventType.eventReversal, now, reverses: 'r1'),
    actor: actor,
    now: now,
  );
  final waive = iev(
    'w1',
    ContractEventType.interestWaive,
    now,
    period: day(2026, 12, 15),
  );
  final waived = ActivityBuilder.interestWaived(
    contract: loan,
    event: waive,
    actor: actor,
    now: now,
    amount: r(200),
  );
  final waiveUndo = ActivityBuilder.contractEventReversed(
    contract: loan,
    original: waive,
    reversal: iev('u2', ContractEventType.eventReversal, now, reverses: 'w1'),
    actor: actor,
    now: now,
    amount: r(200),
  );
  final capitalised = ActivityBuilder.interestCapitalised(
    contract: loan,
    event: iev(
      'k1',
      ContractEventType.interestCapitalise,
      now,
      period: day(2026, 12, 15),
    ),
    actor: actor,
    now: now,
    amount: r(200),
  );
  final deferred = ActivityBuilder.interestDeferred(
    contract: loan,
    event: iev(
      'd1',
      ContractEventType.interestDefer,
      now,
      period: day(2026, 12, 22),
    ),
    actor: actor,
    now: now,
    amount: r(150),
  );
  final payment = ActivityBuilder.paymentRecorded(
    id: 'p1',
    contract: loan,
    payment: itx('tx-1', 450, today),
    closes: false,
    actor: actor,
    now: now,
    split: InterestSplit(interest: r(200), principal: r(200), deferred: r(50)),
  );

  group('domain', () {
    test('rate change: before → after, effective from; reversal swaps', () {
      expect(activityRateMove(rateEntry), '2% → 1.5%');
      expect(activityInterestBrief(rateEntry), '2% → 1.5% from 22 Dec');
      expect(activityInterestDetails(rateEntry), <ActivityDetailLine>[
        const ActivityDetailLine('Rate per period', text: '2% → 1.5%'),
        const ActivityDetailLine('Effective from', text: '22 Dec 2026'),
      ]);
      expect(isActivityReversal(rateEntry), isFalse);
      expect(activityEventLabel(rateEntry), 'Rate changed');
      expect(activityEventTone(rateEntry), ActivityTone.neutral);

      expect(isActivityReversal(rateUndo), isTrue);
      expect(activityRateMove(rateUndo), '1.5% → 2%');
      expect(activityInterestBrief(rateUndo), '1.5% → 2% from 22 Dec');
      expect(activityEventLabel(rateUndo), 'Rate change reversed');
      expect(activityEventTone(rateUndo), ActivityTone.destructive);
      expect(activitySummary(rateUndo), contains('Reversed rate change'));
    });

    test('waive / capitalise / defer: period due + amount', () {
      expect(activityInterestBrief(waived), 'Period due 15 Dec');
      expect(activityInterestDetails(waived), <ActivityDetailLine>[
        const ActivityDetailLine('Period due', text: '15 Dec 2026'),
      ]);
      expect(waived.amount, r(200));
      expect(activityInterestBrief(capitalised), 'Period due 15 Dec');
      expect(activityInterestBrief(deferred), 'Period due 22 Dec');
      expect(activityEventLabel(waiveUndo), 'Interest waiver reversed');
      expect(activityEventLabel(capitalised), 'Interest added to principal');
      expect(activityEventTone(deferred), ActivityTone.schedule);
      expect(activityEventTone(waiveUndo), ActivityTone.destructive);
    });

    test('payment split from meta.*Paise', () {
      expect(
        activityInterestBrief(payment),
        'Interest ₹200 · Principal ₹200 · Deferred ₹50',
      );
      expect(activityInterestDetails(payment), <ActivityDetailLine>[
        ActivityDetailLine('Interest', money: r(200)),
        ActivityDetailLine('Principal', money: r(200)),
        ActivityDetailLine('Deferred interest', money: r(50)),
      ]);
    });

    test('no split / no meta: nothing extra', () {
      final plain = payment.copyWith(meta: const <String, dynamic>{});
      expect(activityInterestBrief(plain), isNull);
      expect(activityInterestDetails(plain), isEmpty);
      final bare = rateEntry.copyWith(meta: null, changes: null);
      expect(activityInterestBrief(bare), isNull);
      expect(activitySummary(bare), 'Changed rate on ${bare.subjectLabel}');
      final zeroDeferred = payment.copyWith(
        meta: const <String, dynamic>{
          'interestPaise': 100,
          'principalPaise': 0,
        },
      );
      expect(activityInterestBrief(zeroDeferred), 'Interest ₹1 · Principal ₹0');
      expect(
        activityInterestDetails(
          payment.copyWith(type: ActivityType.loanCreated),
        ),
        isEmpty,
      );
      expect(activityInterestBrief(waived.copyWith(meta: null)), isNull);
      final fromOnly = rateEntry.copyWith(
        meta: const <String, dynamic>{'effectiveFrom': '2026-12-22'},
      );
      expect(activityInterestBrief(fromOnly), 'From 22 Dec');
      final moveOnly = rateEntry.copyWith(
        meta: const <String, dynamic>{
          'rateBpsBefore': 200,
          'rateBpsAfter': 150,
        },
      );
      expect(activityInterestBrief(moveOnly), '2% → 1.5%');
    });

    test('non-interest reversal label falls back', () {
      final e = payment.copyWith(
        meta: const <String, dynamic>{'reversal': true},
      );
      expect(activityEventLabel(e), 'Payment reversed');
    });

    test('a reversal pill: undo icon, terracotta, label', () {
      final pill = activityEventPill(rateUndo);
      expect(pill.kind, StatusKind.overdue);
      expect(pill.icon, Icons.undo);
      expect(pill.label, 'Rate change reversed');
      final normal = activityEventPill(rateEntry);
      expect(normal.icon, Icons.percent);
      expect(normal.kind, StatusKind.info);
    });
  });

  Future<void> pump(WidgetTester t, Widget child, double width) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: child),
      ),
    );
    await t.pump();
  }

  Finder inKey(String key, String text) => find.descendant(
    of: find.byKey(ValueKey<String>(key)),
    matching: find.text(text),
    matchRoot: true,
  );

  for (final width in <double>[400, 1280]) {
    group('widgets @${width.toInt()}', () {
      testWidgets('tile: rate brief + reversal pill', (WidgetTester t) async {
        await pump(
          t,
          ListView(
            children: <Widget>[
              ActivityTile(event: rateEntry, onTap: () {}),
              ActivityTile(event: rateUndo, onTap: () {}),
              ActivityTile(event: waived, onTap: () {}),
              ActivityTile(event: payment, onTap: () {}),
            ],
          ),
          width,
        );
        expect(t.takeException(), isNull);
        expect(
          inKey(
            'activity_tile_detail_${rateEntry.id}',
            '2% → 1.5% from 22 Dec · Reason: Negotiated',
          ),
          findsOne,
        );
        expect(find.text('Rate change reversed'), findsOne);
        expect(find.byIcon(Icons.undo), findsOne);
        expect(
          inKey(
            'activity_tile_detail_${waived.id}',
            'Period due 15 Dec · Reason: Negotiated',
          ),
          findsOne,
        );
        expect(
          inKey(
            'activity_tile_detail_${payment.id}',
            'Interest ₹200 · Principal ₹200 · Deferred ₹50',
          ),
          findsOne,
        );
      });

      testWidgets('detail: rate lines replace the changes table', (
        WidgetTester t,
      ) async {
        await pump(t, ActivityDetailPane(event: rateUndo, today: today), width);
        expect(t.takeException(), isNull);
        expect(
          inKey('activity_detail_line_Rate per period', '1.5% → 2%'),
          findsOne,
        );
        expect(
          inKey('activity_detail_line_Effective from', '22 Dec 2026'),
          findsOne,
        );
        expect(find.text('Rate change reversed'), findsOne);
      });

      testWidgets('detail: waiver period + amount; payment split', (
        WidgetTester t,
      ) async {
        await pump(t, ActivityDetailPane(event: waived, today: today), width);
        expect(
          inKey('activity_detail_line_Period due', '15 Dec 2026'),
          findsOne,
        );
        expect(inKey('activity_detail_amount', '₹200'), findsOne);
        await pump(t, ActivityDetailPane(event: payment, today: today), width);
        expect(inKey('activity_detail_line_Interest', '₹200'), findsOne);
        expect(inKey('activity_detail_line_Principal', '₹200'), findsOne);
        expect(
          inKey('activity_detail_line_Deferred interest', '₹50'),
          findsOne,
        );
        expect(t.takeException(), isNull);
      });
    });
  }
}
