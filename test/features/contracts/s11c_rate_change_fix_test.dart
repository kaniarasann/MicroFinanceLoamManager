import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/data/contract_event_repository.dart';

import 'interest_widget_harness.dart';

/// Sprint 11c fix pass (attempt 2), device case Loan #04: ₹10,000 at 2% a
/// week, disbursed Tue 8 Dec 2026, first due Tue 15 Dec; ₹400 paid on
/// 8 Dec (₹200 interest + ₹200 principal), so the running 15 Dec period
/// is paid. A rate change starts from 22 Dec at the earliest.
void main() {
  final today = day(2026, 12, 8);
  final loan = interestLoan(
    weekday: 2,
    firstDue: day(2026, 12, 15),
    disbursedOn: today,
  );
  final txs = <LedgerTransaction>[
    itx('tx-d', 10000, today, type: TxType.disbursement),
    itx('p1', 400, today),
  ];

  Finder inKey(String key, String text) => find.descendant(
    of: find.byKey(k(key)),
    matching: find.text(text),
    matchRoot: true,
  );

  Future<void> tap(WidgetTester t, String key) async {
    final f = find.byKey(k(key));
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await pumpFrames(t);
  }

  group('repository', () {
    late PathRecordingFirestore db;
    late ContractEventRepository repo;

    setUp(() async {
      db = PathRecordingFirestore();
      repo = ContractEventRepository(
        firestore: db,
        clock: clockAt(today),
        uuid: SeqUuid(),
      );
      await seedInterest(db, loan, txs: txs);
    });

    Future<ContractEventTarget> target() async => ContractEventTarget(
      cid: kCid,
      snapshot: await readInterestSnapshot(db, 'c1'),
      actor: kActor,
      role: Role.owner,
    );

    test('refuses the running period (15 Dec); accepts 22 Dec', () async {
      await expectLater(
        repo.changeRate(
          await target(),
          effectiveFrom: day(2026, 12, 15),
          newRateBps: 150,
        ),
        throwsA(
          isA<ValidationFailure>()
              .having(
                (ValidationFailure f) => f.field,
                'field',
                ContractEventFields.effectiveFrom,
              )
              .having(
                (ValidationFailure f) => f.message,
                'message',
                'The rate can change from the next period onwards.',
              ),
        ),
      );
      expect(db.batches, isEmpty);
      final res = await repo.changeRate(
        await target(),
        effectiveFrom: day(2026, 12, 22),
        newRateBps: 150,
      );
      expect(res.id, 'id-0');
      final e = (await rawDoc(db, 'contractEvents/id-0'))!;
      expect(e['effectiveFrom'], '2026-12-22');
      expect(e['rateBpsBefore'], 200);
      expect(e['rateBpsAfter'], 150);
      // Later future periods stay allowed.
      await repo.changeRate(
        await target(),
        effectiveFrom: day(2027, 1, 5),
        newRateBps: 175,
      );
    });

    test('mid-period: the running period is the next due date', () async {
      final mid = ContractEventRepository(
        firestore: db,
        clock: clockAt(day(2026, 12, 16)),
        uuid: SeqUuid(),
      );
      await expectLater(
        mid.changeRate(
          await target(),
          effectiveFrom: day(2026, 12, 22),
          newRateBps: 150,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      await mid.changeRate(
        await target(),
        effectiveFrom: day(2026, 12, 29),
        newRateBps: 150,
      );
    });
  });

  group('widgets', () {
    for (final width in <double>[400, 1200]) {
      testWidgets('rate sheet starts after the paid running period '
          '@${width.toInt()}', (WidgetTester t) async {
        final fake = FakeEventActions();
        await pumpInterest(
          t,
          contract: loan,
          today: today,
          txs: txs,
          width: width,
          actions: fake,
        );
        await tap(t, 'action_bar_overflow');
        await tap(t, 'menu_change_rate');
        // The running (paid) 15 Dec period is never offered.
        expect(inKey('rate_change_sheet', 'Tue, 15 Dec'), findsNothing);
        expect(
          inKey('rate_change_sheet', 'Tue, 15 Dec · next period'),
          findsNothing,
        );
        expect(inKey('rate_from_0', 'Tue, 22 Dec · next period'), findsOne);
        expect(inKey('rate_from_1', 'Tue, 29 Dec'), findsOne);
        expect(inKey('rate_from_2', 'Tue, 5 Jan'), findsOne);
        expect(
          t.widget<ChoiceChip>(find.byKey(k('rate_from_0'))).selected,
          isTrue,
        );
        await typeInto(t, 'rate_new', '1.5');
        expect(
          find.text('Interest from 22 Dec ₹147 instead of ₹196'),
          findsOne,
        );
        await tap(t, 'rate_confirm');
        expect(fake.calls.single.kind, 'rate');
        expect(fake.calls.single.date, day(2026, 12, 22));
        expect(fake.calls.single.bps, 150);
      });
    }

    testWidgets('rate tile: current rate + upcoming line; history starts on '
        'the disbursement date', (WidgetTester t) async {
      await pumpInterest(
        t,
        contract: loan,
        today: today,
        txs: txs,
        events: <ContractEvent>[
          ownerEvent(
            'r1',
            ContractEventType.rateChange,
            today,
            from: day(2026, 12, 22),
            before: 200,
            after: 150,
          ),
        ],
      );
      expect(t.takeException(), isNull);
      expect(inKey('tile_rate_current', '2% / week'), findsOneWidget);
      expect(inKey('tile_rate_upcoming', '1.5% from 22 Dec'), findsOneWidget);
      expect(
        inKey('rate_history_start', '2.00% per week · from 8 Dec 2026'),
        findsOneWidget,
      );
    });

    testWidgets('rate tile: no upcoming line without a future change', (
      WidgetTester t,
    ) async {
      await pumpInterest(t, contract: loan, today: today, txs: txs);
      expect(inKey('tile_rate_current', '2% / week'), findsOneWidget);
      expect(find.byKey(k('tile_rate_upcoming')), findsNothing);
    });
  });
}
