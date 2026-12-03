import 'package:freezed_annotation/freezed_annotation.dart';

part 'borrower_location.freezed.dart';
part 'borrower_location.g.dart';

/// Where a borrower can be found (Section 2 addendum 2026-12-02, §2).
///
/// Stored as the optional `location` map on a borrower. Coordinates are not
/// money, so `double` is allowed; they are rounded to 6 dp (≈ 0.11 m) at
/// capture with [BorrowerLocation.captured]. Raw coordinates never go into
/// activity text; use [BorrowerLocation.accuracyLabel].
@freezed
abstract class BorrowerLocation with _$BorrowerLocation {
  const factory BorrowerLocation({
    required double lat,
    required double lng,

    /// Horizontal accuracy in whole metres.
    required int accuracyM,

    /// Client time of the fix (UTC).
    required DateTime capturedAt,
    required String capturedBy,
    required String capturedByName,
  }) = _BorrowerLocation;

  const BorrowerLocation._();

  /// A location from a raw GPS fix: coordinates rounded to
  /// [coordinateDecimals] dp, accuracy rounded up to whole metres (never
  /// negative).
  factory BorrowerLocation.captured({
    required double lat,
    required double lng,
    required double accuracyM,
    required DateTime capturedAt,
    required String capturedBy,
    required String capturedByName,
  }) => BorrowerLocation(
    lat: roundCoordinate(lat),
    lng: roundCoordinate(lng),
    accuracyM: accuracyM <= 0 ? 0 : accuracyM.ceil(),
    capturedAt: capturedAt,
    capturedBy: capturedBy,
    capturedByName: capturedByName,
  );

  factory BorrowerLocation.fromJson(Map<String, dynamic> json) =>
      _$BorrowerLocationFromJson(json);

  /// Decimal places kept on `lat` / `lng`.
  static const int coordinateDecimals = 6;

  /// A fix less accurate than this (metres) is flagged in the UI.
  static const int poorAccuracyThresholdM = 100;

  /// [value] rounded to [coordinateDecimals] dp.
  static double roundCoordinate(double value) =>
      (value * 1000000).round() / 1000000;

  /// Whether the fix is worse than [poorAccuracyThresholdM].
  bool get isPoorAccuracy => accuracyM > poorAccuracyThresholdM;

  /// `±12 m`.
  String get accuracyLabel => '±$accuracyM m';
}
