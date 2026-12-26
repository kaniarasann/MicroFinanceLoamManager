import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/widgets/notice_stack.dart';

/// Loan detail (UX redesign Task 12) helpers: the content that used to be
/// on one long page now sits behind tabs, the notice stack's "n more" row,
/// the ⋮ menu and the "How this loan works" section.

Key _k(String v) => ValueKey<String>(v);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Selects the Loan detail tab labelled [label] (Overview, Schedule,
/// History or Files).
Future<void> openLoanTab(WidgetTester tester, String label) async {
  final tab = find
      .descendant(of: find.byKey(_k('loan_tabs')), matching: find.text(label))
      .first;
  await tester.ensureVisible(tab);
  await tester.pump();
  await tester.tap(tab);
  await _settle(tester);
}

/// Shows every notice of the stack (taps "n more notices" if present).
Future<void> expandNotices(WidgetTester tester) async {
  final more = find.textContaining(RegExp(r'^\d+ more notices?$'));
  if (more.evaluate().isEmpty) return;
  await tester.ensureVisible(more.first);
  await tester.pump();
  await tester.tap(more.first);
  await _settle(tester);
}

/// The texts of the notices currently in the stack, without expanding.
bool noticeStackCollapsed() =>
    find.text(NoticeStack.fewerLabel).evaluate().isEmpty &&
    find.textContaining(RegExp(r'more notices?$')).evaluate().isNotEmpty;

/// Opens the loan ⋮ (the action bar overflow; the only loan menu).
Future<void> openLoanMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(_k('action_bar_overflow')));
  await tester.pumpAndSettle();
}

/// Opens Overview › "How this loan works".
Future<void> openHowItWorks(WidgetTester tester) async {
  await openLoanTab(tester, 'Overview');
  final section = find.text('How this loan works');
  await tester.ensureVisible(section);
  await tester.pump();
  await tester.tap(section);
  await _settle(tester);
}

/// Closes an open popup menu (taps its modal barrier).
Future<void> closeLoanMenu(WidgetTester tester) async {
  await tester.tapAt(const Offset(1, 1));
  await tester.pumpAndSettle();
}

/// The owner-only loan menu items (legacy loan-menu gates).
const List<String> ownerLoanMenuKeys = <String>[
  'menu_rename_loan',
  'menu_change_rate',
  'reverse_opening_balance',
  'cancel_onboarded_loan',
  'cancel_loan',
  'menu_rollover',
  'menu_reverse_payment',
  'menu_interest_actions',
];

/// Opens the ⋮ and checks none of [ownerLoanMenuKeys] is offered (the
/// menu itself stays: "Add attachment" is for every member).
Future<void> expectNoOwnerLoanActions(WidgetTester tester) async {
  await openLoanMenu(tester);
  for (final key in ownerLoanMenuKeys) {
    expect(find.byKey(_k(key)), findsNothing, reason: key);
  }
  await closeLoanMenu(tester);
}

/// Opens the ⋮ and taps the loan action keyed [key].
Future<void> tapLoanAction(WidgetTester tester, String key) async {
  await openLoanMenu(tester);
  await tester.tap(find.byKey(_k(key)));
  await tester.pumpAndSettle();
}

/// Whether the ⋮ offers the action keyed [key] (opens and closes it).
Future<bool> loanMenuHas(WidgetTester tester, String key) async {
  await openLoanMenu(tester);
  final has = find.byKey(_k(key)).evaluate().isNotEmpty;
  await closeLoanMenu(tester);
  return has;
}
