import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/data/contract_event_repository.dart';
import 'package:nordic_ledger/features/contracts/data/contract_repository.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart'
    show PaymentRepository, RecordPaymentCommand;

import 'interest_test_support.dart';

/// Sprint 11b (Task 47): runs one interest-loan story through the real
/// repositories and writes every batch they commit, as exact maps, to
/// `firebase/test/fixtures/s11b_maps.json`. `firebase/test/tester_s11b.test.js`
/// replays those batches against the deployed rules in the emulator, so the
/// Dart writers and the rules are checked against each other.
///
/// Encoding: a doc absent before the batch is a `set` of its full map
/// (`recordedAt` → server timestamp); an existing doc is an `update` of the
/// changed keys (`nextLoanNo` / `totalPaidPaise` / `totalWaivedPaise` as
/// increments). Timestamps are `{"__ts": [seconds, nanos]}`.
void main() {
  test('dump the exact batches of the interest-loan story', () async {
    final db = PathRecordingFirestore();
    final clock = FixedClock.ist(2026, 11, 30, 10);
    await seedCompany(db);
    final contracts = ContractRepository(
      firestore: db,
      clock: clock,
      uuid: SeqUuid('c'),
    );
    final payments = PaymentRepository(
      firestore: db,
      clock: clock,
      uuid: SeqUuid('p'),
    );
    final events = ContractEventRepository(
      firestore: db,
      clock: clock,
      uuid: SeqUuid('e'),
    );
    const collector = LedgerActor(
      uid: 'col',
      name: 'Suresh',
      deviceId: 'dev-2',
      role: Role.collector,
    );

    final steps = <Map<String, Object?>>[];
    Future<void> step(
      String name,
      String uid,
      Future<Object?> Function() run,
    ) async {
      final before = await _dump(db);
      final from = db.batches.length;
      await run();
      final after = await _dump(db);
      steps.add(<String, Object?>{
        'name': name,
        'uid': uid,
        'batches': <Object?>[
          for (final b in db.since(from))
            <Object?>[for (final p in b.paths) _op(p, before, after)],
        ],
      });
    }

    void at(int y, int m, int d) => clock.now = DateTime(y, m, d, 10);

    // --- creates (30 Nov 2026)
    await step(
      'interest create: open-ended, weekly',
      kOwnerUid,
      () => contracts.createInterestLoan(
        CreateInterestLoanCommand(
          cid: kCid,
          borrower: anita(),
          sanctioned: r(10000),
          feeInput: 20000,
          interestRateBps: 200,
          repaymentStyle: RepaymentStyle.openEnded,
          frequency: Frequency.weekly,
          preferredWeekday: 1,
          firstDueDate: day(2026, 12, 7),
          disbursedOn: day(2026, 11, 30),
          cachedNextLoanNo: 3,
          actor: kActor,
          purpose: 'Shop stock',
        ),
      ),
    );
    await step(
      'interest create: fixed principal, semi-monthly, % fee',
      kOwnerUid,
      () => contracts.createInterestLoan(
        CreateInterestLoanCommand(
          cid: kCid,
          borrower: anita(),
          sanctioned: r(12000),
          feeMode: UpfrontMode.percent,
          feeInput: 100,
          interestRateBps: 150,
          repaymentStyle: RepaymentStyle.fixedPrincipal,
          principalPerPeriod: r(3000),
          frequency: Frequency.semiMonthly,
          scheduleMonthDays: const <int>[1, 16],
          firstDueDate: day(2026, 12, 7),
          disbursedOn: day(2026, 11, 30),
          cachedNextLoanNo: 4,
          actor: kActor,
        ),
      ),
    );
    await step(
      'interest create: open-ended, custom every 2 weeks',
      kOwnerUid,
      () => contracts.createInterestLoan(
        CreateInterestLoanCommand(
          cid: kCid,
          borrower: anita(),
          sanctioned: r(5000),
          interestRateBps: 300,
          repaymentStyle: RepaymentStyle.openEnded,
          frequency: Frequency.custom,
          preferredWeekday: 5,
          everyNWeeks: 2,
          firstDueDate: day(2026, 12, 4),
          disbursedOn: day(2026, 11, 30),
          cachedNextLoanNo: 5,
          actor: kActor,
        ),
      ),
    );
    const open = 'c-0';
    const fixed = 'c-3';

    Future<Object?> pay(String id, int rupees, LedgerActor who) async =>
        payments.recordPayment(
          RecordPaymentCommand(
            cid: kCid,
            snapshot: await readInterestSnapshot(db, id),
            amount: r(rupees),
            paidOn: CivilDate.todayIst(clock),
            mode: PaymentMode.cash,
            actor: who,
          ),
        );
    Future<ContractEventTarget> target(String id) async => ContractEventTarget(
      cid: kCid,
      snapshot: await readInterestSnapshot(db, id),
      actor: kActor,
      role: Role.owner,
    );

    // --- payments by the collector
    at(2026, 12, 7);
    await step(
      'collector payment ₹200 (interest only)',
      'col',
      () => pay(open, 200, collector),
    );
    at(2026, 12, 14);
    await step(
      'collector payment ₹400 (interest + principal)',
      'col',
      () => pay(open, 400, collector),
    );

    // --- owner actions on 28 Dec (21 Dec missed; fixed loan's 16 Dec missed)
    at(2026, 12, 28);
    await step(
      'rateChange 2% → 1.5% from 4 Jan',
      kOwnerUid,
      () async => events.changeRate(
        await target(open),
        effectiveFrom: day(2027, 1, 4),
        newRateBps: 150,
        note: 'Agreed at visit',
      ),
    );
    await step(
      'interestWaive 21 Dec',
      kOwnerUid,
      () async => events.waiveInterest(
        await target(open),
        periodDueDate: day(2026, 12, 21),
        reason: 'Hospital bills',
      ),
    );
    await step(
      'eventReversal of the waive',
      kOwnerUid,
      () async => events.reverseEvent(
        await target(open),
        eventId: 'e-2',
        reason: 'Entered by mistake',
      ),
    );
    await step(
      'interestCapitalise 21 Dec',
      kOwnerUid,
      () async => events.capitaliseInterest(
        await target(open),
        periodDueDate: day(2026, 12, 21),
      ),
    );
    await step(
      'eventReversal of the rate change',
      kOwnerUid,
      () async => events.reverseEvent(
        await target(open),
        eventId: 'e-0',
        reason: 'Wrong loan',
      ),
    );
    await step(
      'interestDefer 16 Dec (fixed loan)',
      kOwnerUid,
      () async => events.deferInterest(
        await target(fixed),
        periodDueDate: day(2026, 12, 16),
        note: 'Till harvest',
      ),
    );

    // --- the collector closes the open-ended loan with its payoff
    final payoff = (await readInterestSnapshot(
      db,
      open,
    )).interestOn(day(2026, 12, 28))!.payoff(day(2026, 12, 28));
    await step(
      'collector pays the payoff: closes the loan',
      'col',
      () => pay(open, payoff.paise ~/ 100, collector),
    );
    expect((await rawDoc(db, 'contracts/$open'))!['status'], 'closed');

    // Every step wrote exactly one batch with one activity entry.
    for (final s in steps) {
      final batches = s['batches']! as List<Object?>;
      expect(batches, hasLength(1), reason: '${s['name']}');
    }
    for (final b in db.batches) {
      expect(b.activity, hasLength(1));
    }

    final out = File('firebase/test/fixtures/s11b_maps.json');
    out.parent.createSync(recursive: true);
    out.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(<String, Object?>{'generatedBy': 'test/features/contracts/s11b_rules_fixture_test.dart', 'ownerUid': kOwnerUid, 'collectorUid': 'col', 'steps': steps})}\n',
    );
  });
}

const List<String> _collections = <String>[
  'contracts',
  'transactions',
  'installments',
  'activity',
  'contractEvents',
  'attachments',
];

/// Every doc of the company, keyed by path relative to the company ('' is
/// the company doc).
Future<Map<String, Map<String, dynamic>>> _dump(
  PathRecordingFirestore db,
) async {
  final out = <String, Map<String, dynamic>>{
    '': (await db.doc('companies/$kCid').get()).data()!,
  };
  for (final col in _collections) {
    for (final d in (await db.collection('companies/$kCid/$col').get()).docs) {
      out['$col/${d.id}'] = d.data();
    }
  }
  return out;
}

const Set<String> _incrementKeys = <String>{
  'nextLoanNo',
  'totalPaidPaise',
  'totalWaivedPaise',
};

Map<String, Object?> _op(
  String fullPath,
  Map<String, Map<String, dynamic>> before,
  Map<String, Map<String, dynamic>> after,
) {
  const prefix = 'companies/$kCid';
  final path = fullPath == prefix ? '' : fullPath.substring(prefix.length + 1);
  final now = after[path]!;
  final was = before[path];
  if (was == null) {
    return <String, Object?>{
      'op': 'set',
      'path': path,
      'data': <String, Object?>{
        for (final e in now.entries)
          e.key: e.key == 'recordedAt'
              ? <String, Object?>{'__server': true}
              : _enc(e.value),
      },
    };
  }
  final changed = <String, Object?>{};
  for (final k in <String>{...was.keys, ...now.keys}) {
    final a = was[k];
    final b = now[k];
    if (_same(a, b)) continue;
    changed[k] = _incrementKeys.contains(k) && a is int && b is int
        ? <String, Object?>{'__inc': b - a}
        : _enc(b);
  }
  return <String, Object?>{'op': 'update', 'path': path, 'data': changed};
}

bool _same(Object? a, Object? b) => jsonEncode(_enc(a)) == jsonEncode(_enc(b));

Object? _enc(Object? v) => switch (v) {
  final Timestamp t => <String, Object?>{
    '__ts': <int>[t.seconds, t.nanoseconds],
  },
  final Map<String, dynamic> m => <String, Object?>{
    for (final e in m.entries) e.key: _enc(e.value),
  },
  final List<dynamic> l => <Object?>[for (final x in l) _enc(x)],
  _ => v,
};
