import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/platform/maps_launcher.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  group('MapsLauncher', () {
    test('directions URI and geo fallback URI', () {
      expect(
        MapsLauncher.directionsUri(13.082700, 80.270718).toString(),
        'https://www.google.com/maps/dir/?api=1&destination=13.0827%2C80.270718',
      );
      expect(
        MapsLauncher.geoUri(13.0827, 80.270718).toString(),
        'geo:13.0827,80.270718?q=13.0827,80.270718',
      );
    });

    test('opens Google Maps directions in an external app', () async {
      final uris = <Uri>[];
      final modes = <LaunchMode>[];
      final m = MapsLauncher(
        launch: (Uri u, LaunchMode mode) async {
          uris.add(u);
          modes.add(mode);
          return true;
        },
      );
      expect(await m.directions(13.0827, 80.2707), isTrue);
      expect(uris, hasLength(1));
      expect(uris.single.host, 'www.google.com');
      expect(uris.single.queryParameters['api'], '1');
      expect(uris.single.queryParameters['destination'], '13.0827,80.2707');
      expect(modes.single, LaunchMode.externalApplication);
    });

    test('falls back to geo: when the https launch fails or throws', () async {
      for (final failFirst in <bool>[false, true]) {
        final uris = <Uri>[];
        final m = MapsLauncher(
          launch: (Uri u, LaunchMode mode) async {
            uris.add(u);
            if (u.scheme == 'https') {
              if (failFirst) throw StateError('no browser');
              return false;
            }
            return true;
          },
        );
        expect(await m.directions(1.5, -2.25), isTrue);
        expect(uris.map((Uri u) => u.scheme), <String>['https', 'geo']);
      }
    });

    test('false when nothing can open it', () async {
      final m = MapsLauncher(launch: (Uri u, LaunchMode mode) async => false);
      expect(await m.directions(0, 0), isFalse);
    });
  });
}
