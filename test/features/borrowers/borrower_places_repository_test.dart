import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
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

BorrowerLocation loc({int accuracyM = 12, String by = kOwnerUid}) =>
    BorrowerLocation(
      lat: 13.082712,
      lng: 80.270718,
      accuracyM: accuracyM,
      capturedAt: DateTime.utc(2023, 11, 7, 4),
      capturedBy: by,
      capturedByName: 'Ravi',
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

  Future<Borrower> seed(Borrower Function(Borrower) edit) async {
    final b = edit(borrowerDoc('b1', 'Anita Sharma', '+919845012890'));
    await TypedRefs(db).borrower(kCid, 'b1').set(b);
    return b;
  }

  Future<WriteOutcome> update(Borrower before, {PlacesEdit? places}) =>
      repo.updateBorrower(
        cid: kCid,
        before: before,
        name: 'Anita S',
        phone: before.phoneE164,
        places: places,
        actor: kOwnerActor,
      );

  test(
    'create with office and other writes the fields and primaryPlace',
    () async {
      final created = await repo.createBorrower(
        cid: kCid,
        name: 'Anita Sharma',
        phone: '9845012890',
        places: PlacesEdit(
          officeAddress: '  12 Market Road ',
          officeLocation: loc(accuracyM: 8),
          otherAddress: 'Weekly market',
          primaryPlace: PlaceKind.office,
        ),
        actor: kOwnerActor,
      );
      final m = await raw(created.id);
      expect(m['officeAddress'], '12 Market Road');
      expect((m['officeLocation'] as Map)['capturedAt'], isA<Timestamp>());
      expect((m['officeLocation'] as Map)['accuracyM'], 8);
      expect(m['otherAddress'], 'Weekly market');
      expect(m['primaryPlace'], 'office');
      final b = (await TypedRefs(db).borrower(kCid, created.id).get()).data()!;
      expect(b.officeLocation, loc(accuracyM: 8));
    },
  );

  test('legacy edit leaves places alone', () async {
    final before = await seed((b) => b.copyWith(location: loc()));
    await update(before);
    final m = await raw('b1');
    expect(m['name'], 'Anita S');
    for (final k in <String>[
      'officeAddress',
      'officeLocation',
      'otherAddress',
      'primaryPlace',
    ]) {
      expect(m.containsKey(k), isFalse, reason: k);
    }
    expect(m.containsKey('location'), isTrue);
  });

  test('places edit writes changed fields and the primary', () async {
    final before = await seed((b) => b.copyWith(location: loc()));
    await update(
      before,
      places: const PlacesEdit(
        otherAddress: 'Weekly market',
        primaryPlace: PlaceKind.other,
      ),
    );
    final m = await raw('b1');
    expect(m['otherAddress'], 'Weekly market');
    expect(m['primaryPlace'], 'other');
    expect(m.containsKey('officeAddress'), isFalse);
    final fields = <String>[
      for (final c in (await activity()).single['changes'] as List<dynamic>)
        (c as Map<String, dynamic>)['field'] as String,
    ];
    expect(fields, <String>['Name', 'Other place', 'Primary place']);
  });

  test('clearing every place deletes primaryPlace', () async {
    final before = await seed(
      (b) => b.copyWith(
        officeAddress: 'A',
        otherAddress: 'M',
        primaryPlace: PlaceKind.office,
      ),
    );
    await update(before, places: const PlacesEdit());
    final m = await raw('b1');
    expect(m.containsKey('officeAddress'), isFalse);
    expect(m.containsKey('otherAddress'), isFalse);
    expect(m.containsKey('primaryPlace'), isFalse);
  });

  test('blank address saves as absent', () async {
    final before = await seed((b) => b.copyWith(otherAddress: 'M'));
    await update(before, places: const PlacesEdit(otherAddress: '   '));
    expect((await raw('b1')).containsKey('otherAddress'), isFalse);
  });

  test('address over 200 throws ValidationFailure', () async {
    final before = await seed((b) => b);
    expect(
      () => update(before, places: PlacesEdit(officeAddress: 'a' * 201)),
      throwsA(isA<ValidationFailure>()),
    );
    expect(
      () => repo.createBorrower(
        cid: kCid,
        name: 'Anita Sharma',
        phone: '9845012890',
        places: PlacesEdit(otherAddress: 'a' * 201),
        actor: kOwnerActor,
      ),
      throwsA(isA<ValidationFailure>()),
    );
  });

  test(
    'member capture of office writes only officeLocation and updatedAt',
    () async {
      final before = await seed((b) => b.copyWith(location: loc()));
      final beforeMap = await raw('b1');
      await repo.setBorrowerLocation(
        cid: kCid,
        borrower: before,
        location: loc(accuracyM: 6, by: 'uid-collector'),
        place: PlaceKind.office,
        actor: _collector,
      );
      final m = await raw('b1');
      final changed = <String>{
        for (final k in <String>{...beforeMap.keys, ...m.keys})
          if ('${beforeMap[k]}' != '${m[k]}') k,
      };
      expect(changed, <String>{'officeLocation', 'updatedAt'});
      expect(m['location'], beforeMap['location']);
      final e = (await activity()).single;
      expect(
        ((e['changes'] as List<dynamic>).single as Map)['field'],
        'Office location',
      );
    },
  );

  test('unchanged capture writes nothing', () async {
    final before = await seed((b) => b.copyWith(officeLocation: loc()));
    await repo.setBorrowerLocation(
      cid: kCid,
      borrower: before,
      location: loc(),
      place: PlaceKind.office,
      actor: _collector,
    );
    expect(await activity(), isEmpty);
  });
}
