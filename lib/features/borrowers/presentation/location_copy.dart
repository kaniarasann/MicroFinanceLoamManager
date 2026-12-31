import '../../../core/location/location_service.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/activity/activity_feed.dart'
    show activityTimeLabel, istDayOf;
import '../../../domain/models/models.dart';

/// User-facing copy for borrower location capture, the profile Location
/// row and Directions. Raw coordinates are never shown.
abstract final class LocationCopy {
  static const String fieldLabel = 'Location (optional)';
  static const String useCurrent = 'Use my current location';
  static const String capturing = 'Getting your location…';
  static const String tryAgain = 'Try again';
  static const String recapture = 'Recapture';
  static const String clear = 'Clear';
  static const String openSettings = 'Open settings';
  static const String openLocationSettings = 'Open location settings';
  static const String denied =
      "Location permission is needed to save the borrower's location.";
  static const String servicesOff = 'Turn on location to capture it.';
  static const String noPreciseFix = "Couldn't get a precise fix. Try again.";
  static const String timeout =
      "Couldn't get a GPS fix. Step outside and try again.";
  static const String setLocation = 'Set location';
  static const String updateLocation = 'Update location';
  static const String directions = 'Directions';
  static const String saved = 'Location saved';
  static const String saveFailed =
      "Couldn't save the location. Please try again.";
  static const String mapsUnavailable = "Couldn't open a maps app.";

  // Borrower places (profile card).
  static const String placesTitle = 'Places';
  static const String noPlaces = 'No places yet';
  static const String addPlaces = 'Add places';
  static const String edit = 'Edit';
  static const String copyAddress = 'Copy address';
  static const String addressCopied = 'Address copied';
  static const String primaryUsual = 'Primary · usually meet here';
  static const String noLocationYet = 'No location yet';

  /// "Location ±8 m · captured 30 Dec 2026" (IST day).
  static String placeGps(BorrowerLocation l) =>
      'Location ${l.accuracyLabel} · captured '
      '${formatCivilDate(istDayOf(l.capturedAt))}';

  /// "Location ±12 m".
  static String placeAccuracy(BorrowerLocation l) =>
      'Location ${l.accuracyLabel}';

  /// "Location captured · ±12 m".
  static String captured(BorrowerLocation l) =>
      'Location captured · ${l.accuracyLabel}';

  /// "Captured 2 Dec 2026, 14:05" (IST).
  static String capturedAt(DateTime instant) =>
      'Captured ${formatCivilDate(istDayOf(instant))}, '
      '${activityTimeLabel(instant)}';

  /// "Low accuracy (±150 m). Try again for a better fix."
  static String lowAccuracy(BorrowerLocation l) =>
      'Low accuracy (${l.accuracyLabel}). Try again for a better fix.';

  /// The message for a failed capture (null for a fix).
  static String? failure(LocationResult result) => switch (result) {
    LocationFix() => null,
    LocationDenied() || LocationDeniedForever() => denied,
    LocationServicesOff() => servicesOff,
    LocationNoPreciseFix() => noPreciseFix,
    LocationTimeout() => timeout,
  };
}
