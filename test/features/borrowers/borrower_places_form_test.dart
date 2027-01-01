import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/widgets/app_card.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_form.dart';

import 'borrower_test_support.dart';
import 'places_test_harness.dart';

void main() {
  Future<PlacesHarness> pumpForm(
    WidgetTester tester, {
    Borrower? existing,
    double textScale = 1,
  }) async {
    sizeView(tester, 412, height: 2400);
    final h = PlacesHarness();
    if (existing != null) await h.seed(tester, existing);
    await tester.pumpWidget(
      placesApp(
        h.overrides(),
        SingleChildScrollView(child: BorrowerForm(existing: existing)),
        textScale: textScale,
      ),
    );
    await frames(tester);
    return h;
  }

  bool primaryOn(PlaceKind kind) =>
      find.byKey(k('place_primary_${kind.name}')).evaluate().isNotEmpty;

  Future<void> save(WidgetTester tester) async {
    await tapKey(tester, 'borrower_save');
    await frames(tester);
  }

  testWidgets('first place filled becomes primary', (
    WidgetTester tester,
  ) async {
    await pumpForm(tester);
    expect(primaryOn(PlaceKind.other), isFalse);
    await typeKey(tester, 'place_address_other', 'Weekly market');
    expect(primaryOn(PlaceKind.other), isTrue);
    await typeKey(tester, 'place_address_office', '12 Market Road');
    // The second place does not take over.
    expect(primaryOn(PlaceKind.other), isTrue);
    expect(primaryOn(PlaceKind.office), isFalse);
    expect(find.byKey(k('place_make_primary_office')), findsOneWidget);
  });

  testWidgets('Make primary moves it', (WidgetTester tester) async {
    await pumpForm(tester);
    await typeKey(tester, 'place_address_other', 'Weekly market');
    await typeKey(tester, 'place_address_office', '12 Market Road');
    await tapKey(tester, 'place_make_primary_office');
    expect(primaryOn(PlaceKind.office), isTrue);
    expect(primaryOn(PlaceKind.other), isFalse);
    expect(find.byKey(k('place_make_primary_other')), findsOneWidget);
  });

  testWidgets('emptying the primary moves it home, office, other', (
    WidgetTester tester,
  ) async {
    await pumpForm(
      tester,
      existing: borrowerDoc('b9', 'Ravi Kumar', '+919900112233').copyWith(
        location: placesLoc(),
        officeAddress: '12 Market Road',
        otherAddress: 'Weekly market',
        primaryPlace: PlaceKind.other,
      ),
    );
    expect(primaryOn(PlaceKind.other), isTrue);
    await typeKey(tester, 'place_address_other', '');
    expect(primaryOn(PlaceKind.home), isTrue);
  });

  testWidgets('retyping the chosen primary keeps it primary', (
    WidgetTester tester,
  ) async {
    final h = await pumpForm(
      tester,
      existing: borrowerDoc('b9', 'Ravi Kumar', '+919900112233').copyWith(
        location: placesLoc(),
        otherAddress: 'Weekly market',
        primaryPlace: PlaceKind.other,
      ),
    );
    await typeKey(tester, 'place_address_other', '');
    expect(primaryOn(PlaceKind.home), isTrue);
    await typeKey(tester, 'place_address_other', 'Weekly market, Gate 2');
    expect(primaryOn(PlaceKind.other), isTrue);
    await save(tester);
    expect((await h.raw(tester, 'b9'))['primaryPlace'], 'other');
  });

  testWidgets('empty card shows neither pill nor Make primary', (
    WidgetTester tester,
  ) async {
    await pumpForm(tester);
    for (final kind in PlaceKind.values) {
      expect(find.byKey(k('place_card_${kind.name}')), findsOneWidget);
      expect(primaryOn(kind), isFalse);
      expect(find.byKey(k('place_make_primary_${kind.name}')), findsNothing);
    }
  });

  testWidgets('GPS fields are not a card inside the place card', (
    WidgetTester tester,
  ) async {
    await pumpForm(tester);
    for (final key in <String>['place_gps_office', 'place_gps_home']) {
      expect(
        find.descendant(of: find.byKey(k(key)), matching: find.byType(AppCard)),
        findsNothing,
      );
    }
  });

  testWidgets('an address stops at 200 characters', (
    WidgetTester tester,
  ) async {
    await pumpForm(tester);
    await typeKey(tester, 'place_address_office', 'a' * 230);
    final field = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(k('place_address_office')),
        matching: find.byType(EditableText),
      ),
    );
    expect(field.controller.text.length, 200);
  });

  testWidgets('save passes the places and the computed primary', (
    WidgetTester tester,
  ) async {
    final h = await pumpForm(tester);
    await typeKey(tester, 'borrower_name', 'Ravi Kumar');
    await typeKey(tester, 'borrower_phone', '9900112299');
    await typeKey(tester, 'place_address_other', 'Weekly market');
    await tapKey(tester, 'office_location_use_current');
    await save(tester);
    final snap = await tester.runAsync(
      () => h.db.collection('companies/$kCid/borrowers').get(),
    );
    final m = snap!.docs.single.data();
    expect(m['otherAddress'], 'Weekly market');
    expect((m['officeLocation'] as Map)['accuracyM'], 8);
    expect(m['primaryPlace'], 'other');
    expect(m.containsKey('location'), isFalse);
  });

  testWidgets('a legacy borrower opens with Home primary; a name edit writes '
      'no places', (WidgetTester tester) async {
    final legacy = borrowerDoc(
      'b9',
      'Gopal',
      '+918122649693',
    ).copyWith(location: placesLoc());
    final h = await pumpForm(tester, existing: legacy);
    expect(primaryOn(PlaceKind.home), isTrue);
    await typeKey(tester, 'borrower_name', 'Gopal K');
    await save(tester);
    final m = await h.raw(tester, 'b9');
    expect(m['name'], 'Gopal K');
    expect(m.containsKey('primaryPlace'), isFalse);
    expect(m.containsKey('officeAddress'), isFalse);
  });

  testWidgets('adding a place to a legacy borrower stores Home as primary', (
    WidgetTester tester,
  ) async {
    final legacy = borrowerDoc(
      'b9',
      'Gopal',
      '+918122649693',
    ).copyWith(location: placesLoc());
    final h = await pumpForm(tester, existing: legacy);
    await typeKey(tester, 'place_address_office', '12 Market Road');
    await save(tester);
    final m = await h.raw(tester, 'b9');
    expect(m['officeAddress'], '12 Market Road');
    expect(m['primaryPlace'], 'home');
  });

  testWidgets('helper uses the first name', (WidgetTester tester) async {
    await pumpForm(tester);
    expect(
      find.text(
        'Where to find this borrower. Mark the one where you usually meet '
        'as primary.',
      ),
      findsOneWidget,
    );
    await typeKey(tester, 'borrower_name', 'Ravi Kumar');
    expect(
      find.text(
        'Where to find Ravi. Mark the one where you usually meet as primary.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('1.3x text scale: no overflow', (WidgetTester tester) async {
    await pumpForm(
      tester,
      textScale: 1.3,
      existing: borrowerDoc('b9', 'Ravi Kumar', '+919900112233').copyWith(
        location: placesLoc(),
        officeAddress: '12 Market Road, near bus stand, Oddanchatram 624619',
        officeLocation: placesLoc(accuracyM: 150),
        otherAddress: 'Weekly market',
        primaryPlace: PlaceKind.office,
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
