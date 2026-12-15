import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/activity_writer.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/firebase/firestore_paths.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../../domain/ledger/ledger_fixtures.dart';

const ActivityActor _owner = ActivityActor(
  uid: 'uid-owner',
  name: 'Ravi',
  role: Role.owner,
  deviceId: 'dev-1',
);
final DateTime _now = DateTime.utc(2026, 11, 30, 4, 30);

ActivityEvent _created() => ActivityBuilder.loanCreated(
  id: 'act-1',
  contract: makeContract(loanNo: 7),
  actor: _owner,
  now: _now,
);

void main() {
  // Installs the fake FieldValue platform before any FieldValue is built.
  FakeFirebaseFirestore();

  test('paths', () {
    expect(FirestorePaths.activity('co-1'), 'companies/co-1/activity');
    expect(
      FirestorePaths.activityDoc('co-1', 'a'),
      'companies/co-1/activity/a',
    );
  });

  group('toFirestore', () {
    test('stamps recordedAt with serverTimestamp and occurredAt as a '
        'Timestamp; drops the id and null fields', () {
      final data = ActivityWriter.toFirestore(_created());
      expect(data.containsKey('id'), isFalse);
      expect(data['recordedAt'], FieldValue.serverTimestamp());
      expect(data['occurredAt'], Timestamp.fromDate(_now));
      expect(data['type'], 'loanCreated');
      expect(data['categories'], <String>['loans']);
      expect(data['actorUid'], 'uid-owner');
      expect(data['actorRole'], 'owner');
      expect(data['schemaVersion'], 1);
      for (final k in <String>['reason', 'changes', 'mode']) {
        expect(data.containsKey(k), isFalse, reason: k);
      }
      expect(data.values.where((Object? v) => v == null), isEmpty);
    });

    test('drops null before / after inside changes', () {
      final e = ActivityBuilder.borrowerEdited(
        id: 'a',
        before: Borrower(
          id: 'b1',
          name: 'Meena',
          nameLower: 'meena',
          phoneE164: '+919845012890',
          createdBy: 'u',
          createdAt: _now,
          updatedAt: _now,
        ),
        after: Borrower(
          id: 'b1',
          name: 'Meena',
          nameLower: 'meena',
          phoneE164: '+919845012890',
          locality: 'Adyar',
          createdBy: 'u',
          createdAt: _now,
          updatedAt: _now,
        ),
        actor: _owner,
        now: _now,
      )!;
      final data = ActivityWriter.toFirestore(e);
      expect(data['changes'], <Map<String, Object?>>[
        <String, Object?>{'field': 'Locality', 'after': 'Adyar'},
      ]);
    });
  });

  group('writes', () {
    late FakeFirebaseFirestore db;
    late ActivityWriter writer;
    setUp(() {
      db = FakeFirebaseFirestore();
      writer = ActivityWriter(db);
    });

    Future<ActivityEvent> readBack(String id) async =>
        (await TypedRefs(db).activity('co-1').doc(id).get()).data()!;

    test(
      'addTo writes one doc in the batch, readable through the codec',
      () async {
        final b = db.batch();
        writer.addTo(b, 'co-1', _created());
        await b.commit();
        final back = await readBack('act-1');
        expect(back.type, ActivityType.loanCreated);
        expect(back.subjectLabel, 'Loan #07 · Anita Sharma');
        expect(back.occurredAt, _now);
        expect(back.recordedAt, isNotNull);
        expect(back.amount, makeContract().netDisbursed);
      },
    );

    test('asOp adds the same write', () async {
      final b = db.batch();
      writer.asOp('co-1', _created())(b);
      await b.commit();
      expect((await readBack('act-1')).actorName, 'Ravi');
    });

    test('addToTx writes inside a transaction', () async {
      await db.runTransaction<void>((Transaction tx) async {
        writer.addToTx(tx, 'co-1', _created());
      });
      expect((await readBack('act-1')).type, ActivityType.loanCreated);
    });
  });
}
