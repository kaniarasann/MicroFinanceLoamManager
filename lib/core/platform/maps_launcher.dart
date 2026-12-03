import 'dart:developer' as developer;

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:url_launcher/url_launcher.dart';

part 'maps_launcher.g.dart';

/// `url_launcher`'s `launchUrl`, injectable for tests.
typedef MapsLaunchFn = Future<bool> Function(Uri uri, LaunchMode mode);

/// Opens turn-by-turn directions to a point in Google Maps, or any maps
/// app through a `geo:` URI. No Maps SDK or API key is involved.
class MapsLauncher {
  MapsLauncher({MapsLaunchFn? launch}) : _launch = launch ?? _defaultLaunch;

  final MapsLaunchFn _launch;

  /// `https://www.google.com/maps/dir/?api=1&destination=<lat>,<lng>`.
  static Uri directionsUri(double lat, double lng) => Uri.https(
    'www.google.com',
    '/maps/dir/',
    <String, String>{'api': '1', 'destination': '$lat,$lng'},
  );

  /// `geo:<lat>,<lng>?q=<lat>,<lng>` (any maps app).
  static Uri geoUri(double lat, double lng) =>
      Uri.parse('geo:$lat,$lng?q=$lat,$lng');

  /// Directions in an external app; falls back to [geoUri]. False when
  /// neither could be opened.
  Future<bool> directions(double lat, double lng) async {
    if (await _try(directionsUri(lat, lng))) return true;
    return _try(geoUri(lat, lng));
  }

  Future<bool> _try(Uri uri) async {
    try {
      return await _launch(uri, LaunchMode.externalApplication);
    } on Object catch (e) {
      developer.log('Launch failed: ${uri.scheme}', name: 'maps', error: e);
      return false;
    }
  }

  static Future<bool> _defaultLaunch(Uri uri, LaunchMode mode) =>
      launchUrl(uri, mode: mode);
}

/// App-wide [MapsLauncher] (overridden in tests).
@Riverpod(keepAlive: true)
MapsLauncher mapsLauncher(Ref ref) => MapsLauncher();
