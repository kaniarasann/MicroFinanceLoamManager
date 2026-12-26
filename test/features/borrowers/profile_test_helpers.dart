import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Helpers for the v2 Borrower profile (Sprint 6 Task 14): content moved
/// into tabs, the ⋮ action-bar menu and the speed-dial FAB.

Key _k(String v) => ValueKey<String>(v);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Selects the profile tab labelled [label] (Loans, Promises, Files,
/// Details).
Future<void> openProfileTab(WidgetTester tester, String label) async {
  final tab = find.descendant(
    of: find.byKey(_k('profile_tabs')),
    matching: find.text(label),
  );
  await tester.ensureVisible(tab.first);
  await _settle(tester);
  await tester.tap(tab.first);
  await _settle(tester);
}

/// Taps a profile action keyed [key]: the header's round Call / WhatsApp
/// buttons (`borrower_call`, `borrower_whatsapp`, both roles) or the
/// owner's extended New loan FAB (`borrower_new_loan`; S6 owner feedback,
/// Stitch 407544ab).
Future<void> tapProfileAction(WidgetTester tester, String key) async {
  final f = find.byKey(_k(key));
  await tester.ensureVisible(f);
  await _settle(tester);
  await tester.tap(f);
  await _settle(tester);
}

/// Opens the action bar's ⋮ menu.
Future<void> openProfileMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(_k('borrower_menu')));
  await _settle(tester);
}

/// Opens the ⋮ menu and taps the item keyed [key].
Future<void> tapProfileMenuItem(WidgetTester tester, String key) async {
  await openProfileMenu(tester);
  await tester.tap(find.byKey(_k(key)));
  await _settle(tester);
}

/// Expands a collapsed Loans-tab section (`closed_section`,
/// `cancelled_section`, `ledger_section`) by tapping its header.
Future<void> expandProfileSection(WidgetTester tester, String key) async {
  final header = find.descendant(
    of: find.byKey(_k(key)),
    matching: find.byType(InkWell),
  );
  await tester.ensureVisible(header.first);
  await _settle(tester);
  await tester.tap(header.first);
  await tester.pumpAndSettle();
}
