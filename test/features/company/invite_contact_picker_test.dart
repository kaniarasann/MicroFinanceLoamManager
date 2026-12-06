import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/phone/indian_phone.dart';
import 'package:nordic_ledger/core/platform/contact_picker.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/widgets/phone_field.dart';
import 'package:nordic_ledger/features/company/presentation/widgets/invite_form_card.dart';

/// Bug 2026-12-03: the invite ("referral") form had no contacts button.
final class _FakePicker implements ContactPicker {
  _FakePicker(this.result, {this.error});

  final PickedContact? result;
  final Object? error;
  int calls = 0;

  @override
  Future<PickedContact?> pickPhone() async {
    calls++;
    final e = error;
    if (e != null) throw e;
    return result;
  }
}

const Key _name = ValueKey<String>('invite_name');
const Key _phone = ValueKey<String>('invite_phone');

Future<void> _pump(WidgetTester tester, _FakePicker picker) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(400, 1400);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [contactPickerProvider.overrideWithValue(picker)],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: SingleChildScrollView(child: InviteFormCard()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, Key key) => tester
    .widget<EditableText>(
      find.descendant(of: find.byKey(key), matching: find.byType(EditableText)),
    )
    .controller
    .text;

void main() {
  testWidgets('invite form shows the contacts button', (WidgetTester t) async {
    await _pump(t, _FakePicker(null));
    expect(find.byKey(PhoneField.pickContactKey), findsOneWidget);
    expect(find.byTooltip(PhoneField.pickContactLabel), findsOneWidget);
  });

  testWidgets('picked contact fills mobile (normalised) and empty name', (
    WidgetTester t,
  ) async {
    final picker = _FakePicker(
      const PickedContact(name: 'Meena Devi', rawNumber: '098450 12890'),
    );
    await _pump(t, picker);
    await t.tap(find.byKey(PhoneField.pickContactKey));
    await t.pumpAndSettle();
    expect(picker.calls, 1);
    expect(_text(t, _phone), '98450 12890');
    expect(IndianPhone.toE164(_text(t, _phone)), '+919845012890');
    expect(_text(t, _name), 'Meena Devi');
  });

  testWidgets('a typed name is not overwritten', (WidgetTester t) async {
    await _pump(
      t,
      _FakePicker(const PickedContact(name: 'Other', rawNumber: '9845012890')),
    );
    await t.enterText(find.byKey(_name), 'Ravi');
    await t.tap(find.byKey(PhoneField.pickContactKey));
    await t.pumpAndSettle();
    expect(_text(t, _name), 'Ravi');
    expect(_text(t, _phone), '98450 12890');
  });

  testWidgets('cancel changes nothing', (WidgetTester t) async {
    await _pump(t, _FakePicker(null));
    await t.tap(find.byKey(PhoneField.pickContactKey));
    await t.pumpAndSettle();
    expect(_text(t, _phone), '');
    expect(_text(t, _name), '');
  });

  testWidgets('invalid picked number shows the validation error', (
    WidgetTester t,
  ) async {
    await _pump(
      t,
      _FakePicker(
        const PickedContact(name: null, rawNumber: '+44 20 7946 0958'),
      ),
    );
    await t.tap(find.byKey(PhoneField.pickContactKey));
    await t.pumpAndSettle();
    expect(find.text(IndianPhone.invalidMessage), findsOneWidget);
    // The empty name is not flagged just because a number was picked.
    expect(find.text("Enter the staff member's name."), findsNothing);
  });

  testWidgets('picker failure shows a snackbar, no crash', (
    WidgetTester t,
  ) async {
    await _pump(
      t,
      _FakePicker(
        null,
        error: const ContactPickerException(ContactPickerErrorCode.queryFailed),
      ),
    );
    await t.tap(find.byKey(PhoneField.pickContactKey));
    await t.pump();
    expect(find.text(contactUnreadableMessage), findsOneWidget);
  });
}
