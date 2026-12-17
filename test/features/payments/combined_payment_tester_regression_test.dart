// Full-regression tester (2026-12-17): gaps not covered by the sprint
// tests: an offline combined payment queues as ONE batch with client ids,
// and the calendar day agenda offers "Pay all N loans" only on a payable
// day.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/calendar/presentation/screens/calendar_screen.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart';

import '../../helpers/activity_recording.dart';
import '../contracts/contract_widget_harness.dart' show pumpFrames;
import '../dashboard/dashboard_test_support.dart' show pumpLedgerScreen;
import 'payment_test_support.dart';

Key k(String v) => ValueKey<String>(v);

final RegExp _uuidV4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

const LedgerActor _collector = LedgerActor(
  uid: 'uid-col',
  name: 'Suresh',
  deviceId: 'dev-2',
  role: Role.collector,
);

Future<void> _seedUpfront(
  PathRecordingFirestore db,
  String id,
  int loanNo,
  int sanctionedRs,
) async {
  final c = makeContract(
    id: id,
    loanNo: loanNo,
    sanctioned: rs(sanctionedRs),
    upfrontInput: 0,
  ).copyWith(borrowerId: 'b1');
  await seedLoan(
    db,
    c,
    txs: <LedgerTransaction>[
      tx(
        id,
        rs(sanctionedRs),
        d(2023, 10, 24),
        type: TxType.disbursement,
        id: 'tx-d-$id',
      ).copyWith(borrowerId: 'b1', loanNo: loanNo),
    ],
  );
}

/// Anita (b1) with three active weekly loans, as in
/// combined_payment_sheet_test (today Tue 7 Nov 2023).
LedgerSeed _seed() {
  final seed = LedgerSeed()..borrowers.add(anita());
  final c1 = contractFor(
    'b1',
    'c1',
    loanNo: 1,
    sanctionedRs: 30000,
    installmentRs: 10000,
    firstDue: d(2023, 10, 31),
    totalPaidRs: 10000,
  );
  final c2 = contractFor(
    'b1',
    'c2',
    loanNo: 2,
    sanctionedRs: 20000,
    installmentRs: 5000,
    firstDue: d(2023, 10, 31),
  );
  final c3 = contractFor(
    'b1',
    'c3',
    loanNo: 3,
    sanctionedRs: 10000,
    installmentRs: 2000,
    firstDue: d(2023, 11, 7),
  );
  seed.contracts.addAll(<Contract>[c1, c2, c3]);
  seed.transactions.add(txFor(c1, 'tx-c1-p1', 10000, d(2023, 10, 31)));
  return seed;
}

void main() {
  group('offline combined payment', () {
    test('queues ONE batch: client uuid ids, closing loan included, '
        'outcome queued', () async {
      final db = PathRecordingFirestore();
      await _seedUpfront(db, 'c1', 1, 30000);
      await _seedUpfront(db, 'c2', 2, 10000);
      db.offline = true;
      final from = db.batches.length;
      final repo = PaymentRepository(
        firestore: db,
        clock: clockAt(d(2023, 11, 7)),
        commitGrace: const Duration(milliseconds: 50),
      );
      final r = await repo.recordCombinedPayment(
        RecordCombinedPaymentCommand(
          cid: kCid,
          borrower: anita(),
          parts: <(ContractSnapshot, Money)>[
            (await readSnapshot(db, 'c1'), rs(5000)),
            (await readSnapshot(db, 'c2'), rs(10000)),
          ],
          paidOn: d(2023, 11, 7),
          mode: PaymentMode.cash,
          actor: _collector,
        ),
      );
      expect(r.outcome, WriteOutcome.queued);
      expect(r.parts.map((PaymentWriteResult p) => p.outcome), <WriteOutcome>[
        WriteOutcome.queued,
        WriteOutcome.queued,
      ]);
      expect(r.parts.last.closed, isTrue);
      expect(_uuidV4.hasMatch(r.groupId), isTrue);

      final first = db.since(from).first;
      // Every part's tx is a set() on a client-generated id, so a retried
      // (re-sent) batch rewrites the same docs instead of adding new ones.
      for (final p in r.parts) {
        expect(_uuidV4.hasMatch(p.id), isTrue, reason: p.id);
        expect(first.paths, contains('companies/$kCid/transactions/${p.id}'));
      }
      expect(first.activity, hasLength(1));
      expect(_uuidV4.hasMatch(first.activity.single.split('/').last), isTrue);
      // Locally applied: exactly 2 payments, each on its own loan.
      final pays = <Map<String, dynamic>>[
        for (final id in <String>['c1', 'c2'])
          for (final t in await rawDocs(db, 'transactions', id))
            if (t['type'] == 'payment') t,
      ];
      expect(pays, hasLength(2));
      expect(
        pays.map((Map<String, dynamic> t) => t['groupId']).toSet(),
        <String>{r.groupId},
      );
    });
  });

  for (final width in <double>[400, 1024]) {
    final w = width.toInt();
    testWidgets('calendar: today offers Pay all 3 loans and opens the sheet; '
        'a future day does not @$w', (WidgetTester tester) async {
      await pumpLedgerScreen(
        tester,
        const CalendarScreen(),
        width: width,
        height: 3600,
        role: Role.collector,
        seed: _seed(),
      );
      final agenda = find.byKey(k('day_agenda_2023-11-07'));
      expect(agenda, findsOneWidget);
      final payAll = find.byKey(k('pay_all_loans_b1'));
      expect(payAll, findsOneWidget);
      expect(find.text('Pay all 3 loans'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // A future day (Tue 14 Nov) has dues on all 3 loans but is not
      // payable yet: no Pay all.
      await tester.tap(find.byKey(k('cal_day_2023-11-14')));
      await pumpFrames(tester);
      expect(find.byKey(k('day_agenda_2023-11-14')), findsOneWidget);
      expect(find.byKey(k('pay_all_loans_b1')), findsNothing);

      // Back on today, the action opens the combined sheet.
      await tester.tap(find.byKey(k('cal_day_2023-11-07')));
      await pumpFrames(tester);
      await tester.ensureVisible(find.byKey(k('pay_all_loans_b1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(k('pay_all_loans_b1')));
      await tester.pumpAndSettle();
      expect(find.byKey(k('combined_payment_sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
