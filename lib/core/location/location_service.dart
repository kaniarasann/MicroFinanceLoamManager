import 'dart:async';
import 'dart:developer' as developer;

import 'package:geolocator/geolocator.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'location_service.g.dart';

/// The outcome of one GPS capture (Section 2 addendum 2026-12-02, §2).
sealed class LocationResult {
  const LocationResult();
}

/// A GPS fix. Coordinates in degrees, [accuracyM] in metres (raw; the
/// domain rounds both when it builds a `BorrowerLocation`).
final class LocationFix extends LocationResult {
  const LocationFix({
    required this.lat,
    required this.lng,
    required this.accuracyM,
  });

  final double lat;
  final double lng;
  final double accuracyM;

  @override
  bool operator ==(Object other) =>
      other is LocationFix &&
      other.lat == lat &&
      other.lng == lng &&
      other.accuracyM == accuracyM;

  @override
  int get hashCode => Object.hash(lat, lng, accuracyM);

  @override
  String toString() => 'LocationFix($lat, $lng, ±$accuracyM m)';
}

/// The user declined the permission (they can be asked again).
final class LocationDenied extends LocationResult {
  const LocationDenied();
}

/// The permission is permanently denied: only app settings can change it.
final class LocationDeniedForever extends LocationResult {
  const LocationDeniedForever();
}

/// Device location (GPS) is switched off.
final class LocationServicesOff extends LocationResult {
  const LocationServicesOff();
}

/// Device location is on but no precise fix came back: typically the user
/// tapped "No thanks" on Google Play services' "Location Accuracy" dialog
/// and the GPS-only retry failed too. Never shown as "turn on location".
final class LocationNoPreciseFix extends LocationResult {
  const LocationNoPreciseFix();
}

/// No fix within [LocationService.timeLimit] (or the platform failed).
final class LocationTimeout extends LocationResult {
  const LocationTimeout();
}

/// One-shot, while-in-use GPS capture. Works with no internet. Never
/// throws: every failure is a [LocationResult].
abstract interface class LocationService {
  /// How long a capture may wait for a fix.
  static const Duration timeLimit = Duration(seconds: 45);

  /// Asks for the permission when needed, then waits for one fix.
  Future<LocationResult> currentLocation();

  /// Opens this app's system settings page (permanently denied).
  Future<bool> openAppSettings();

  /// Opens the system location settings (services off).
  Future<bool> openLocationSettings();
}

/// [LocationService] over geolocator. The platform is injectable for
/// tests.
class GeolocatorLocationService implements LocationService {
  GeolocatorLocationService({
    GeolocatorPlatform? platform,
    this.timeLimit = LocationService.timeLimit,
    this.grace = const Duration(seconds: 5),
  }) : _platform = platform;

  final GeolocatorPlatform? _platform;

  /// The fix time limit handed to the platform.
  final Duration timeLimit;

  /// Extra time the Dart side waits beyond [timeLimit] before giving up,
  /// in case the platform never reports its own timeout.
  final Duration grace;

  GeolocatorPlatform get _p => _platform ?? GeolocatorPlatform.instance;

  @override
  Future<LocationResult> currentLocation() async {
    try {
      if (!await _p.isLocationServiceEnabled()) {
        return const LocationServicesOff();
      }
      var permission = await _p.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await _p.requestPermission();
      }
      switch (permission) {
        case LocationPermission.deniedForever:
          return const LocationDeniedForever();
        case LocationPermission.denied:
        case LocationPermission.unableToDetermine:
          return const LocationDenied();
        case LocationPermission.whileInUse:
        case LocationPermission.always:
          break;
      }
      Position position;
      try {
        position = await _position(forceLocationManager: false);
      } on LocationServiceDisabledException {
        // The fused provider reports "disabled" both when location is off
        // and when the user declines the Play services "Location Accuracy"
        // dialog ("No thanks"). Only the first is really "off".
        if (!await _p.isLocationServiceEnabled()) {
          return const LocationServicesOff();
        }
        try {
          position = await _position(forceLocationManager: true);
        } on TimeoutException {
          return const LocationTimeout();
        } on Object catch (e) {
          developer.log('GPS-only retry failed', name: 'location', error: e);
          return const LocationNoPreciseFix();
        }
      }
      return LocationFix(
        lat: position.latitude,
        lng: position.longitude,
        accuracyM: position.accuracy,
      );
    } on TimeoutException {
      return const LocationTimeout();
    } on LocationServiceDisabledException {
      return const LocationServicesOff();
    } on PermissionDeniedException {
      return const LocationDenied();
    } on PermissionRequestInProgressException {
      return const LocationDenied();
    } on Object catch (e) {
      developer.log('Location capture failed', name: 'location', error: e);
      return const LocationTimeout();
    }
  }

  /// One fix. [forceLocationManager] bypasses the fused provider (and so
  /// the Play services accuracy dialog) for a plain GPS-only fix.
  Future<Position> _position({required bool forceLocationManager}) => _p
      .getCurrentPosition(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: timeLimit,
          forceLocationManager: forceLocationManager,
        ),
      )
      .timeout(timeLimit + grace);

  @override
  Future<bool> openAppSettings() => _safe(_p.openAppSettings);

  @override
  Future<bool> openLocationSettings() => _safe(_p.openLocationSettings);

  static Future<bool> _safe(Future<bool> Function() open) async {
    try {
      return await open();
    } on Object catch (e) {
      developer.log('Opening settings failed', name: 'location', error: e);
      return false;
    }
  }
}

/// App-wide [LocationService]. Widget tests override it with a fake.
@Riverpod(keepAlive: true)
LocationService locationService(Ref ref) => GeolocatorLocationService();
