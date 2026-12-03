import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:nordic_ledger/core/location/location_service.dart';

/// Scriptable geolocator platform.
class _FakePlatform extends GeolocatorPlatform {
  bool servicesOn = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission? afterRequest;
  Object? positionError;
  bool hang = false;
  Object? settingsError;
  int requests = 0;
  LocationSettings? lastSettings;

  @override
  Future<bool> isLocationServiceEnabled() async => servicesOn;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return afterRequest ?? permission;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    lastSettings = locationSettings;
    if (hang) return Completer<Position>().future;
    final e = positionError;
    if (e != null) throw e;
    return Position(
      latitude: 13.0827,
      longitude: 80.2707,
      timestamp: DateTime.utc(2026, 12, 2),
      accuracy: 12.4,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }

  @override
  Future<bool> openAppSettings() async {
    final e = settingsError;
    if (e != null) throw e;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    final e = settingsError;
    if (e != null) throw e;
    return true;
  }
}

void main() {
  late _FakePlatform platform;
  late GeolocatorLocationService service;

  setUp(() {
    platform = _FakePlatform();
    service = GeolocatorLocationService(platform: platform);
  });

  group('GeolocatorLocationService.currentLocation', () {
    test('fix: high accuracy, 45 s time limit', () async {
      final r = await service.currentLocation();
      expect(r, const LocationFix(lat: 13.0827, lng: 80.2707, accuracyM: 12.4));
      final s = platform.lastSettings!;
      expect(s, isA<AndroidSettings>());
      expect(s.accuracy, LocationAccuracy.high);
      expect(s.timeLimit, const Duration(seconds: 45));
      expect(LocationService.timeLimit, const Duration(seconds: 45));
      expect(r.toString(), contains('±12.4 m'));
      expect(r.hashCode, isA<int>());
    });

    test('services off: no permission prompt', () async {
      platform.servicesOn = false;
      expect(await service.currentLocation(), isA<LocationServicesOff>());
      expect(platform.requests, 0);
    });

    test('denied asks once; still denied → denied', () async {
      platform.permission = LocationPermission.denied;
      expect(await service.currentLocation(), isA<LocationDenied>());
      expect(platform.requests, 1);
    });

    test('denied then granted → fix', () async {
      platform
        ..permission = LocationPermission.denied
        ..afterRequest = LocationPermission.whileInUse;
      expect(await service.currentLocation(), isA<LocationFix>());
    });

    test('denied then denied forever → deniedForever', () async {
      platform
        ..permission = LocationPermission.denied
        ..afterRequest = LocationPermission.deniedForever;
      expect(await service.currentLocation(), isA<LocationDeniedForever>());
    });

    test('already denied forever: no prompt', () async {
      platform.permission = LocationPermission.deniedForever;
      expect(await service.currentLocation(), isA<LocationDeniedForever>());
      expect(platform.requests, 0);
    });

    test('unableToDetermine → denied; always → fix', () async {
      platform.permission = LocationPermission.unableToDetermine;
      expect(await service.currentLocation(), isA<LocationDenied>());
      platform.permission = LocationPermission.always;
      expect(await service.currentLocation(), isA<LocationFix>());
    });

    test('platform errors map to results, never throw', () async {
      final cases = <Object, Type>{
        TimeoutException('t'): LocationTimeout,
        const LocationServiceDisabledException(): LocationServicesOff,
        const PermissionDeniedException('no'): LocationDenied,
        const PermissionRequestInProgressException('busy'): LocationDenied,
        StateError('boom'): LocationTimeout,
      };
      for (final entry in cases.entries) {
        platform.positionError = entry.key;
        final r = await service.currentLocation();
        expect(r.runtimeType, entry.value, reason: '${entry.key}');
      }
    });

    test('a platform that never answers times out on the Dart side', () async {
      platform.hang = true;
      final s = GeolocatorLocationService(
        platform: platform,
        timeLimit: Duration.zero,
        grace: const Duration(milliseconds: 20),
      );
      expect(await s.currentLocation(), isA<LocationTimeout>());
    });
  });

  group('settings', () {
    test('open app and location settings', () async {
      expect(await service.openAppSettings(), isTrue);
      expect(await service.openLocationSettings(), isTrue);
    });

    test('a failure to open is false, not a throw', () async {
      platform.settingsError = StateError('x');
      expect(await service.openAppSettings(), isFalse);
      expect(await service.openLocationSettings(), isFalse);
    });
  });
}
