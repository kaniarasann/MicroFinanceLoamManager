import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/location/location_service.dart';
import 'package:nordic_ledger/core/platform/maps_launcher.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:url_launcher/url_launcher.dart';

import 'borrower_test_support.dart';

Key k(String v) => ValueKey<String>(v);

/// Returns [next] for every capture.
final class PlacesFakeLocation implements LocationService {
  LocationResult next = const LocationFix(
    lat: 13.0827123,
    lng: 80.2707184,
    accuracyM: 7.2,
  );
  int calls = 0;

  @override
  Future<LocationResult> currentLocation() async {
    calls++;
    return next;
  }

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

final class PlacesHarness {
  PlacesHarness() : db = FakeFirebaseFirestore();

  final FakeFirebaseFirestore db;
  final PlacesFakeLocation location = PlacesFakeLocation();
  final List<Uri> maps = <Uri>[];
  String? clipboard;

  List<Override> overrides({Role role = Role.owner}) => <Override>[
    ...borrowerOverrides(db, role: role),
    locationServiceProvider.overrideWithValue(location),
    mapsLauncherProvider.overrideWithValue(
      MapsLauncher(
        launch: (Uri u, LaunchMode m) async {
          maps.add(u);
          return true;
        },
      ),
    ),
  ];

  /// Seeds [b] as `companies/kCid/borrowers/{b.id}`.
  Future<void> seed(WidgetTester tester, Borrower b) async {
    await tester.runAsync(() => TypedRefs(db).borrower(kCid, b.id).set(b));
  }

  Future<Map<String, dynamic>> raw(WidgetTester tester, String id) async =>
      (await tester.runAsync(
        () => db.doc('companies/$kCid/borrowers/$id').get(),
      ))!.data()!;

  Future<List<Map<String, dynamic>>> activity(WidgetTester tester) async {
    final snap = await tester.runAsync(
      () => db.collection('companies/$kCid/activity').get(),
    );
    return <Map<String, dynamic>>[for (final d in snap!.docs) d.data()];
  }

  /// Captures clipboard writes.
  void watchClipboard(WidgetTester tester) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard =
              (call.arguments as Map<Object?, Object?>)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
  }
}

/// Sets the test view to [width] × [height] logical pixels.
void sizeView(WidgetTester tester, double width, {double height = 1600}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.reset);
}

/// [child] in a themed app with [overrides] and [textScale].
Widget placesApp(
  List<Override> overrides,
  Widget child, {
  double textScale = 1,
}) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    theme: AppTheme.light,
    builder: (BuildContext c, Widget? w) => MediaQuery(
      data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)),
      child: w!,
    ),
    home: Scaffold(body: child),
  ),
);

Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(k(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> typeKey(WidgetTester tester, String key, String text) async {
  final f = find.descendant(
    of: find.byKey(k(key)),
    matching: find.byType(EditableText),
  );
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pumpAndSettle();
}

BorrowerLocation placesLoc({int accuracyM = 9, double lat = 13.08}) =>
    BorrowerLocation(
      lat: lat,
      lng: 80.27,
      accuracyM: accuracyM,
      capturedAt: DateTime.utc(2023, 11, 1, 8, 35),
      capturedBy: kOwnerUid,
      capturedByName: 'Ravi',
    );
