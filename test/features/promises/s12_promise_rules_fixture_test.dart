import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/firebase/firestore_paths.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/promises/data/promise_repository.dart';

import '../../domain/ledger/interest_fixtures.dart' as ifx;
import '../../domain/ledger/ledger_fixtures.dart';
import '../contracts/interest_test_support.dart' show SeqUuid;

/// Sprint 12 (Tasks 5–6): runs promises and withdrawals through the real
/// [PromiseRepository] (so `ModelCodecs.promise` and the real
/// `ActivityBuilder` / `ActivityWriter` output) and writes each committed
/// batch, as exact maps, to `firebase/test/fixtures/s12_promise_maps.json`.
/// `firebase/test/sprint12_promise_fixture.test.js` replays them, in order,
/// against the rules in the emulator, so the writers and the rules stay in
/// sync.
///
/// Encoding (as s11b): `{"__server": true}` is `serverTimestamp()` (the
/// `recordedAt` keys), `{"__ts": [seconds, nanos]}` a `Timestamp`.
const String _cid = 'S12F';
const String _ownerUid = 'uid-owner';
const String _collectorUid = 'col';
const String _collector2Uid = 'col2';

const LedgerActor _owner = LedgerActor(
  uid: _ownerUid,
  name: 'Ravi',
  deviceId: 'dev-uid-owner',
);
const LedgerActor _collector = LedgerActor(
  uid: _collectorUid,
  name: 'Suresh',
  deviceId: 'dev-col',
  role: Role.collector,
);
const LedgerActor _collector2 = LedgerActor(
  uid: _collector2Uid,
  name: 'Meena',
  deviceId: 'dev-col2',
  role: Role.collector,
);

/// The loans the replay seeds (active, upfront and interest).
const List<Map<String, Object?>> _contracts = <Map<String, Object?>>[
  <String, Object?>{
    'id': 'c-up',
    'borrowerId': 'b1',
    'borrowerName': 'Anita Sharma',
    'loanNo': 4,
    'kind': 'upfront',
  },
  <String, Object?>{
    'id': 'c-int',
    'borrowerId': 'b2',
    'borrowerName': 'Suresh Verma',
    'loanNo': 5,
    'kind': 'interest',
  },
];

void main() {
  test('dump the exact promise / withdrawal batches', () async {
    const today = CivilDate(2026, 12, 14);
    final db = FakeFirebaseFirestore();
    final repo = PromiseRepository(
      firestore: db,
      clock: FixedClock.ist(2026, 12, 14, 11),
      uuid: SeqUuid('s12'),
    );

    // Upfront: weekly ₹10,000 from Mon 23 Nov → ₹30,000 overdue + ₹10,000
    // due today. Interest: 2% weekly on ₹10,000 from 7 Dec → ₹200 overdue
    // + ₹200 due today.
    final up = makeContract(
      id: 'c-up',
      loanNo: 4,
      weekday: 1,
      firstDue: const CivilDate(2026, 11, 23),
      disbursedOn: const CivilDate(2026, 11, 16),
    ).copyWith(borrowerId: 'b1', borrowerName: 'Anita Sharma');
    final upP = project(up, const <LedgerTransaction>[], today);
    final inte = ifx
        .interestLoan(
          id: 'c-int',
          loanNo: 5,
          firstDue: const CivilDate(2026, 12, 7),
          disbursedOn: const CivilDate(2026, 11, 30),
        )
        .copyWith(borrowerId: 'b2', borrowerName: 'Suresh Verma');
    final intP = projectAny(
      contract: inte,
      installments: const <Installment>[],
      transactions: const <LedgerTransaction>[],
      today: today,
    );
    expect(promisableAmount(upP), const Money.fromRupees(40000));
    expect(promisableAmount(intP), const Money.fromRupees(400));

    final steps = <Map<String, Object?>>[];
    final docs = <String, Promise>{};

    Future<Promise> step(
      String name,
      LedgerActor actor,
      Future<LedgerWriteResult> Function() run,
    ) async {
      final r = await run();
      final pRaw = (await db.doc(FirestorePaths.promise(_cid, r.id)).get())
          .data()!;
      final activityId = pRaw['activityId'] as String;
      final aRaw =
          (await db.doc(FirestorePaths.activityDoc(_cid, activityId)).get())
              .data()!;
      expect(pRaw.containsKey('id'), isFalse);
      expect(pRaw.containsKey('deviceId'), isFalse);
      steps.add(<String, Object?>{
        'name': name,
        'uid': actor.uid,
        'promiseId': r.id,
        'batch': <Object?>[
          <String, Object?>{
            'op': 'set',
            'path': 'activity/$activityId',
            'data': _encDoc(aRaw),
          },
          <String, Object?>{
            'op': 'set',
            'path': 'promises/${r.id}',
            'data': _encDoc(pRaw),
          },
        ],
      });
      final read = ModelCodecs.promise.fromFirestore(
        await db.doc(FirestorePaths.promise(_cid, r.id)).get(),
        null,
      );
      docs[r.id] = read;
      return read;
    }

    Future<Promise> record(
      String name,
      LedgerActor actor,
      Contract c,
      ContractProjection p, {
      required PromiseReason reason,
      String? text,
      int amountPaise = 350000,
      CivilDate promisedOn = const CivilDate(2026, 12, 16),
    }) => step(
      name,
      actor,
      () => repo.record(
        RecordPromiseCommand(
          cid: _cid,
          contract: c,
          projection: p,
          promisedOn: promisedOn,
          amount: Money(amountPaise),
          reasonCode: reason,
          reasonText: text,
          openPromise: null,
          actor: actor,
        ),
      ),
    );

    Future<Promise> withdraw(
      String name,
      LedgerActor actor,
      Contract c,
      Promise of, {
      String? note,
    }) => step(
      name,
      actor,
      () => repo.withdraw(
        WithdrawPromiseCommand(
          cid: _cid,
          contract: c,
          promise: of,
          outcome: PromiseOutcome.open,
          actor: actor,
          note: note,
        ),
      ),
    );

    final p1 = await record(
      'collector records a promise (notHome, no text)',
      _collector,
      up,
      upP,
      reason: PromiseReason.notHome,
    );
    await record(
      'owner records a promise (other + text, interest loan)',
      _owner,
      inte,
      intP,
      reason: PromiseReason.other,
      text: 'Shop closed for a wedding',
      amountPaise: 19600,
    );
    await withdraw(
      'collector withdraws own promise (no note)',
      _collector,
      up,
      p1,
    );
    final p3 = await record(
      'collector records a promise (paymentDelayed + text)',
      _collector,
      up,
      upP,
      reason: PromiseReason.paymentDelayed,
      text: 'Salary on Wednesday',
      promisedOn: const CivilDate(2026, 12, 21),
    );
    await withdraw(
      'owner withdraws the collector promise (with note)',
      _owner,
      up,
      p3,
      note: 'Borrower paid at office',
    );
    final p4 = await record(
      'second collector records a promise (sickEmergency)',
      _collector2,
      inte,
      intP,
      reason: PromiseReason.sickEmergency,
      amountPaise: 1,
    );
    await withdraw(
      'second collector withdraws own promise',
      _collector2,
      inte,
      p4,
      note: 'Wrong amount',
    );

    expect(steps, hasLength(7));
    expect(docs.values.where((Promise p) => p.isWithdrawal), hasLength(3));

    final out = File('firebase/test/fixtures/s12_promise_maps.json');
    out.parent.createSync(recursive: true);
    out.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'generatedBy': 'test/features/promises/s12_promise_rules_fixture_test.dart',
        'ownerUid': _ownerUid,
        'collectorUids': <String>[_collectorUid, _collector2Uid],
        'contracts': _contracts,
        'steps': steps,
      })}\n',
    );
  });
}

/// A doc as stored, with `recordedAt` (a resolved server timestamp in the
/// fake) put back as `serverTimestamp()`.
Map<String, Object?> _encDoc(Map<String, dynamic> m) => <String, Object?>{
  for (final e in m.entries)
    e.key: e.key == 'recordedAt'
        ? <String, Object?>{'__server': true}
        : _enc(e.value),
};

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
