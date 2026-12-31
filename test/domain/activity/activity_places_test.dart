import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
import 'package:nordic_ledger/domain/models/models.dart';

const ActivityActor collector = ActivityActor(
  uid: 'uid-col',
  name: 'Suresh',
  role: Role.collector,
  deviceId: 'dev-2',
);
final DateTime now = DateTime.utc(2026, 12, 31, 3);

BorrowerLocation _loc(int accuracyM, {double lat = 12.971599}) =>
    BorrowerLocation(
      lat: lat,
      lng: 77.594566,
      accuracyM: accuracyM,
      capturedAt: now,
      capturedBy: 'uid-col',
      capturedByName: 'Suresh',
    );

Borrower _b({
  String name = 'Ravi Kumar',
  String? notes,
  BorrowerLocation? location,
  String? officeAddress,
  BorrowerLocation? officeLocation,
  String? otherAddress,
  PlaceKind? primaryPlace,
  String? locality,
  List<BorrowerPhone>? otherPhones,
  String phone = '+919845012890',
}) => Borrower(
  id: 'b1',
  name: name,
  nameLower: name.toLowerCase(),
  phoneE164: phone,
  notes: notes,
  locality: locality,
  location: location,
  officeAddress: officeAddress,
  officeLocation: officeLocation,
  otherAddress: otherAddress,
  primaryPlace: primaryPlace,
  otherPhones: otherPhones,
  createdBy: 'uid-owner',
  createdAt: now,
  updatedAt: now,
);

void main() {
  test('borrowerDiff place rows come after Notes, in order', () {
    final changes = borrowerDiff(
      _b(),
      _b(
        notes: 'Stall',
        officeAddress: '12 Market Road',
        officeLocation: _loc(8),
        location: _loc(12),
        otherAddress: 'Weekly market',
        primaryPlace: PlaceKind.office,
      ),
    );
    expect(changes.map((ActivityChange c) => c.field), <String>[
      'Notes',
      'Office address',
      'Office location',
      'Home location',
      'Other place',
      'Primary place',
    ]);
    final byField = <String, ActivityChange>{
      for (final c in changes) c.field: c,
    };
    expect(byField['Office location']!.after, 'set (±8 m)');
    expect(byField['Office address']!.after, '12 Market Road');
    expect(byField['Primary place']!.before, 'None');
    expect(byField['Primary place']!.after, 'Office');
  });

  test('a full edit stays within 12 change rows', () {
    final before = _b(
      name: 'Ravi',
      notes: 'a',
      locality: 'x',
      location: _loc(12),
      officeAddress: 'A',
      officeLocation: _loc(9),
      otherAddress: 'M',
      primaryPlace: PlaceKind.home,
    );
    final after = _b(
      name: 'Ravi Kumar',
      phone: '+919845012891',
      notes: 'b',
      locality: 'y',
      location: _loc(5, lat: 12.9),
      officeAddress: 'B',
      officeLocation: _loc(4, lat: 12.8),
      otherAddress: 'N',
      primaryPlace: PlaceKind.other,
      otherPhones: const <BorrowerPhone>[BorrowerPhone(e164: '+919845012899')],
    );
    final changes = borrowerDiff(before, after);
    expect(changes.length, 10);
    expect(changes.length, lessThanOrEqualTo(12));
  });

  test('no place change text contains coordinates', () {
    final changes = borrowerDiff(
      _b(),
      _b(location: _loc(12), officeLocation: _loc(8)),
    );
    for (final c in changes) {
      expect('${c.before} ${c.after}', isNot(contains('12.97')));
      expect('${c.before} ${c.after}', isNot(contains('77.59')));
    }
  });

  test('office capture: field and summaries', () {
    final saved = ActivityBuilder.borrowerLocationSet(
      id: 'a1',
      borrower: _b(),
      location: _loc(8),
      place: PlaceKind.office,
      actor: collector,
      now: now,
    )!;
    expect(saved.changes!.single.field, 'Office location');
    expect(activitySummary(saved), 'Saved the office location of Ravi Kumar');
    final updated = ActivityBuilder.borrowerLocationSet(
      id: 'a2',
      borrower: _b(officeLocation: _loc(8)),
      location: _loc(4, lat: 12.5),
      place: PlaceKind.office,
      actor: collector,
      now: now,
    )!;
    expect(
      activitySummary(updated),
      'Updated the office location of Ravi Kumar',
    );
    // The office capture compares against the office point, not home's.
    expect(
      ActivityBuilder.borrowerLocationSet(
        id: 'a3',
        borrower: _b(location: _loc(8), officeLocation: _loc(8)),
        location: _loc(8),
        place: PlaceKind.office,
        actor: collector,
        now: now,
      ),
      isNull,
    );
  });

  test('a legacy entry with field Location keeps its old summary', () {
    final e = ActivityBuilder.borrowerLocationSet(
      id: 'a4',
      borrower: _b(),
      location: _loc(8),
      actor: collector,
      now: now,
    )!;
    final legacy = e.copyWith(
      changes: const <ActivityChange>[
        ActivityChange(field: 'Location', before: 'none', after: 'set (±8 m)'),
      ],
    );
    expect(activitySummary(legacy), 'Saved the location of Ravi Kumar');
  });
}
