import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/validation/borrower_validators.dart';
import 'package:nordic_ledger/domain/models/models.dart';

BorrowerLocation _loc(double lat, {int accuracy = 8}) => BorrowerLocation(
  lat: lat,
  lng: 77.5946,
  accuracyM: accuracy,
  capturedAt: DateTime.utc(2026, 12, 30, 5),
  capturedBy: 'u1',
  capturedByName: 'Kani',
);

Borrower _b({
  BorrowerLocation? location,
  String? officeAddress,
  BorrowerLocation? officeLocation,
  String? otherAddress,
  PlaceKind? primaryPlace,
}) => Borrower(
  id: 'b1',
  name: 'Ravi Kumar',
  nameLower: 'ravi kumar',
  phoneE164: '+919900112233',
  location: location,
  officeAddress: officeAddress,
  officeLocation: officeLocation,
  otherAddress: otherAddress,
  primaryPlace: primaryPlace,
  createdBy: 'u1',
  createdAt: DateTime.utc(2026, 12),
  updatedAt: DateTime.utc(2026, 12),
);

void main() {
  final home = _loc(12.1);
  final office = _loc(12.2);

  test('legacy borrower with only location: home is primary', () {
    final b = _b(location: home);
    expect(primaryPlaceOf(b), PlaceKind.home);
    expect(placesOf(b), <Place>[
      Place(kind: PlaceKind.home, location: home, isPrimary: true),
    ]);
  });

  test('stored primary wins when it exists', () {
    final b = _b(
      location: home,
      officeAddress: '12 Market Road',
      primaryPlace: PlaceKind.office,
    );
    expect(primaryPlaceOf(b), PlaceKind.office);
    final places = placesOf(b);
    expect(places.map((Place p) => p.kind), <PlaceKind>[
      PlaceKind.office,
      PlaceKind.home,
    ]);
    expect(places.first.isPrimary, isTrue);
    expect(places.last.isPrimary, isFalse);
  });

  test('others follow the primary in the order office, home, other', () {
    final b = _b(
      location: home,
      officeAddress: 'A',
      otherAddress: 'Market',
      primaryPlace: PlaceKind.other,
    );
    expect(placesOf(b).map((Place p) => p.kind), <PlaceKind>[
      PlaceKind.other,
      PlaceKind.office,
      PlaceKind.home,
    ]);
  });

  test('stale primary falls back home, office, other', () {
    expect(
      primaryPlaceOf(_b(otherAddress: 'Market', primaryPlace: PlaceKind.home)),
      PlaceKind.other,
    );
    expect(
      primaryPlaceOf(
        _b(
          officeLocation: office,
          otherAddress: 'Market',
          primaryPlace: PlaceKind.home,
        ),
      ),
      PlaceKind.office,
    );
    expect(
      fallbackPrimary(<PlaceKind>{
        PlaceKind.other,
        PlaceKind.office,
        PlaceKind.home,
      }),
      PlaceKind.home,
    );
    expect(fallbackPrimary(<PlaceKind>{}), isNull);
  });

  test('office exists with address only or GPS only', () {
    expect(placeExists(_b(officeAddress: 'A'), PlaceKind.office), isTrue);
    expect(placeExists(_b(officeLocation: office), PlaceKind.office), isTrue);
    expect(placeExists(_b(), PlaceKind.office), isFalse);
    expect(placeExists(_b(location: home), PlaceKind.home), isTrue);
    expect(placeExists(_b(otherAddress: 'M'), PlaceKind.other), isTrue);
  });

  test('no places: primary null, list empty, directionsTarget null', () {
    final b = _b();
    expect(primaryPlaceOf(b), isNull);
    expect(placesOf(b), isEmpty);
    expect(directionsTarget(b), isNull);
  });

  test('directionsTarget skips a primary without GPS', () {
    expect(
      directionsTarget(
        _b(location: home, officeAddress: 'A', primaryPlace: PlaceKind.office),
      ),
      home,
    );
    expect(
      directionsTarget(
        _b(
          location: home,
          officeLocation: office,
          primaryPlace: PlaceKind.office,
        ),
      ),
      office,
    );
    expect(directionsTarget(_b(officeLocation: office)), office);
    expect(directionsTarget(_b(otherAddress: 'M')), isNull);
  });

  test('whitespace address is not a place', () {
    final b = _b(otherAddress: '  ', officeAddress: ' ');
    expect(placesOf(b), isEmpty);
    expect(primaryPlaceOf(b), isNull);
  });

  test('labels', () {
    expect(PlaceKind.office.label, 'Office');
    expect(PlaceKind.home.label, 'Home');
    expect(PlaceKind.other.label, 'Other place');
  });

  test('json round trip omits absent fields', () {
    final legacy = _b(location: home).toJson();
    for (final k in <String>[
      'officeAddress',
      'officeLocation',
      'otherAddress',
      'primaryPlace',
    ]) {
      expect(legacy.containsKey(k), isFalse, reason: k);
    }
    final full = _b(
      officeAddress: 'A',
      officeLocation: office,
      otherAddress: 'M',
      primaryPlace: PlaceKind.office,
    );
    final json = full.toJson();
    expect(json['primaryPlace'], 'office');
    final back = Borrower.fromJson(<String, dynamic>{
      ...json,
      'id': 'b1',
      'officeLocation': office.toJson(),
    });
    expect(back.primaryPlace, PlaceKind.office);
    expect(back.officeLocation, office);
    expect(back.otherAddress, 'M');
  });

  test('address validator', () {
    expect(BorrowerValidators.address('a' * 200), isNull);
    expect(BorrowerValidators.address('a' * 201), isNotNull);
    expect(BorrowerValidators.address('   '), isNull);
    expect(BorrowerValidators.address(null), isNull);
  });
}
