import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/platform/contact_picker.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/borrower_picker_sheet.dart';

import '../../helpers/step_flow_driver.dart';
import 'contract_test_support.dart';
import 'contract_widget_harness.dart';

/// Returns [next]: a [PickedContact], null for cancel, or an exception.
final class _FakeContactPicker implements ContactPicker {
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

LedgerSeed _two() => LedgerSeed()
  ..borrowers.add(anita())
  ..borrowers.add(borrowerDoc('b2', 'Ravi Kumar', '+919900112233'));

Finder _inSheet(String text) => find.descendant(
  of: find.byKey(const ValueKey<String>('borrower_picker')),
  matching: find.text(text),
);

Future<_FakeContactPicker> _openSheet(WidgetTester tester) async {
  final picker = _FakeContactPicker();
  await pumpContracts(
    tester,
    initial: '/contracts/new',
    seed: _two(),
    extraOverrides: <Override>[contactPickerProvider.overrideWithValue(picker)],
  );
  await showStep(tester, 'borrower');
  await tester.tap(find.byKey(const ValueKey<String>('borrower_change')));
  await tester.pumpAndSettle();
  return picker;
}

void main() {
  testWidgets('Choose borrower: search by a phone-book contact', (
    WidgetTester tester,
  ) async {
    final picker = await _openSheet(tester);
    final button = find.byKey(BorrowerPickerSheet.searchContactKey);
    expect(button, findsOneWidget);
    expect(find.byTooltip('Search by a contact'), findsOneWidget);

    // A raw contact number (0 prefix, dashes) is normalised and searched.
    picker.next = const PickedContact(name: 'Ravi', rawNumber: '099001-12233');
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('99001 12233'), findsOneWidget); // in the search field
    expect(_inSheet('Ravi Kumar'), findsOneWidget);
    expect(_inSheet('Anita Sharma'), findsNothing);

    // Typed: the button becomes Clear.
    expect(button, findsNothing);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(_inSheet('Anita Sharma'), findsOneWidget);
    expect(_inSheet('Ravi Kumar'), findsOneWidget);

    // Picking the match returns it to the form.
    picker.next = const PickedContact(
      name: 'Ravi',
      rawNumber: '+91 99001 12233',
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(_inSheet('Ravi Kumar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('borrower_picker')), findsNothing);
    expect(find.text('Ravi Kumar'), findsWidgets);
  });

  testWidgets('Choose borrower: cancel keeps the list; a failure explains', (
    WidgetTester tester,
  ) async {
    final picker = await _openSheet(tester);
    final button = find.byKey(BorrowerPickerSheet.searchContactKey);

    picker.next = null;
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(picker.calls, 1);
    expect(_inSheet('Anita Sharma'), findsOneWidget);
    expect(_inSheet('Ravi Kumar'), findsOneWidget);

    picker.next = const ContactPickerException(
      ContactPickerErrorCode.queryFailed,
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(contactUnreadableMessage), findsOneWidget);
    expect(_inSheet('Anita Sharma'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
