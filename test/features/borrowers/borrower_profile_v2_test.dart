import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/standing_pill.dart';

import '../../helpers/menu_bounds.dart';
import 'borrower_test_support.dart';
import 'borrowers_screen_test.dart' show k, pumpBorrowers, pumpFrames;
import 'profile_test_helpers.dart';

/// Sprint 6 Task 14 (with the S6 owner-feedback rework, Stitch
/// `407544ab`): the compact Borrower profile. A header card (name with round
/// Call / WhatsApp buttons, phone, Total outstanding beside Active loans and
/// the standing pill, and the Reliability row), the Loans / Promises / Files
/// / Details tabs, the sticky action bar with its one ⋮ menu, and the
/// owner's extended "New loan" FAB, at compact and expanded widths, for
/// owners and collectors.
Future<void> _open(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(k('borrower_row_$id')));
  await tester.pumpAndSettle();
  await pumpFrames(tester);
}

Future<void> _closeMenu(WidgetTester tester) async {
  await tester.tapAt(Offset.zero);
  await pumpFrames(tester);
}

void main() {
  headerAlignmentTests();
  for (final width in <double>[400, 1200]) {
    final w = width.toInt();

    testWidgets('owner: header, tabs, combined primary and the ⋮ items @$w', (
      WidgetTester tester,
    ) async {
      await pumpBorrowers(tester, width: width, seed: listFixture());
      await _open(tester, 'b1');
      final header = find.byKey(k('borrower_summary_header'));
      expect(find.text('Anita Sharma'), findsWidgets);
      expect(find.text('Total outstanding'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(k('borrower_active_count'))).data,
        '2 active loans',
      );
      // Reliability is a row inside the header card, not a card of its own.
      expect(
        find.descendant(
          of: header,
          matching: find.byKey(k('reliability_card')),
        ),
        findsOneWidget,
      );
      for (final key in <String>['borrower_call', 'borrower_whatsapp']) {
        expect(
          find.descendant(of: header, matching: find.byKey(k(key))),
          findsOneWidget,
          reason: key,
        );
      }
      for (final tab in <String>['Loans', 'Promises', 'Files', 'Details']) {
        expect(
          find.descendant(
            of: find.byKey(k('profile_tabs')),
            matching: find.text(tab),
          ),
          findsOneWidget,
          reason: tab,
        );
      }
      // Closed loans and the Ledger share one card.
      final history = find.byKey(k('loan_history_card'));
      for (final key in <String>['closed_section', 'ledger_section']) {
        expect(
          find.descendant(of: history, matching: find.byKey(k(key))),
          findsOneWidget,
          reason: key,
        );
      }
      // Two eligible loans: the combined payment is the one filled action.
      expect(find.text('Record payment · 2 loans'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(k('borrower_action_bar')),
          matching: find.byType(FilledButton),
        ),
        findsOneWidget,
      );

      await openProfileMenu(tester);
      for (final key in <String>[
        'borrower_promise',
        'borrower_edit',
        'borrower_archive',
        'borrower_add_attachment',
      ]) {
        expect(find.byKey(k(key)), findsOneWidget, reason: key);
      }
      // No location saved: no Directions.
      expect(find.byKey(k('borrower_directions_menu')), findsNothing);
      await _closeMenu(tester);
    });

    testWidgets('header Call / WhatsApp fire tel: and wa.me (both roles) @$w', (
      WidgetTester tester,
    ) async {
      for (final role in Role.values) {
        final launches = LaunchLog();
        await pumpBorrowers(
          tester,
          width: width,
          role: role,
          seed: listFixture(),
          launches: launches,
        );
        await _open(tester, 'b1');
        final call = tester.widget<IconButton>(find.byKey(k('borrower_call')));
        expect(call.tooltip, 'Call');
        final wa = tester.widget<IconButton>(
          find.byKey(k('borrower_whatsapp')),
        );
        expect(wa.tooltip, 'WhatsApp');
        expect(
          tester.getSize(find.byKey(k('borrower_call'))).height,
          greaterThanOrEqualTo(48),
        );
        await tapProfileAction(tester, 'borrower_call');
        expect(launches.launched.last.toString(), 'tel:+919845012890');
        await tapProfileAction(tester, 'borrower_whatsapp');
        expect(launches.launched.last.host, 'wa.me');
        expect(launches.launched, hasLength(2), reason: role.name);
      }
    });

    testWidgets('owner: the FAB is Add loan only, sits in the profile pane '
        'above the bar and never covers the last card @$w', (
      WidgetTester tester,
    ) async {
      await pumpBorrowers(tester, width: width, seed: listFixture());
      await _open(tester, 'b1');
      // A short window, so the profile scrolls.
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpAndSettle();
      final fabFinder = find.byKey(k('borrower_new_loan'));
      expect(fabFinder, findsOneWidget);
      expect(
        find.descendant(of: fabFinder, matching: find.text('Add loan')),
        findsOneWidget,
      );
      expect(find.byKey(k('speed_dial_scrim')), findsNothing);
      final fab = tester.getRect(fabFinder);
      final bar = tester.getRect(find.byKey(k('borrower_action_bar')));
      expect(fab.bottom, lessThanOrEqualTo(bar.top));
      expect(fab.right, lessThan(width));
      if (width >= 840) {
        // Anchored in the 60% detail pane, not over the list.
        expect(fab.left, greaterThan(width * 0.4));
      }
      // Scrolled to the end, the last card ends above the FAB.
      final scroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(k('borrower_profile_b1')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      scroll.position.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final last = tester.getRect(find.byKey(k('recent_receipts')));
      expect(last.bottom, lessThanOrEqualTo(fab.top));
      await tester.tap(fabFinder);
      await tester.pumpAndSettle();
      expect(find.byKey(k('contract_new_b1')), findsOneWidget);
    });

    testWidgets('the ⋮ menu keeps 16dp off the right screen edge @$w', (
      WidgetTester tester,
    ) async {
      await pumpBorrowers(tester, width: width, seed: listFixture());
      await _open(tester, 'b1');
      await openProfileMenu(tester);
      final item = find.byKey(k('borrower_add_attachment'));
      // The menu panel: the nearest Material holding more than this item.
      final itemRect = tester.getRect(item);
      final r = find
          .ancestor(of: item, matching: find.byType(Material))
          .evaluate()
          .map(
            (Element e) => tester.getRect(
              find.byElementPredicate((Element x) => identical(x, e)),
            ),
          )
          .firstWhere((Rect m) => m.height > itemRect.height + 1);
      expect(width - r.right, greaterThanOrEqualTo(16));
      await _closeMenu(tester);
    });

    testWidgets('Promise to pay asks which loan, then opens the sheet @$w', (
      WidgetTester tester,
    ) async {
      await pumpBorrowers(tester, width: width, seed: listFixture());
      await _open(tester, 'b1');
      await tapProfileMenuItem(tester, 'borrower_promise');
      if (find.byKey(k('loan_picker')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(k('loan_pick_c1')));
        await tester.pumpAndSettle();
      }
      expect(find.text('Promise to pay'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('single loan: Record payment opens that loan @$w', (
      WidgetTester tester,
    ) async {
      await pumpBorrowers(tester, width: width, seed: listFixture());
      await _open(tester, 'b2');
      expect(find.byKey(k('combined_payment_button')), findsNothing);
      await tester.tap(find.byKey(k('profile_record_payment')));
      await tester.pumpAndSettle();
      expect(find.byKey(k('contract_pay_c4')), findsOneWidget);
    });

    testWidgets('no active loan: owner gets New loan as the primary @$w', (
      WidgetTester tester,
    ) async {
      await pumpBorrowers(tester, width: width, seed: listFixture());
      await _open(tester, 'b3');
      await openProfileTab(tester, 'Promises');
      expect(find.byKey(k('borrower_promises_empty')), findsOneWidget);
      await tester.tap(find.byKey(k('profile_new_loan')));
      await tester.pumpAndSettle();
      expect(find.byKey(k('contract_new_b3')), findsOneWidget);
    });

    testWidgets('no active loan: Archive asks first (owner) @$w', (
      WidgetTester tester,
    ) async {
      await pumpBorrowers(tester, width: width, seed: listFixture());
      await _open(tester, 'b3');
      await tapProfileMenuItem(tester, 'borrower_archive');
      await tester.pumpAndSettle();
      expect(find.text('Archive Meena Iyer?'), findsOneWidget);
      expect(find.byKey(k('archive_confirm')), findsOneWidget);
    });

    testWidgets('collector: header Call / WhatsApp, no FAB, no owner items '
        '@$w', (WidgetTester tester) async {
      await pumpBorrowers(
        tester,
        width: width,
        role: Role.collector,
        seed: listFixture(),
      );
      await _open(tester, 'b1');
      expect(find.text('Record payment · 2 loans'), findsOneWidget);
      expect(find.byKey(k('borrower_call')), findsOneWidget);
      expect(find.byKey(k('borrower_whatsapp')), findsOneWidget);
      expect(find.byKey(k('borrower_new_loan')), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      await openProfileMenu(tester);
      for (final key in <String>[
        'borrower_existing_loan',
        'borrower_edit',
        'borrower_archive',
      ]) {
        expect(find.byKey(k(key)), findsNothing, reason: key);
      }
      expect(find.byKey(k('borrower_promise')), findsOneWidget);
      expect(find.byKey(k('borrower_add_attachment')), findsOneWidget);
      await _closeMenu(tester);
    });

    testWidgets('collector with no active loan: no action bar, Call stays '
        '@$w', (WidgetTester tester) async {
      await pumpBorrowers(
        tester,
        width: width,
        role: Role.collector,
        seed: listFixture(),
      );
      await _open(tester, 'b3');
      expect(find.byKey(k('borrower_action_bar')), findsNothing);
      expect(find.byKey(k('profile_new_loan')), findsNothing);
      expect(find.byKey(k('borrower_call')), findsOneWidget);
      // Set location stays in Details for every member.
      await openProfileTab(tester, 'Details');
      expect(find.byKey(k('borrower_set_location')), findsOneWidget);
    });
  }

  for (final width in <double>[360, 1200]) {
    for (final role in Role.values) {
      testWidgets('${width.toInt()}dp × 1.3 (${role.name}): header, loan '
          'card, every tab, the reliability row and the menu fit', (
        WidgetTester tester,
      ) async {
        await pumpBorrowers(
          tester,
          width: width,
          role: role,
          seed: listFixture(),
          textScale: 1.3,
        );
        await _open(tester, 'b1');
        expect(tester.takeException(), isNull);
        // The ⋮ button and the header icons stay inside the screen.
        final menu = tester.getRect(find.byKey(k('borrower_menu')));
        expect(menu.right, lessThanOrEqualTo(width));
        final wa = tester.getRect(find.byKey(k('borrower_whatsapp')));
        final header = tester.getRect(find.byKey(k('borrower_summary_header')));
        expect(wa.right, lessThanOrEqualTo(header.right - 8));
        // The loan card's Record button stays inside its card.
        final card = tester.getRect(find.byKey(k('contract_card_c1')));
        final record = tester.getRect(find.byKey(k('record_c1')));
        expect(record.right, lessThanOrEqualTo(card.right));
        await tester.ensureVisible(find.byKey(k('reliability_toggle')));
        await tester.tap(find.byKey(k('reliability_toggle')));
        await pumpFrames(tester);
        expect(tester.takeException(), isNull, reason: 'reliability');
        for (final tab in <String>['Promises', 'Files', 'Details', 'Loans']) {
          await openProfileTab(tester, tab);
          expect(tester.takeException(), isNull, reason: tab);
        }
        await expandProfileSection(tester, 'closed_section');
        await expandProfileSection(tester, 'ledger_section');
        expect(tester.takeException(), isNull);
        await openProfileMenu(tester);
        expect(tester.takeException(), isNull);
        await _closeMenu(tester);
      });
    }
  }

  // Attempt 4: the ⋮ panel stays inside 16dp of BOTH screen edges on
  // phones (it used to run off the left at 360-412dp) and tablets.
  for (final (width, scale) in menuBoundsSizes) {
    testWidgets('owner ⋮ menu inside both 16dp edges @$width ×$scale', (
      WidgetTester tester,
    ) async {
      await pumpBorrowers(
        tester,
        width: width,
        seed: listFixture(),
        textScale: scale,
      );
      await _open(tester, 'b1');
      await openProfileMenu(tester);
      expect(tester.takeException(), isNull);
      expectMenuInsideScreen(tester, width, 'profile @$width ×$scale');
      expect(find.byKey(k('borrower_edit')), findsOneWidget);
      await _closeMenu(tester);
    });
  }
}

/// Owner feedback (live S.P. Finance): the "N active loans" line and its
/// standing pill sit flush with the header's right edge (under the WhatsApp
/// button) and top-aligned with "Total outstanding", never floating.
void headerAlignmentTests() {
  for (final (double width, double scale) in <(double, double)>[
    (412, 1),
    (360, 1),
    (360, 1.3),
  ]) {
    testWidgets('active-loan count and pill end at the header edge '
        '@${width.toInt()} ×$scale', (WidgetTester tester) async {
      await pumpBorrowers(
        tester,
        width: width,
        seed: listFixture(),
        textScale: scale,
      );
      await _open(tester, 'b1');
      final edge = tester.getRect(find.byKey(k('borrower_whatsapp'))).right;
      final count = tester.getRect(find.byKey(k('borrower_active_count')));
      final header = find.byKey(k('borrower_summary_header'));
      final pill = tester.getRect(
        find.descendant(of: header, matching: find.byType(StandingPill)),
      );
      expect(count.right, moreOrLessEquals(edge, epsilon: 0.5));
      expect(pill.right, moreOrLessEquals(edge, epsilon: 0.5));
      final label = tester.getRect(find.text('Total outstanding'));
      expect(count.top, moreOrLessEquals(label.top, epsilon: 0.5));
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('the profile shows one Add loan action and no Existing loan '
      'item', (WidgetTester tester) async {
    await pumpBorrowers(tester, width: 400, seed: listFixture());
    await _open(tester, 'b1');
    final fab = find.byKey(k('borrower_new_loan'));
    expect(
      find.descendant(of: fab, matching: find.text('Add loan')),
      findsOneWidget,
    );
    expect(find.text('New loan'), findsNothing);
    await openProfileMenu(tester);
    expect(find.byKey(k('borrower_existing_loan')), findsNothing);
    expect(find.text('Onboard existing loan'), findsNothing);
    await _closeMenu(tester);
  });
}
