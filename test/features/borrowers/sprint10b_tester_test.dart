// Tester (Sprint 10b): gaps not covered by the team's tests.
// - An owner form edit after a Firestore round trip keeps a location that a
//   collector captured: no Location change, the collector stays capturedBy
//   (the deployed rule's `l == prev` / capturedBy == caller shape).
// - Location activity entries never carry raw coordinates (feed text or
//   stored JSON).
import 'dart:convert';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/data/borrower_repository.dart';

import 'borrower_test_support.dart';

BorrowerLocation _collectorLoc({int accuracyM = 12}) => BorrowerLocation(
  lat: 13.082712,
  lng: 80.270718,
  accuracyM: accuracyM,
  capturedAt: DateTime.utc(2023, 11, 7, 4, 30),
  capturedBy: 'uid-collector',
  capturedByName: 'Kumar',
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

  Future<Borrower> read() async =>
      (await TypedRefs(db).borrower(kCid, 'b1').get()).data()!;

  test('owner form edit after a round trip keeps the collector location '
      '(the form passes the loaded location back)', () async {
    await TypedRefs(db)
        .borrower(kCid, 'b1')
        .set(
          borrowerDoc(
            'b1',
            'Anita Sharma',
            '+919845012890',
          ).copyWith(location: _collectorLoc()),
        );
    // What the edit form loads, then hands back as `location: _location`.
    final loaded = await read();
    expect(loaded.location, isNotNull);
    await repo.updateBorrower(
      cid: kCid,
      before: loaded,
      name: 'Anita S',
      phone: loaded.phoneE164,
      location: loaded.location,
      clearLocation: loaded.location == null,
      actor: kOwnerActor,
    );
    final after = await read();
    expect(after.name, 'Anita S');
    expect(after.location?.capturedBy, 'uid-collector');
    expect(after.location?.accuracyM, 12);
    final acts = await db.collection('companies/$kCid/activity').get();
    final fields = <Object?>[
      for (final c in acts.docs.single.data()['changes'] as List<dynamic>)
        (c as Map)['field'],
    ];
    expect(fields, <String>['Name']);
  });

  test('location activity entries never contain raw coordinates', () {
    final b = borrowerDoc('b1', 'Anita Sharma', '+919845012890');
    final withLoc = b.copyWith(location: _collectorLoc());
    final events = <ActivityEvent>[
      ActivityBuilder.borrowerLocationSet(
        id: 'e1',
        borrower: b,
        location: _collectorLoc(),
        actor: kOwnerActor,
        now: DateTime.utc(2023, 11, 7, 5),
      )!,
      ActivityBuilder.borrowerLocationSet(
        id: 'e2',
        borrower: withLoc,
        location: _collectorLoc(accuracyM: 150),
        actor: kOwnerActor,
        now: DateTime.utc(2023, 11, 7, 5),
      )!,
      ActivityBuilder.borrowerLocationSet(
        id: 'e3',
        borrower: withLoc,
        location: null,
        actor: kOwnerActor,
        now: DateTime.utc(2023, 11, 7, 5),
      )!,
      ActivityBuilder.borrowerEdited(
        id: 'e4',
        before: b,
        after: withLoc,
        actor: kOwnerActor,
        now: DateTime.utc(2023, 11, 7, 5),
      )!,
    ];
    for (final e in events) {
      final text = '${activitySummary(e)} ${jsonEncode(e.toJson())}';
      expect(text, isNot(contains('13.08')), reason: e.id);
      expect(text, isNot(contains('80.27')), reason: e.id);
    }
    expect(events[0].changes!.single.before, 'none');
    expect(events[0].changes!.single.after, 'set (±12 m)');
    expect(events[1].changes!.single.after, 'updated (±150 m)');
    expect(events[2].changes!.single.after, 'removed');
    expect(events[3].changes!.single.field, 'Home location');
  });
}
