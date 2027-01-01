import 'package:freezed_annotation/freezed_annotation.dart';

import 'borrower_location.dart';
import 'borrower_phone.dart';
import 'borrower_place.dart';

part 'borrower.freezed.dart';
part 'borrower.g.dart';

/// `companies/{cid}/borrowers/{borrowerId}`.
///
/// Exposure, lifetime lent and collected are derived, never stored.
@freezed
abstract class Borrower with _$Borrower {
  const factory Borrower({
    @JsonKey(includeToJson: false) required String id,
    required String name,
    required String nameLower,
    required String phoneE164,
    String? locality,
    String? notes,
    @Default(false) bool archived,

    /// Optional (Sprint 10). Older docs read as null; when null the key is
    /// omitted from the written doc rather than stored as null, so
    /// `schemaVersion` stays 1.
    @JsonKey(includeIfNull: false) BorrowerLocation? location,

    /// Borrower places (2026-12-30): [location] above is Home's GPS. Office
    /// has an address and/or GPS, Other an address. All optional and
    /// omitted when absent; the primary is computed by `primaryPlaceOf`.
    @JsonKey(includeIfNull: false) String? officeAddress,
    @JsonKey(includeIfNull: false) BorrowerLocation? officeLocation,
    @JsonKey(includeIfNull: false) String? otherAddress,
    @JsonKey(includeIfNull: false) PlaceKind? primaryPlace,

    /// Up to 3 extra numbers (extra phones, 2026-12-15). Older docs read as
    /// null; the repository normalises an empty list to null, and null is
    /// omitted from the written doc, so `schemaVersion` stays 1.
    @JsonKey(includeIfNull: false) List<BorrowerPhone>? otherPhones,
    required String createdBy,
    required DateTime createdAt,
    required DateTime updatedAt,
    @Default(1) int schemaVersion,
  }) = _Borrower;

  factory Borrower.fromJson(Map<String, dynamic> json) =>
      _$BorrowerFromJson(json);
}
