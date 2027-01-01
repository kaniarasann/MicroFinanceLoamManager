import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/presentation/location_copy.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_places_card.dart';

import 'borrower_test_support.dart';
import 'places_test_harness.dart';

Borrower _ravi({
  BorrowerLocation? location,
  String? officeAddress,
  BorrowerLocation? officeLocation,
  String? otherAddress,
  PlaceKind? primaryPlace,
}) => borrowerDoc('b9', 'Ravi Kumar', '+919900112233').copyWith(
  location: location,
  officeAddress: officeAddress,
  officeLocation: officeLocation,
  otherAddress: otherAddress,
  primaryPlace: primaryPlace,
);

void main() {
  final office = placesLoc(accuracyM: 8, lat: 13.01);
  final home = placesLoc(accuracyM: 12, lat: 13.02);

  Future<PlacesHarness> pumpCard(
    WidgetTester tester,
    Borrower b, {
    double width = 390,
    Role role = Role.owner,
    double textScale = 1,
  }) async {
    sizeView(tester, width);
    final h = PlacesHarness();
    await h.seed(tester, b);
    h.watchClipboard(tester);
    await tester.pumpWidget(
      placesApp(
        h.overrides(role: role),
        SingleChildScrollView(child: BorrowerPlacesCard(borrower: b)),
        textScale: textScale,
      ),
    );
    await frames(tester);
    return h;
  }

  Finder rowsOrder() => find.byWidgetPredicate(
    (Widget w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('place_row_'),
  );

  for (final width in <double>[390, 1280]) {
    testWidgets('primary first, Directions and Copy @${width.toInt()}', (
      WidgetTester tester,
    ) async {
      final h = await pumpCard(
        tester,
        _ravi(
          location: home,
          officeAddress: '12 Market Road, Oddanchatram',
          officeLocation: office,
          otherAddress: 'Weekly market',
          primaryPlace: PlaceKind.office,
        ),
        width: width,
      );
      final keys = <String>[
        for (final e in rowsOrder().evaluate())
          (e.widget.key! as ValueKey<String>).value,
      ];
      expect(keys, <String>[
        'place_row_office',
        'place_row_home',
        'place_row_other',
      ]);
      expect(find.text('Primary · usually meet here'), findsOneWidget);
      expect(find.text('Location ±8 m · captured 1 Nov 2023'), findsOneWidget);
      await tapKey(tester, 'place_directions_office');
      expect(h.maps.single.toString(), contains('13.01'));
      await tapKey(tester, 'place_copy_office');
      expect(h.clipboard, '12 Market Road, Oddanchatram');
      expect(find.text(LocationCopy.addressCopied), findsOneWidget);
      // The other rows: Home has Directions, Other has Copy.
      await tapKey(tester, 'place_directions_home');
      expect(h.maps.last.toString(), contains('13.02'));
      await tapKey(tester, 'place_copy_other');
      expect(h.clipboard, 'Weekly market');
    });
  }

  testWidgets('office with an address only shows Copy, no Directions', (
    WidgetTester tester,
  ) async {
    await pumpCard(tester, _ravi(officeAddress: '12 Market Road'));
    expect(find.byKey(k('place_copy_office')), findsOneWidget);
    expect(find.byKey(k('place_directions_office')), findsNothing);
  });

  testWidgets('collector captures the office location; no Edit', (
    WidgetTester tester,
  ) async {
    final h = await pumpCard(
      tester,
      _ravi(location: home),
      role: Role.collector,
    );
    expect(find.byKey(k('places_edit')), findsNothing);
    await tapKey(tester, 'place_capture_office');
    await frames(tester);
    final m = await h.raw(tester, 'b9');
    expect((m['officeLocation'] as Map)['accuracyM'], 8);
    expect(m['location'], isA<Map<String, dynamic>>());
    final e = (await h.activity(tester)).single;
    expect(
      ((e['changes'] as List<dynamic>).single as Map)['field'],
      'Office location',
    );
  });

  testWidgets('owner sees Edit', (WidgetTester tester) async {
    await pumpCard(tester, _ravi(location: home));
    expect(find.byKey(k('places_edit')), findsOneWidget);
  });

  testWidgets('legacy borrower shows Home as primary', (
    WidgetTester tester,
  ) async {
    await pumpCard(tester, _ravi(location: home));
    expect(find.byKey(k('place_row_home')), findsOneWidget);
    expect(find.text('Primary · usually meet here'), findsOneWidget);
    expect(find.byKey(k('place_directions_home')), findsOneWidget);
  });

  testWidgets('stale primary falls back', (WidgetTester tester) async {
    await pumpCard(
      tester,
      _ravi(otherAddress: 'Weekly market', primaryPlace: PlaceKind.home),
    );
    final first = rowsOrder().evaluate().first.widget.key;
    expect(first, k('place_row_other'));
    expect(find.text('Primary · usually meet here'), findsOneWidget);
  });

  testWidgets('no places: owner sees Add places, collector does not', (
    WidgetTester tester,
  ) async {
    await pumpCard(tester, _ravi());
    expect(find.text(LocationCopy.noPlaces), findsOneWidget);
    expect(find.byKey(k('places_add')), findsOneWidget);
    expect(find.byKey(k('place_capture_home')), findsOneWidget);
    await pumpCard(tester, _ravi(), role: Role.collector);
    expect(find.byKey(k('places_add')), findsNothing);
    expect(find.byKey(k('place_capture_home')), findsOneWidget);
  });

  testWidgets('no places: a collector can capture the office on site', (
    WidgetTester tester,
  ) async {
    final h = await pumpCard(tester, _ravi(), role: Role.collector);
    await tapKey(tester, 'place_capture_office');
    await frames(tester);
    final m = await h.raw(tester, 'b9');
    expect((m['officeLocation'] as Map)['accuracyM'], 8);
    expect(m.containsKey('location'), isFalse);
  });

  testWidgets('1.3x text scale: no overflow', (WidgetTester tester) async {
    await pumpCard(
      tester,
      _ravi(
        location: home,
        officeAddress: '12 Market Road, near bus stand, Oddanchatram 624619',
        officeLocation: placesLoc(accuracyM: 150),
        otherAddress: 'Shop at the weekly market, Gandhi Road',
        primaryPlace: PlaceKind.office,
      ),
      width: 360,
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
  });
}
