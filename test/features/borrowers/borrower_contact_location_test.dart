import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/core/location/location_service.dart';
import 'package:nordic_ledger/core/phone/indian_phone.dart';
import 'package:nordic_ledger/core/platform/contact_picker.dart';
import 'package:nordic_ledger/core/platform/maps_launcher.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/phone_field.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/presentation/location_copy.dart';
import 'package:nordic_ledger/features/borrowers/presentation/screens/borrower_profile_screen.dart';
import 'package:nordic_ledger/features/borrowers/presentation/screens/borrowers_screen.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_form.dart';
import 'package:url_launcher/url_launcher.dart';

import 'borrower_test_support.dart';
import 'profile_test_helpers.dart';

Key k(String v) => ValueKey<String>(v);

/// [text] inside the form's Home place card (Office has its own GPS field).
Finder inHome(String text) => find.descendant(
  of: find.byKey(k('place_gps_home')),
  matching: find.text(text),
);

/// Returns [next] (a [PickedContact], null for cancel, or an exception to
/// throw).
final class FakeContactPicker implements ContactPicker {
  Object? next;
  int calls = 0;

  @override
  Future<PickedContact?> pickPhone() async {
    calls++;
    final n = next;
    if (n is Exception) throw n;
    return n as PickedContact?;
  }
}

/// Returns [next] for every capture; records settings opens.
final class FakeLocationService implements LocationService {
  LocationResult next = const LocationFix(
    lat: 13.0827123,
    lng: 80.2707184,
    accuracyM: 12.4,
  );
  int calls = 0;
  int appSettings = 0;
  int locationSettings = 0;

  @override
  Future<LocationResult> currentLocation() async {
    calls++;
    return next;
  }

  @override
  Future<bool> openAppSettings() async {
    appSettings++;
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    locationSettings++;
    return true;
  }
}

final class Harness {
  final FakeContactPicker picker = FakeContactPicker();
  final FakeLocationService location = FakeLocationService();
  final List<Uri> maps = <Uri>[];
  late FakeFirebaseFirestore db;
}

// Captured 1 Nov 2023, 14:05 IST.
final BorrowerLocation kStoredLocation = BorrowerLocation(
  lat: 13.08,
  lng: 80.27,
  accuracyM: 9,
  capturedAt: DateTime.utc(2023, 11, 1, 8, 35),
  capturedBy: 'uid-collector',
  capturedByName: 'Kumar',
);
Future<Harness> pumpApp(
  WidgetTester tester, {
  required double width,
  Role role = Role.owner,
  double textScale = 1,
  BorrowerLocation? b1Location,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1600);
  addTearDown(tester.view.reset);
  final h = Harness()..db = FakeFirebaseFirestore();
  final seed = listFixture();
  if (b1Location != null) {
    seed.borrowers[0] = seed.borrowers[0].copyWith(location: b1Location);
  }
  await tester.runAsync(() => seed.writeTo(h.db));
  final router = GoRouter(
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext c, GoRouterState s) =>
            const Scaffold(body: BorrowersScreen()),
      ),
      GoRoute(
        path: '/borrowers/:id',
        builder: (BuildContext c, GoRouterState s) =>
            BorrowerProfileScreen(borrowerId: s.pathParameters['id']!),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...borrowerOverrides(h.db, role: role),
        contactPickerProvider.overrideWithValue(h.picker),
        locationServiceProvider.overrideWithValue(h.location),
        mapsLauncherProvider.overrideWithValue(
          MapsLauncher(
            launch: (Uri u, LaunchMode m) async {
              h.maps.add(u);
              return true;
            },
          ),
        ),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        builder: (BuildContext c, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await frames(tester);
  return h;
}

Future<void> frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> openAddForm(WidgetTester tester) async {
  await tester.tap(find.byKey(k('borrowers_add')));
  await tester.pumpAndSettle();
  expect(find.byKey(k('borrower_form')), findsOneWidget);
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final f = find.byKey(k(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> pick(WidgetTester tester) async {
  final f = find.byKey(PhoneField.pickContactKey);
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

String fieldText(WidgetTester tester, String key) => tester
    .widget<TextField>(
      find.descendant(of: find.byKey(k(key)), matching: find.byType(TextField)),
    )
    .controller!
    .text;

Future<int> activityCount(WidgetTester tester, Harness h) async {
  final snap = await tester.runAsync(
    () => h.db.collection('companies/$kCid/activity').get(),
  );
  return snap!.docs.length;
}

void main() {
  test('pickedPhoneText: national display, or the raw number when invalid', () {
    for (final raw in <String>[
      '+91 98450 12890',
      '098450 12890',
      '9845012890',
      '0091-98450-12890',
      '98450-12890',
    ]) {
      expect(BorrowerForm.pickedPhoneText(raw), '98450 12890', reason: raw);
    }
    // Invalid: kept as stored, so it never validates as some other number.
    expect(
      BorrowerForm.pickedPhoneText(' +44 20 7946 0958 '),
      '+44 20 7946 0958',
    );
    expect(BorrowerForm.pickedPhoneText('98450 12890 ext'), '98450 12890 ext');
    expect(
      IndianPhone.toE164(BorrowerForm.pickedPhoneText('98450 12890 ext')),
      isNull,
    );
  });

  group('contact picker in the borrower form', () {
    for (final width in <double>[400, 1200]) {
      testWidgets('picked number fills, normalises, fills an empty name and '
          'runs the duplicate check @${width.toInt()}', (
        WidgetTester tester,
      ) async {
        final h = await pumpApp(tester, width: width);
        await openAddForm(tester);
        final button = find.byKey(PhoneField.pickContactKey);
        expect(button, findsOneWidget);
        expect(find.byTooltip(PhoneField.pickContactLabel), findsOneWidget);
        final size = tester.getSize(button);
        expect(size.width, greaterThanOrEqualTo(AppSizes.minTouchTarget));
        expect(size.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));

        // Anita Sharma's number, in a raw form the formatter would mangle.
        h.picker.next = const PickedContact(
          name: 'Anita S',
          rawNumber: '098450 12890',
        );
        await pick(tester);
        expect(fieldText(tester, 'borrower_phone'), '98450 12890');
        expect(fieldText(tester, 'borrower_name'), 'Anita S');
        expect(find.byKey(k('borrower_phone_duplicate')), findsOneWidget);

        // A fresh number clears the warning and saves as E.164.
        h.picker.next = const PickedContact(
          name: 'Someone Else',
          rawNumber: '+91 91234-56780',
        );
        await pick(tester);
        expect(fieldText(tester, 'borrower_phone'), '91234 56780');
        // The name is no longer empty: never overwritten.
        expect(fieldText(tester, 'borrower_name'), 'Anita S');
        expect(find.byKey(k('borrower_phone_duplicate')), findsNothing);
        await tapKey(tester, 'borrower_save');
        await frames(tester);
        final docs = await tester.runAsync(
          () => h.db
              .collection('companies/$kCid/borrowers')
              .where('phoneE164', isEqualTo: '+919123456780')
              .get(),
        );
        expect(docs!.docs.single.data()['name'], 'Anita S');
        expect(docs.docs.single.data().containsKey('location'), isFalse);
      });
    }

    testWidgets('a typed name is not overwritten', (WidgetTester tester) async {
      final h = await pumpApp(tester, width: 400);
      await openAddForm(tester);
      await tester.enterText(find.byKey(k('borrower_name')), 'Kavya Nair');
      h.picker.next = const PickedContact(
        name: 'Contact Name',
        rawNumber: '9123456780',
      );
      await pick(tester);
      expect(fieldText(tester, 'borrower_name'), 'Kavya Nair');
      expect(fieldText(tester, 'borrower_phone'), '91234 56780');
    });

    testWidgets('cancel is a no-op', (WidgetTester tester) async {
      final h = await pumpApp(tester, width: 1200);
      await openAddForm(tester);
      await tester.enterText(find.byKey(k('borrower_phone')), '91234');
      h.picker.next = null;
      await pick(tester);
      expect(h.picker.calls, 1);
      expect(fieldText(tester, 'borrower_phone'), '91234');
      expect(fieldText(tester, 'borrower_name'), '');
      expect(find.text(IndianPhone.invalidMessage), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets(
      'an invalid picked number fills the field and shows the error',
      (WidgetTester tester) async {
        final h = await pumpApp(tester, width: 400);
        await openAddForm(tester);
        h.picker.next = const PickedContact(
          name: 'London Office',
          rawNumber: '+44 20 7946 0958',
        );
        await pick(tester);
        expect(fieldText(tester, 'borrower_phone'), '+44 20 7946 0958');
        expect(find.text(IndianPhone.invalidMessage), findsOneWidget);
        expect(fieldText(tester, 'borrower_name'), 'London Office');
        // Correcting it clears the error.
        await tester.enterText(find.byKey(k('borrower_phone')), '9123456780');
        await tester.pump();
        expect(find.text(IndianPhone.invalidMessage), findsNothing);
      },
    );

    for (final code in ContactPickerErrorCode.values) {
      testWidgets('picker error ${code.name} → snackbar, no crash', (
        WidgetTester tester,
      ) async {
        final h = await pumpApp(tester, width: 400);
        await openAddForm(tester);
        h.picker.next = ContactPickerException(code);
        await pick(tester);
        expect(find.text(BorrowerCopy.contactUnreadable), findsOneWidget);
        expect(fieldText(tester, 'borrower_phone'), '');
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('location in the borrower form', () {
    for (final width in <double>[400, 1200]) {
      testWidgets('fix → captured state, saved with the borrower '
          '@${width.toInt()}', (WidgetTester tester) async {
        final h = await pumpApp(tester, width: width);
        await openAddForm(tester);
        expect(inHome(LocationCopy.useCurrent), findsOneWidget);
        await tapKey(tester, 'location_use_current');
        expect(find.text('Location captured · ±13 m'), findsOneWidget);
        // Fixture clock: 7 Nov 2023, 10:00 IST.
        expect(find.text('Captured 7 Nov 2023, 10:00'), findsOneWidget);
        expect(find.byKey(k('location_low_accuracy')), findsNothing);
        expect(inHome(LocationCopy.recapture), findsOneWidget);
        expect(inHome(LocationCopy.clear), findsOneWidget);

        await tester.enterText(find.byKey(k('borrower_name')), 'Kavya Nair');
        await tester.enterText(find.byKey(k('borrower_phone')), '9123456780');
        await tapKey(tester, 'borrower_save');
        await frames(tester);
        final docs = await tester.runAsync(
          () => h.db
              .collection('companies/$kCid/borrowers')
              .where('phoneE164', isEqualTo: '+919123456780')
              .get(),
        );
        final l = docs!.docs.single.data()['location'] as Map;
        expect(l['lat'], 13.082712);
        expect(l['lng'], 80.270718);
        expect(l['accuracyM'], 13);
        expect(l['capturedBy'], kOwnerUid);
        expect(l['capturedByName'], 'Ravi');
      });
    }

    testWidgets('poor accuracy warns but can still be saved', (
      WidgetTester tester,
    ) async {
      final h = await pumpApp(tester, width: 400);
      h.location.next = const LocationFix(lat: 13, lng: 80, accuracyM: 150);
      await openAddForm(tester);
      await tapKey(tester, 'location_use_current');
      expect(find.text('Location captured · ±150 m'), findsOneWidget);
      expect(
        find.text('Low accuracy (±150 m). Try again for a better fix.'),
        findsOneWidget,
      );
      expect(inHome(LocationCopy.tryAgain), findsOneWidget);
      // Try again replaces it with a better fix.
      h.location.next = const LocationFix(lat: 13, lng: 80, accuracyM: 20);
      await tapKey(tester, 'location_recapture');
      expect(find.text('Location captured · ±20 m'), findsOneWidget);
      expect(find.byKey(k('location_low_accuracy')), findsNothing);
      expect(h.location.calls, 2);
    });

    final failures = <String, (LocationResult, String, String?)>{
      'denied': (const LocationDenied(), LocationCopy.denied, null),
      'deniedForever': (
        const LocationDeniedForever(),
        LocationCopy.denied,
        'location_open_settings',
      ),
      'servicesOff': (
        const LocationServicesOff(),
        LocationCopy.servicesOff,
        'location_open_location_settings',
      ),
      'timeout': (const LocationTimeout(), LocationCopy.timeout, null),
      'noPreciseFix': (
        const LocationNoPreciseFix(),
        LocationCopy.noPreciseFix,
        null,
      ),
    };
    failures.forEach((String name, (LocationResult, String, String?) f) {
      testWidgets('$name shows its message and actions', (
        WidgetTester tester,
      ) async {
        final h = await pumpApp(tester, width: 400);
        h.location.next = f.$1;
        await openAddForm(tester);
        await tapKey(tester, 'location_use_current');
        expect(find.text(f.$2), findsOneWidget);
        expect(find.byKey(k('location_try_again')), findsOneWidget);
        for (final key in <String>[
          'location_open_settings',
          'location_open_location_settings',
        ]) {
          expect(
            find.byKey(k(key)),
            key == f.$3 ? findsOneWidget : findsNothing,
            reason: key,
          );
        }
        if (f.$3 != null) {
          await tapKey(tester, f.$3!);
          expect(h.location.appSettings + h.location.locationSettings, 1);
          expect(
            f.$3 == 'location_open_settings'
                ? h.location.appSettings
                : h.location.locationSettings,
            1,
          );
        }
        // Try again → a fix replaces the message.
        h.location.next = const LocationFix(lat: 1, lng: 2, accuracyM: 5);
        await tapKey(tester, 'location_try_again');
        expect(find.text(f.$2), findsNothing);
        expect(find.text('Location captured · ±5 m'), findsOneWidget);
        // The borrower can still be saved without a location.
        expect(find.byKey(k('borrower_save')), findsOneWidget);
      });
    });

    testWidgets('edit: Clear removes the stored location on save', (
      WidgetTester tester,
    ) async {
      final h = await pumpApp(tester, width: 1200, b1Location: kStoredLocation);
      await tester.tap(find.byKey(k('borrower_row_b1')));
      await frames(tester);
      await tester.tap(find.byKey(k('borrower_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(k('borrower_edit')));
      await tester.pumpAndSettle();
      // The stored location shows in IST.
      expect(find.text('Location captured · ±9 m'), findsOneWidget);
      expect(find.text('Captured 1 Nov 2023, 14:05'), findsOneWidget);
      await tapKey(tester, 'location_clear');
      expect(inHome(LocationCopy.useCurrent), findsOneWidget);
      await tapKey(tester, 'borrower_save');
      await frames(tester);
      final doc = await tester.runAsync(
        () => h.db.doc('companies/$kCid/borrowers/b1').get(),
      );
      expect(doc!.data()!.containsKey('location'), isFalse);
      expect(await activityCount(tester, h), 1);
    });
  });

  group('profile Location row', () {
    for (final width in <double>[400, 1200]) {
      testWidgets('no location → Set location saves one entry '
          '@${width.toInt()}', (WidgetTester tester) async {
        final h = await pumpApp(tester, width: width);
        await tester.tap(find.byKey(k('borrower_row_b1')));
        await tester.pumpAndSettle();
        await frames(tester);
        await openProfileTab(tester, 'Details');
        expect(find.text(LocationCopy.noPlaces), findsOneWidget);
        expect(find.byKey(k('place_directions_home')), findsNothing);
        expect(find.byKey(k('place_capture_home')), findsOneWidget);
        expect(find.byKey(k('place_capture_office')), findsOneWidget);
        await tapKey(tester, 'place_capture_home');
        await frames(tester);
        expect(find.text(LocationCopy.saved), findsOneWidget);
        expect(
          find.text('Location ±13 m · captured 7 Nov 2023'),
          findsOneWidget,
        );
        expect(find.text(LocationCopy.updateLocation), findsOneWidget);
        expect(await activityCount(tester, h), 1);
      });

      testWidgets('Directions opens Google Maps @${width.toInt()}', (
        WidgetTester tester,
      ) async {
        final h = await pumpApp(
          tester,
          width: width,
          b1Location: kStoredLocation,
        );
        await tester.tap(find.byKey(k('borrower_row_b1')));
        await tester.pumpAndSettle();
        await frames(tester);
        await openProfileTab(tester, 'Details');
        expect(
          find.text('Location ±9 m · captured 1 Nov 2023'),
          findsOneWidget,
        );
        await tapKey(tester, 'place_directions_home');
        expect(
          h.maps.single.toString(),
          'https://www.google.com/maps/dir/?api=1&destination=13.08%2C80.27',
        );
        // The ⋮ menu offers Directions too (only with a location).
        await tapProfileMenuItem(tester, 'borrower_directions_menu');
        expect(h.maps, hasLength(2));
        expect(h.maps.last, h.maps.first);
      });
    }

    testWidgets('collector sees Set location but no Edit borrower', (
      WidgetTester tester,
    ) async {
      final h = await pumpApp(tester, width: 1200, role: Role.collector);
      await tester.tap(find.byKey(k('borrower_row_b1')));
      await frames(tester);
      await openProfileMenu(tester);
      expect(find.byKey(k('borrower_edit')), findsNothing);
      expect(find.byKey(k('borrower_archive')), findsNothing);
      await tester.tapAt(Offset.zero);
      await frames(tester);
      await openProfileTab(tester, 'Details');
      expect(find.byKey(k('place_capture_home')), findsOneWidget);
      await tapKey(tester, 'place_capture_home');
      await frames(tester);
      expect(await activityCount(tester, h), 1);
      final doc = await tester.runAsync(
        () => h.db.doc('companies/$kCid/borrowers/b1').get(),
      );
      expect(doc!.data()!['location'], isA<Map<String, dynamic>>());
    });

    testWidgets('a failed capture writes nothing and offers Open settings', (
      WidgetTester tester,
    ) async {
      final h = await pumpApp(tester, width: 400);
      h.location.next = const LocationDeniedForever();
      await tester.tap(find.byKey(k('borrower_row_b1')));
      await tester.pumpAndSettle();
      await frames(tester);
      await openProfileTab(tester, 'Details');
      await tapKey(tester, 'place_capture_home');
      expect(find.text(LocationCopy.denied), findsOneWidget);
      await tester.tap(find.text(LocationCopy.openSettings));
      await tester.pumpAndSettle();
      expect(h.location.appSettings, 1);
      expect(await activityCount(tester, h), 0);
    });

    testWidgets('a poor fix is saved with the low-accuracy warning', (
      WidgetTester tester,
    ) async {
      final h = await pumpApp(tester, width: 400);
      h.location.next = const LocationFix(lat: 13, lng: 80, accuracyM: 240);
      await tester.tap(find.byKey(k('borrower_row_b1')));
      await tester.pumpAndSettle();
      await frames(tester);
      await openProfileTab(tester, 'Details');
      await tapKey(tester, 'place_capture_home');
      await frames(tester);
      expect(
        find.text(
          'Location saved. Low accuracy (±240 m). Try again for a better fix.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(k('place_low_accuracy_home')), findsOneWidget);
    });
  });

  group('text scale 1.3×', () {
    for (final width in <double>[360, 1200]) {
      testWidgets('form states and profile row survive @${width.toInt()}', (
        WidgetTester tester,
      ) async {
        final h = await pumpApp(
          tester,
          width: width,
          textScale: 1.3,
          b1Location: kStoredLocation.copyWith(accuracyM: 180),
        );
        await tester.tap(find.byKey(k('borrower_row_b1')));
        await tester.pumpAndSettle();
        await frames(tester);
        await openProfileTab(tester, 'Details');
        expect(find.byKey(k('places_card')), findsOneWidget);
        expect(find.byKey(k('place_directions_home')), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (width < 600) {
          await tester.pageBack();
          await tester.pumpAndSettle();
        }

        await openAddForm(tester);
        h.picker.next = const PickedContact(
          name: 'A Very Long Contact Name From The Phone Book',
          rawNumber: '+44 20 7946 0958',
        );
        await pick(tester);
        expect(find.text(IndianPhone.invalidMessage), findsOneWidget);
        h.location.next = const LocationServicesOff();
        await tapKey(tester, 'location_use_current');
        expect(
          find.byKey(k('location_open_location_settings')),
          findsOneWidget,
        );
        h.location.next = const LocationFix(lat: 1, lng: 2, accuracyM: 300);
        await tapKey(tester, 'location_try_again');
        expect(find.byKey(k('location_low_accuracy')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
