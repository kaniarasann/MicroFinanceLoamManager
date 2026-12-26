import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/core/phone/indian_phone.dart';
import 'package:nordic_ledger/core/platform/contact_picker.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/presentation/screens/borrower_profile_screen.dart';
import 'package:nordic_ledger/features/borrowers/presentation/screens/borrowers_screen.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_number_picker.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_profile_view.dart';

import 'borrower_test_support.dart';
import 'profile_test_helpers.dart';

Key k(String v) => ValueKey<String>(v);

final class _FakeContactPicker implements ContactPicker {
  PickedContact? next;

  @override
  Future<PickedContact?> pickPhone() async => next;
}

const List<BorrowerPhone> kExtras = <BorrowerPhone>[
  BorrowerPhone(e164: '+919900112244', label: 'Shop'),
  BorrowerPhone(e164: '+917012345670'),
];

final class _Harness {
  final FakeFirebaseFirestore db = FakeFirebaseFirestore();
  final LaunchLog launches = LaunchLog();
  final _FakeContactPicker picker = _FakeContactPicker();
}

Future<_Harness> _pump(
  WidgetTester tester, {
  required double width,
  double textScale = 1,
  List<BorrowerPhone>? b1Others,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 2400);
  addTearDown(tester.view.reset);
  final h = _Harness();
  final seed = listFixture();
  if (b1Others != null) {
    seed.borrowers[0] = seed.borrowers[0].copyWith(otherPhones: b1Others);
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
        ...borrowerOverrides(h.db, launches: h.launches),
        contactPickerProvider.overrideWithValue(h.picker),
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
  await _frames(tester);
  return h;
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final f = find.byKey(k(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  final f = find.byKey(k(key));
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

Future<void> _openProfile(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(k('borrower_row_$id')));
  await tester.pumpAndSettle();
  await _frames(tester);
}

Future<void> _openEdit(WidgetTester tester) async {
  await _openProfile(tester, 'b1');
  await _tap(tester, 'borrower_menu');
  await tester.tap(find.byKey(k('borrower_edit')));
  await tester.pumpAndSettle();
  expect(find.text('Edit borrower'), findsOneWidget);
}

bool _saveEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(k('borrower_save'))).onPressed !=
    null;

String _text(WidgetTester tester, String key) => tester
    .widget<TextField>(
      find.descendant(of: find.byKey(k(key)), matching: find.byType(TextField)),
    )
    .controller!
    .text;

Future<Map<String, dynamic>> _doc(
  WidgetTester tester,
  _Harness h, {
  String? id,
  String? phoneE164,
}) async {
  final col = h.db.collection('companies/$kCid/borrowers');
  if (id != null) {
    final snap = await tester.runAsync(() => col.doc(id).get());
    return snap!.data()!;
  }
  final snap = await tester.runAsync(
    () => col.where('phoneE164', isEqualTo: phoneE164).get(),
  );
  return snap!.docs.single.data();
}

void main() {
  test('profile and picker line copy', () {
    expect(
      otherPhoneLine(const BorrowerPhone(e164: '+919845012890', label: 'Shop')),
      '+91 98450 12890 · Shop',
    );
    expect(
      otherPhoneLine(const BorrowerPhone(e164: '+919845012890', label: ' ')),
      '+91 98450 12890',
    );
    expect(
      BorrowerNumberPicker.entryText('+919845012890', 'Main'),
      'Main · +91 98450 12890',
    );
    expect(
      BorrowerNumberPicker.entryText('+919845012890', null),
      '+91 98450 12890',
    );
  });

  for (final width in <double>[400, 1024]) {
    for (final scale in <double>[1, 1.3]) {
      final tag = '@${width.toInt()} ×$scale';

      testWidgets('add: two labelled numbers are saved; no 4th row $tag', (
        WidgetTester tester,
      ) async {
        final h = await _pump(tester, width: width, textScale: scale);
        await _tap(tester, 'borrowers_add');
        await _enter(tester, 'borrower_name', 'Kavya Nair');
        await _enter(tester, 'borrower_phone', '9123456780');

        await _tap(tester, 'other_phone_add');
        await _enter(tester, 'other_phone_field_0', '9900112244');
        await _enter(tester, 'other_phone_label_0', ' Shop ');
        await _tap(tester, 'other_phone_add');
        // A picked contact fills the row's number (not the name).
        h.picker.next = const PickedContact(
          name: 'Spouse Contact',
          rawNumber: '+91 70123-45670',
        );
        await _tap(tester, 'other_phone_pick_1');
        expect(_text(tester, 'other_phone_field_1'), '70123 45670');
        expect(_text(tester, 'borrower_name'), 'Kavya Nair');
        await _enter(tester, 'other_phone_label_1', 'Spouse');

        // The third row: the add button then disappears.
        await _tap(tester, 'other_phone_add');
        expect(find.byKey(k('other_phone_field_2')), findsOneWidget);
        expect(find.byKey(k('other_phone_add')), findsNothing);
        final remove = find.byKey(k('other_phone_remove_2'));
        expect(find.byTooltip('Remove number'), findsNWidgets(3));
        expect(
          tester.getSize(remove).width,
          greaterThanOrEqualTo(AppSizes.minTouchTarget),
        );
        expect(
          tester.getSize(remove).height,
          greaterThanOrEqualTo(AppSizes.minTouchTarget),
        );
        // Removing it brings the add button back.
        await _tap(tester, 'other_phone_remove_2');
        expect(find.byKey(k('other_phone_field_2')), findsNothing);
        expect(find.byKey(k('other_phone_add')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await _tap(tester, 'borrower_save');
        await _frames(tester);
        final data = await _doc(tester, h, phoneE164: '+919123456780');
        expect(data['otherPhones'], <Map<String, Object?>>[
          <String, Object?>{'e164': '+919900112244', 'label': 'Shop'},
          <String, Object?>{'e164': '+917012345670', 'label': 'Spouse'},
        ]);
        expect(tester.takeException(), isNull);
      });

      testWidgets('the main number again and an invalid number block Save '
          '$tag', (WidgetTester tester) async {
        final h = await _pump(tester, width: width, textScale: scale);
        await _tap(tester, 'borrowers_add');
        await _enter(tester, 'borrower_name', 'Kavya Nair');
        await _enter(tester, 'borrower_phone', '9123456780');
        expect(_saveEnabled(tester), isTrue);

        await _tap(tester, 'other_phone_add');
        await _enter(tester, 'other_phone_field_0', '9123456780');
        expect(find.text('Same as the main number'), findsOneWidget);
        expect(find.byKey(k('other_phone_error_0')), findsOneWidget);
        expect(_saveEnabled(tester), isFalse);

        await _enter(tester, 'other_phone_field_0', '12345');
        expect(find.text(IndianPhone.invalidMessage), findsOneWidget);
        expect(_saveEnabled(tester), isFalse);

        // A blank row is ignored; a label without a number is not.
        await _enter(tester, 'other_phone_field_0', '');
        expect(find.byKey(k('other_phone_error_0')), findsNothing);
        expect(_saveEnabled(tester), isTrue);
        await _enter(tester, 'other_phone_label_0', 'Home');
        expect(find.byKey(k('other_phone_error_0')), findsOneWidget);
        expect(_saveEnabled(tester), isFalse);

        // Fixed: saves with the one number.
        await _enter(tester, 'other_phone_field_0', '9900112244');
        expect(find.byKey(k('other_phone_error_0')), findsNothing);
        expect(tester.takeException(), isNull);
        await _tap(tester, 'borrower_save');
        await _frames(tester);
        final data = await _doc(tester, h, phoneE164: '+919123456780');
        expect(data['otherPhones'], <Map<String, Object?>>[
          <String, Object?>{'e164': '+919900112244', 'label': 'Home'},
        ]);
      });

      testWidgets('edit pre-fills; removing all deletes the field $tag', (
        WidgetTester tester,
      ) async {
        final h = await _pump(
          tester,
          width: width,
          textScale: scale,
          b1Others: kExtras,
        );
        await _openEdit(tester);
        expect(_text(tester, 'other_phone_field_0'), '99001 12244');
        expect(_text(tester, 'other_phone_label_0'), 'Shop');
        expect(_text(tester, 'other_phone_field_1'), '70123 45670');
        expect(_text(tester, 'other_phone_label_1'), '');
        expect(find.byKey(k('other_phone_field_2')), findsNothing);
        expect(_saveEnabled(tester), isTrue);

        await _tap(tester, 'other_phone_remove_0');
        // The second row moved up.
        expect(_text(tester, 'other_phone_field_0'), '70123 45670');
        await _tap(tester, 'other_phone_remove_0');
        expect(find.byKey(k('other_phone_field_0')), findsNothing);
        expect(tester.takeException(), isNull);
        await _tap(tester, 'borrower_save');
        await _frames(tester);
        final data = await _doc(tester, h, id: 'b1');
        expect(data.containsKey('otherPhones'), isFalse);
        expect(find.byKey(k('profile_other_phone_0')), findsNothing);
      });

      testWidgets('profile lists the extra numbers; Call picks one $tag', (
        WidgetTester tester,
      ) async {
        final h = await _pump(
          tester,
          width: width,
          textScale: scale,
          b1Others: kExtras,
        );
        await _openProfile(tester, 'b1');
        await openProfileTab(tester, 'Details');
        expect(find.text('+91 99001 12244 · Shop'), findsOneWidget);
        expect(find.text('+91 70123 45670'), findsOneWidget);
        final line = tester.widget<Text>(
          find.byKey(k('profile_other_phone_0')),
        );
        expect(
          line.style!.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );

        await tapProfileAction(tester, 'borrower_call');
        expect(find.byKey(k('number_picker')), findsOneWidget);
        expect(find.text('Main · +91 98450 12890'), findsOneWidget);
        expect(find.text('Shop · +91 99001 12244'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(k('number_picker')),
            matching: find.text('+91 70123 45670'),
          ),
          findsOneWidget,
        );
        expect(find.byType(ListTile), findsNWidgets(3));
        expect(h.launches.launched, isEmpty);
        expect(tester.takeException(), isNull);
        await _tap(tester, 'number_pick_2');
        expect(find.byKey(k('number_picker')), findsNothing);
        expect(h.launches.launched.single.toString(), 'tel:+917012345670');

        // WhatsApp goes through the picker too; Cancel launches nothing.
        await tapProfileAction(tester, 'borrower_whatsapp');
        await _tap(tester, 'number_picker_cancel');
        expect(h.launches.launched, hasLength(1));
        await tapProfileAction(tester, 'borrower_whatsapp');
        await _tap(tester, 'number_pick_1');
        expect(h.launches.launched.last.host, 'wa.me');
        expect(h.launches.launched.last.path, '/919900112244');
      });

      testWidgets('Call without extras dials the main number at once $tag', (
        WidgetTester tester,
      ) async {
        final h = await _pump(tester, width: width, textScale: scale);
        await _openProfile(tester, 'b1');
        expect(find.byKey(k('profile_other_phone_0')), findsNothing);
        await tapProfileAction(tester, 'borrower_call');
        expect(find.byKey(k('number_picker')), findsNothing);
        expect(h.launches.launched.single.toString(), 'tel:+919845012890');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
