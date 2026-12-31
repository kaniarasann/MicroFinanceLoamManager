import 'package:freezed_annotation/freezed_annotation.dart';

import 'borrower.dart';
import 'borrower_location.dart';

/// The fixed kinds of borrower place (borrower places design,
/// 2026-12-30). At most one of each. Serialized lowercase in
/// `Borrower.primaryPlace`.
enum PlaceKind {
  @JsonValue('office')
  office,
  @JsonValue('home')
  home,
  @JsonValue('other')
  other;

  /// Display name: `Office`, `Home`, `Other place`.
  String get label => switch (this) {
    PlaceKind.office => 'Office',
    PlaceKind.home => 'Home',
    PlaceKind.other => 'Other place',
  };
}

/// One existing place of a borrower, as the UI shows it. A projection of
/// the borrower doc ([placesOf]); never stored.
@immutable
class Place {
  const Place({
    required this.kind,
    this.address,
    this.location,
    this.isPrimary = false,
  });

  final PlaceKind kind;

  /// Trimmed, non-empty address (office and other only).
  final String? address;

  /// GPS point (home and office only).
  final BorrowerLocation? location;

  final bool isPrimary;

  @override
  bool operator ==(Object other) =>
      other is Place &&
      other.kind == kind &&
      other.address == address &&
      other.location == location &&
      other.isPrimary == isPrimary;

  @override
  int get hashCode => Object.hash(kind, address, location, isPrimary);

  @override
  String toString() =>
      'Place($kind, address: $address, location: $location, '
      'primary: $isPrimary)';
}

/// Fallback order for a missing or stale primary.
const List<PlaceKind> _fallbackOrder = <PlaceKind>[
  PlaceKind.home,
  PlaceKind.office,
  PlaceKind.other,
];

/// Display order of the non-primary places.
const List<PlaceKind> _displayOrder = <PlaceKind>[
  PlaceKind.office,
  PlaceKind.home,
  PlaceKind.other,
];

String? _clean(String? s) {
  final t = s?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

/// The address of [kind] on [b] (trimmed, null when blank / none).
String? placeAddress(Borrower b, PlaceKind kind) => switch (kind) {
  PlaceKind.office => _clean(b.officeAddress),
  PlaceKind.home => null,
  PlaceKind.other => _clean(b.otherAddress),
};

/// The GPS point of [kind] on [b] (home is the legacy `location`).
BorrowerLocation? placeLocation(Borrower b, PlaceKind kind) => switch (kind) {
  PlaceKind.office => b.officeLocation,
  PlaceKind.home => b.location,
  PlaceKind.other => null,
};

/// Whether [b] has [kind]: office = an address or GPS, home = GPS, other
/// = an address.
bool placeExists(Borrower b, PlaceKind kind) =>
    placeAddress(b, kind) != null || placeLocation(b, kind) != null;

/// The first of [existing] in the order home, office, other; null when
/// empty.
PlaceKind? fallbackPrimary(Set<PlaceKind> existing) {
  for (final k in _fallbackOrder) {
    if (existing.contains(k)) return k;
  }
  return null;
}

/// The primary place: the stored one when it exists, else the fallback
/// (home, office, other), else null.
PlaceKind? primaryPlaceOf(Borrower b) {
  final stored = b.primaryPlace;
  if (stored != null && placeExists(b, stored)) return stored;
  return fallbackPrimary(<PlaceKind>{
    for (final k in PlaceKind.values)
      if (placeExists(b, k)) k,
  });
}

/// The existing places of [b]: the primary first, then the rest in the
/// order office, home, other.
List<Place> placesOf(Borrower b) {
  final primary = primaryPlaceOf(b);
  Place place(PlaceKind k) => Place(
    kind: k,
    address: placeAddress(b, k),
    location: placeLocation(b, k),
    isPrimary: k == primary,
  );
  return <Place>[
    if (primary != null) place(primary),
    for (final k in _displayOrder)
      if (k != primary && placeExists(b, k)) place(k),
  ];
}

/// Where the profile's Directions goes: the primary place's GPS, else
/// Home's, else Office's; null when no place has GPS.
BorrowerLocation? directionsTarget(Borrower b) {
  final primary = primaryPlaceOf(b);
  if (primary != null) {
    final loc = placeLocation(b, primary);
    if (loc != null) return loc;
  }
  return b.location ?? b.officeLocation;
}

/// The office / other / primary values the borrower form saves. Home's
/// GPS travels separately as the borrower's `location`. Passed to
/// create / update as the **full new values** (null = absent); passing no
/// [PlacesEdit] at all keeps the stored places.
@immutable
class PlacesEdit {
  const PlacesEdit({
    this.officeAddress,
    this.officeLocation,
    this.otherAddress,
    this.primaryPlace,
  });

  final String? officeAddress;
  final BorrowerLocation? officeLocation;
  final String? otherAddress;
  final PlaceKind? primaryPlace;
}
