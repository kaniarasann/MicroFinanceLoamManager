import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/data/borrower_repository.dart';

import 'borrower_test_support.dart';

const ActivityActor _collector = ActivityActor(
  uid: 'uid-collector',
  name: 'Kumar',
  role: Role.collector,
  deviceId: 'dev-2',
);

BorrowerLocation loc({
  int accuracyM = 12,
  String by = kOwnerUid,
  String byName = 'Ravi',
  int minute = 0,
}) => BorrowerLocation(
  lat: 13.082712,
  lng: 80.270718,
  accuracyM: accuracyM,
  capturedAt: DateTime.utc(2023, 11, 7, 4, minute),
  capturedBy: by,
  capturedByName: byName,
);

void main() {
  late FakeFirebaseFirestore db;
  late BorrowerRepository repo;

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = BorrowerRepository(
      firestore: db,
      clock: FixedClock.ist(2023, 11, 7, 10),
    );
  });

  Future<Map<String, dynamic>> raw(String id) async =>
      (await db.doc('companies/$kCid/borrowers/$id').get()).data()!;

  Future<List<Map<String, dynamic>>> activity() async {
    final snap = await db.collection('companies/$kCid/activity').get();
    return <Map<String, dynamic>>[for (final d in snap.docs) d.data()];
  }

  Future<Borrower> seed({BorrowerLocation? location}) async {
    final b = borrowerDoc(
      'b1',
      'Anita Sharma',
      '+919845012890',
    ).copyWith(location: location);
    await TypedRefs(db).borrower(kCid, 'b1').set(b);
    return b;
  }

  Future<Borrower> read() async =>
      (await TypedRefs(db).borrower(kCid, 'b1').get()).data()!;

  List<dynamic> changesOf(Map<String, dynamic> event) =>
      event['changes'] as List<dynamic>;

  group('createBorrower with a location', () {
    test('stores the map with a Timestamp capturedAt', () async {
      final created = await repo.createBorrower(
        cid: kCid,
        name: 'Anita Sharma',
        phone: '9845012890',
        location: loc(),
        actor: kOwnerActor,
      );
      final m = await raw(created.id);
      final l = m['location'] as Map<String, dynamic>;
      expect(l['lat'], 13.082712);
      expect(l['lng'], 80.270718);
      expect(l['accuracyM'], 12);
      expect(l['capturedAt'], isA<Timestamp>());
      expect(l['capturedBy'], kOwnerUid);
      expect(l['capturedByName'], 'Ravi');
      expect(await activity(), hasLength(1));
    });

    test('no location: no location key', () async {
      final created = await repo.createBorrower(
        cid: kCid,
        name: 'Anita Sharma',
        phone: '9845012890',
        actor: kOwnerActor,
      );
      expect((await raw(created.id)).containsKey('location'), isFalse);
    });
  });

  group('updateBorrower location', () {
    test('adds a location: one borrowerEdited entry with Location', () async {
      final before = await seed();
      await repo.updateBorrower(
        cid: kCid,
        before: before,
        name: before.name,
        phone: before.phoneE164,
        location: loc(),
        actor: kOwnerActor,
      );
      expect((await read()).location, loc());
      final a = await activity();
      expect(a, hasLength(1));
      expect(a.single['type'], 'borrowerEdited');
      final change = changesOf(a.single).single as Map<String, dynamic>;
      expect(change['field'], 'Home location');
      expect(change['before'], 'none');
      expect(change['after'], 'set (±12 m)');
      // Raw coordinates never go into the feed.
      expect(a.single.toString(), isNot(contains('13.08')));
    });

    test('clearLocation deletes the key', () async {
      final before = await seed(location: loc());
      await repo.updateBorrower(
        cid: kCid,
        before: before,
        name: before.name,
        phone: before.phoneE164,
        clearLocation: true,
        actor: kOwnerActor,
      );
      expect((await raw('b1')).containsKey('location'), isFalse);
      final a = await activity();
      expect(a, hasLength(1));
      expect((changesOf(a.single).single as Map)['after'], 'removed');
    });

    test('omitted location keeps the stored one', () async {
      final before = await seed(location: loc());
      await repo.updateBorrower(
        cid: kCid,
        before: before,
        name: 'Anita S',
        phone: before.phoneE164,
        actor: kOwnerActor,
      );
      expect((await read()).location, loc());
      final fields = <Object?>[
        for (final c in changesOf((await activity()).single))
          (c as Map)['field'],
      ];
      expect(fields, <String>['Name']);
    });

    test('same location and fields: nothing written', () async {
      final before = await seed(location: loc());
      await repo.updateBorrower(
        cid: kCid,
        before: before,
        name: before.name,
        phone: before.phoneE164,
        location: loc(),
        actor: kOwnerActor,
      );
      expect(await activity(), isEmpty);
    });
  });

  group('setBorrowerLocation', () {
    test('set: exactly one borrowerLocationSet entry; only location and '
        'updatedAt change', () async {
      final before = await seed();
      final rawBefore = await raw('b1');
      final out = await repo.setBorrowerLocation(
        cid: kCid,
        borrower: before,
        location: loc(by: 'uid-collector', byName: 'Kumar'),
        actor: _collector,
      );
      expect(out, WriteOutcome.synced);
      final rawAfter = await raw('b1');
      final changedKeys = <String>{
        for (final k in <String>{...rawBefore.keys, ...rawAfter.keys})
          if (rawBefore[k].toString() != rawAfter[k].toString()) k,
      };
      expect(changedKeys, <String>{'location', 'updatedAt'});
      expect((rawAfter['location'] as Map)['capturedBy'], 'uid-collector');
      final a = await activity();
      expect(a, hasLength(1));
      expect(a.single['type'], 'borrowerLocationSet');
      expect(a.single['actorUid'], 'uid-collector');
      final change = changesOf(a.single).single as Map<String, dynamic>;
      expect(change['field'], 'Home location');
      expect(change['before'], 'none');
      expect(change['after'], 'set (±12 m)');
    });

    test('replace: one entry, set → updated', () async {
      final before = await seed(location: loc());
      await repo.setBorrowerLocation(
        cid: kCid,
        borrower: before,
        location: loc(accuracyM: 8, minute: 30),
        actor: kOwnerActor,
      );
      expect((await read()).location!.accuracyM, 8);
      final a = await activity();
      expect(a, hasLength(1));
      final change = changesOf(a.single).single as Map<String, dynamic>;
      expect(change['before'], 'set (±12 m)');
      expect(change['after'], 'updated (±8 m)');
    });

    test('clear: the key is deleted, one entry', () async {
      final before = await seed(location: loc());
      await repo.setBorrowerLocation(
        cid: kCid,
        borrower: before,
        location: null,
        actor: kOwnerActor,
      );
      expect((await raw('b1')).containsKey('location'), isFalse);
      expect(await activity(), hasLength(1));
    });

    test(
      'no-op (none → none, or the same location): nothing written',
      () async {
        final none = await seed();
        expect(
          await repo.setBorrowerLocation(
            cid: kCid,
            borrower: none,
            location: null,
            actor: kOwnerActor,
          ),
          WriteOutcome.synced,
        );
        final withLoc = await seed(location: loc());
        final updatedAt = (await raw('b1'))['updatedAt'];
        await repo.setBorrowerLocation(
          cid: kCid,
          borrower: withLoc,
          location: loc(),
          actor: kOwnerActor,
        );
        expect(await activity(), isEmpty);
        expect((await raw('b1'))['updatedAt'], updatedAt);
      },
    );
  });

  test('locationValue: the map with a Timestamp, or FieldValue.delete()', () {
    final v = BorrowerRepository.locationValue(loc()) as Map<String, Object?>;
    expect(v['capturedAt'], Timestamp.fromDate(loc().capturedAt));
    expect(v.keys.toSet(), <String>{
      'lat',
      'lng',
      'accuracyM',
      'capturedAt',
      'capturedBy',
      'capturedByName',
    });
    expect(BorrowerRepository.locationValue(null), FieldValue.delete());
  });
}
