// UX redesign Sprint 6: Tester gap tests for the rebuilt Record payment
// (Task 13), Borrower profile (Task 14) and the Loan detail single ⋮
// (Sprint 5 gate change). D3, D4, D6–D8.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/gestures.dart' show HitTestEntry;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart'
    show FontLoader, LogicalKeyboardKey, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_form.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_location_row.dart';

import '../features/borrowers/borrower_test_support.dart' as bt;
import '../features/borrowers/borrowers_screen_test.dart'
    as bs
    show pumpBorrowers, pumpFrames;
import '../features/borrowers/profile_test_helpers.dart';
import '../features/contracts/contract_test_support.dart' as cs;
import '../features/contracts/contract_widget_harness.dart' as ch;
import '../features/contracts/interest_widget_harness.dart' as iw;
import '../features/contracts/loan_detail_test_helpers.dart';
import '../features/payments/payment_widget_harness.dart' as ph;

Key k(String v) => ValueKey<String>(v);

// ---- shared helpers --------------------------------------------------------

Future<int> _count(WidgetTester t, FakeFirebaseFirestore db, String col) async {
  final q = await t.runAsync(
    () => db.collection('companies/${bt.kCid}/$col').get(),
  );
  return q!.docs.length;
}

bool _onScreen(WidgetTester t, String key, Size screen) {
  final r = t.getRect(find.byKey(k(key)));
  final s = Offset.zero & screen;
  return s.contains(r.topLeft) &&
      s.contains(r.bottomRight - const Offset(0.1, 0.1));
}

double _bodyScroll(WidgetTester t) => t
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(k('record_payment_body')),
            matching: find.byType(Scrollable),
          )
          .first,
    )
    .position
    .pixels;

bool _saveEnabled(WidgetTester t) =>
    t.widget<FilledButton>(find.byKey(k('pay_confirm'))).onPressed != null;

/// Every Text / RichText / Icon drawn inside a bordered card (a Material
/// with a bordered RoundedRectangleBorder, i.e. AppCard) keeps at least
/// [min] dp from the card's left and right edges.
List<String> _rowInsetViolations(WidgetTester t, {double min = 8}) {
  final out = <String>[];
  final cards = find.byWidgetPredicate((Widget w) {
    if (w is! Material) return false;
    final s = w.shape;
    return s is RoundedRectangleBorder && s.side != BorderSide.none;
  });
  for (final card in cards.evaluate()) {
    final box = card.renderObject;
    if (box is! RenderBox || !box.hasSize || !box.attached) continue;
    final cr = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    // Skip cards that are not laid out on stage (offstage / zero-size).
    // Skip small tiles and chips (mode cards, pills): not card rows.
    if (cr.width < 160) continue;
    final inner = find.descendant(
      of: find.byElementPredicate((Element e) => identical(e, card)),
      matching: find.byWidgetPredicate(
        (Widget w) => w is RichText || w is Icon,
      ),
    );
    for (final e in inner.evaluate()) {
      final rb = e.renderObject;
      if (rb is! RenderBox || !rb.hasSize || rb.size.width == 0) continue;
      final r = MatrixUtils.transformRect(
        rb.getTransformTo(null),
        Offset.zero & rb.size,
      );
      if (r.left - cr.left < min - 0.5 || cr.right - r.right < min - 0.5) {
        final label = e.widget is RichText
            ? (e.widget as RichText).text.toPlainText()
            : 'Icon ${(e.widget as Icon).icon}';
        var ctx = '';
        card.visitAncestorElements((Element a) {
          final kk = a.widget.key;
          if (kk is ValueKey<String>) {
            ctx = kk.value;
            return false;
          }
          return true;
        });
        out.add(
          '[$ctx ${(card.widget as Material).type} '
          'card=${cr.width.toStringAsFixed(0)}@${cr.left.toStringAsFixed(0)}] '
          '"$label" left=${(r.left - cr.left).toStringAsFixed(1)} '
          'right=${(cr.right - r.right).toStringAsFixed(1)}',
        );
      }
    }
  }
  return out;
}

Future<void> _openProfile(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(k('borrower_row_$id')));
  await tester.pumpAndSettle();
  await bs.pumpFrames(tester);
}

Future<void> _closePopup(WidgetTester tester) async {
  await tester.tapAt(Offset.zero);
  await bs.pumpFrames(tester);
}

/// listFixture() with b2 (Ravi Kumar, one loan c4) given a saved location.
bt.LedgerSeed _withLocation() {
  final seed = bt.listFixture();
  final i = seed.borrowers.indexWhere((Borrower b) => b.id == 'b2');
  seed.borrowers[i] = seed.borrowers[i].copyWith(
    location: BorrowerLocation(
      lat: 13.0827,
      lng: 80.2707,
      accuracyM: 12,
      capturedAt: DateTime.utc(2023, 11, 1),
      capturedBy: bt.kOwnerUid,
      capturedByName: 'Ravi',
    ),
  );
  return seed;
}

/// The Stitch loan c1 with [status] (a standard, non-onboarded loan).
bt.LedgerSeed _stitchWith(ContractStatus status) {
  final seed = cs.stitchSeed();
  seed.contracts[0] = seed.contracts[0].copyWith(status: status);
  return seed;
}

Future<Set<String>> _loanMenuKeys(WidgetTester tester) async {
  await openLoanMenu(tester);
  final keys = <String>{
    for (final e
        in find
            .byWidgetPredicate(
              (Widget w) =>
                  (w is PopupMenuItem || w is MenuItemButton) &&
                  w.key is ValueKey<String>,
            )
            .evaluate())
      (e.widget.key! as ValueKey<String>).value,
  };
  await closeLoanMenu(tester);
  return keys;
}

void _expectNoAppBarMenu() {
  final bar = find.byType(AppBar);
  expect(
    find.descendant(of: bar, matching: find.byType(PopupMenuButton<Object?>)),
    findsNothing,
  );
  expect(
    find.descendant(of: bar, matching: find.byIcon(Icons.more_vert)),
    findsNothing,
  );
  expect(find.byKey(k('contract_menu')), findsNothing);
}

void main() {
  // ==========================================================================
  group('Record payment (Task 13)', () {
    testWidgets('R1 interest loan 360×640 ×1 and ×1.3: Save on screen, '
        'body unscrolled', (WidgetTester t) async {
      for (final scale in <double>[1, 1.3]) {
        await iw.pumpInterest(
          t,
          contract: iw.interestLoan(),
          today: iw.day(2026, 12, 28),
          txs: iw.referenceTxs(),
          initial: '/contracts/c1/pay',
          width: 360,
          height: 640,
          textScale: scale,
        );
        expect(t.takeException(), isNull, reason: '×$scale');
        expect(
          _onScreen(t, 'pay_confirm', const Size(360, 640)),
          isTrue,
          reason: '×$scale',
        );
        if (scale == 1) {
          expect(_onScreen(t, 'pay_amount', const Size(360, 640)), isTrue);
        }
        expect(_bodyScroll(t), 0, reason: '×$scale');
      }
    });

    testWidgets('R2 upfront 360×640 ×1.3: Save hit-testable and above the '
        'fold even with More options open', (WidgetTester t) async {
      await ph.pumpPayments(t, width: 360, height: 640, textScale: 1.3);
      await ph.openMoreOptions(t);
      expect(t.takeException(), isNull);
      expect(_onScreen(t, 'pay_confirm', const Size(360, 640)), isTrue);
      final button = find.byKey(k('pay_confirm'));
      final target = t.renderObject(button);
      final hit = t.hitTestOnBinding(t.getCenter(button));
      expect(
        hit.path.any((HitTestEntry e) => identical(e.target, target)),
        isTrue,
      );
    });

    testWidgets('R3 one payment = one transaction + exactly one activity '
        'doc', (WidgetTester t) async {
      final db = await ph.pumpPayments(t);
      final tx0 = await _count(t, db, 'transactions');
      final act0 = await _count(t, db, 'activity');
      await ph.tapKey(t, 'chip_full');
      await ph.tapKey(t, 'pay_confirm');
      await ph.settleWrites(t);
      expect(find.byKey(k('receipt_panel')), findsOneWidget);
      expect(await _count(t, db, 'transactions'), tx0 + 1);
      expect(await _count(t, db, 'activity'), act0 + 1);
    });

    testWidgets('R4 waiver close (owner, via More options): exactly one '
        'activity doc', (WidgetTester t) async {
      final db = await ph.pumpPayments(t);
      final act0 = await _count(t, db, 'activity');
      final tx0 = await _count(t, db, 'transactions');
      await ph.tapKey(t, 'chip_close');
      await ph.tapKey(t, 'waive_toggle');
      await ph.typeInto(t, 'pay_amount', '60000');
      await ph.typeInto(t, 'waive_reason', 'Early closure');
      expect(_saveEnabled(t), isTrue);
      await ph.tapKey(t, 'pay_confirm');
      await ph.settleWrites(t);
      expect(find.byKey(k('receipt_panel')), findsOneWidget);
      expect(await _count(t, db, 'activity'), act0 + 1);
      // Cash payment + waiver.
      expect(await _count(t, db, 'transactions'), tx0 + 2);
    });

    testWidgets('R5 invalid amounts (over outstanding, empty): a Save tap '
        'writes nothing', (WidgetTester t) async {
      final db = await ph.pumpPayments(t, width: 360, height: 640);
      final tx0 = await _count(t, db, 'transactions');
      final act0 = await _count(t, db, 'activity');
      for (final bad in <String>['64001', '']) {
        await ph.typeInto(t, 'pay_amount', bad);
        expect(_saveEnabled(t), isFalse, reason: "'$bad'");
        await t.tap(find.byKey(k('pay_confirm')), warnIfMissed: false);
        await ph.settleWrites(t);
        expect(find.byKey(k('receipt_panel')), findsNothing);
      }
      expect(await _count(t, db, 'transactions'), tx0);
      expect(await _count(t, db, 'activity'), act0);
    });

    testWidgets('R6 360×640: a hidden waiver-reason error opens More options '
        'and the field is scrolled on screen above the Save bar', (
      WidgetTester t,
    ) async {
      final db = await ph.pumpPayments(t, width: 360, height: 640);
      final act0 = await _count(t, db, 'activity');
      await ph.tapKey(t, 'chip_close');
      await ph.tapKey(t, 'waive_toggle');
      await ph.typeInto(t, 'pay_amount', '60000');
      // Collapse More options again.
      final header = find
          .descendant(
            of: find.byKey(k('more_options')),
            matching: find.byType(InkWell),
          )
          .first;
      await t.ensureVisible(header);
      await t.pump();
      await t.tap(header);
      await ph.pumpFrames(t);
      expect(ph.isHiddenOffstage('waive_reason'), isTrue);
      await t.tap(find.byKey(k('pay_confirm')), warnIfMissed: false);
      await ph.pumpFrames(t);
      await t.pumpAndSettle();
      expect(find.byKey(k('waive_reason')), findsOneWidget);
      // The body scrolled (the reveal ran) but not far enough: it was
      // clamped while More options was still animating open.
      expect(_bodyScroll(t), greaterThan(0));
      final field = t.getRect(find.byKey(k('waive_reason')));
      final saveBarTop = t.getRect(find.byKey(k('pay_confirm'))).top;
      expect(field.top, greaterThanOrEqualTo(0));
      expect(field.bottom, lessThanOrEqualTo(saveBarTop));
      expect(find.text('Enter a reason for the waiver.'), findsOneWidget);
      expect(await _count(t, db, 'activity'), act0);
    });

    testWidgets('R10 attempt 2: the sheet disposed while a reveal is pending '
        '(before the animation end and the fallback timer) throws nothing', (
      WidgetTester t,
    ) async {
      await ph.pumpPayments(t, width: 360, height: 640);
      await ph.tapKey(t, 'chip_close');
      await ph.tapKey(t, 'waive_toggle');
      await ph.typeInto(t, 'pay_amount', '60000');
      final header = find
          .descendant(
            of: find.byKey(k('more_options')),
            matching: find.byType(InkWell),
          )
          .first;
      await t.ensureVisible(header);
      await t.pump();
      await t.tap(header);
      await ph.pumpFrames(t);
      expect(ph.isHiddenOffstage('waive_reason'), isTrue);
      await t.tap(find.byKey(k('pay_confirm')), warnIfMissed: false);
      // One frame: the section starts opening, the reveal is pending.
      await t.pump();
      await t.pumpWidget(const SizedBox());
      // Past the 3 × expand fallback: a live timer or a setState after
      // dispose would fail here (or as a pending-timer error).
      await t.pump(const Duration(seconds: 2));
      expect(t.takeException(), isNull);
    });

    testWidgets('R7 More options starts open only on a roomy window '
        '(≥ 600 wide and ≥ 720 tall)', (WidgetTester t) async {
      for (final (w, h, open) in <(double, double, bool)>[
        (1200, 800, true),
        (1200, 700, false),
        (400, 2400, false),
      ]) {
        await ph.pumpPayments(t, width: w, height: h);
        expect(
          find.byKey(k('pay_reference')).evaluate().isNotEmpty,
          open,
          reason: '$w×$h',
        );
        expect(t.takeException(), isNull);
      }
    });

    testWidgets('R8 owner reaches waiver, settle and roll over; collector '
        'reaches none of the owner-only entries', (WidgetTester t) async {
      await ph.pumpPayments(t);
      await ph.tapKey(t, 'chip_close');
      expect(
        find.byKey(k('waive_toggle'), skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.byKey(k('rollover_card'), skipOffstage: false),
        findsOneWidget,
      );
      await ph.pumpPayments(t, role: Role.collector);
      await ph.tapKey(t, 'chip_close');
      await ph.openMoreOptions(t);
      expect(find.byKey(k('waive_toggle'), skipOffstage: false), findsNothing);
      expect(find.byKey(k('rollover_card'), skipOffstage: false), findsNothing);
      // Collector still records the full balance.
      expect(_saveEnabled(t), isTrue);
    });

    testWidgets('R9 row insets: More options rows keep off the card edges '
        '(360 × 1.3)', (WidgetTester t) async {
      await ph.pumpPayments(t, width: 360, height: 1400, textScale: 1.3);
      await ph.openMoreOptions(t);
      await ph.tapKey(t, 'chip_close');
      expect(t.takeException(), isNull);
      expect(_rowInsetViolations(t), isEmpty);
    });
  });

  // ==========================================================================
  group('Borrower profile (Task 14)', () {
    // S6 owner feedback (Stitch 407544ab): Call / WhatsApp moved from the
    // speed dial to round header buttons (both roles), the owner FAB holds
    // New loan only, collectors have no FAB, and Reliability is a row inside
    // the header card. P1–P4 and P7 keep their intent with the new homes.
    testWidgets('P1 no New loan / Existing loan rows and no Location card '
        'above the tabs; Call / WhatsApp are header icons (owner, 400 and '
        '1200)', (WidgetTester tester) async {
      for (final width in <double>[400, 1200]) {
        await bs.pumpBorrowers(tester, width: width, seed: _withLocation());
        await _openProfile(tester, 'b2');
        final header = find.byKey(k('borrower_summary_header'));
        for (final key in <String>['borrower_call', 'borrower_whatsapp']) {
          expect(
            find.descendant(of: header, matching: find.byKey(k(key))),
            findsOneWidget,
            reason: '$key @$width',
          );
        }
        for (final key in <String>[
          'borrower_existing_loan',
          'borrower_directions_menu',
        ]) {
          expect(
            find.byKey(k(key), skipOffstage: false),
            findsNothing,
            reason: '$key @$width',
          );
        }
        // New loan is the FAB only, not a button row in the content.
        expect(
          find.descendant(
            of: find.byKey(k('borrower_profile_b2')),
            matching: find.text('New loan'),
          ),
          findsNothing,
          reason: '@$width',
        );
        expect(find.text('Existing loan'), findsNothing, reason: '@$width');
        final tabsTop = tester.getTopLeft(find.byKey(k('profile_tabs'))).dy;
        for (final e
            in find
                .byType(BorrowerLocationRow, skipOffstage: false)
                .evaluate()) {
          final box = e.renderObject! as RenderBox;
          if (!box.hasSize || !box.attached) continue;
          expect(
            box.localToGlobal(Offset.zero).dy,
            greaterThan(tabsTop),
            reason: 'location card above the tabs @$width',
          );
        }
      }
    });

    testWidgets('P2 the reliability row sits inside the header card, above '
        'the tabs (both roles)', (WidgetTester tester) async {
      for (final role in Role.values) {
        await bs.pumpBorrowers(
          tester,
          width: 400,
          role: role,
          seed: bt.listFixture(),
        );
        await _openProfile(tester, 'b1');
        final header = tester.getRect(find.byKey(k('borrower_summary_header')));
        final row = tester.getRect(find.byKey(k('reliability_card')));
        final tabs = tester.getRect(find.byKey(k('profile_tabs')));
        expect(row.top, greaterThanOrEqualTo(header.top));
        expect(row.bottom, lessThanOrEqualTo(header.bottom));
        expect(header.bottom, lessThanOrEqualTo(tabs.top));
        // About 52dp tall while collapsed.
        final toggle = tester.getSize(find.byKey(k('reliability_toggle')));
        expect(toggle.height, greaterThanOrEqualTo(48));
      }
    });

    testWidgets('P3 owner: header Call / WhatsApp act and the FAB is New loan '
        'only; collector: Call / WhatsApp, no FAB', (
      WidgetTester tester,
    ) async {
      final launches = bt.LaunchLog();
      await bs.pumpBorrowers(
        tester,
        width: 400,
        seed: bt.listFixture(),
        launches: launches,
      );
      await _openProfile(tester, 'b2');
      await tapProfileAction(tester, 'borrower_call');
      expect(launches.launched.last.scheme, 'tel');
      await tapProfileAction(tester, 'borrower_whatsapp');
      expect(launches.launched.last.host, 'wa.me');
      expect(find.byType(FloatingActionButton), findsOneWidget);
      await tapProfileAction(tester, 'borrower_new_loan');
      await tester.pumpAndSettle();
      expect(find.byKey(k('contract_new_b2')), findsOneWidget);

      final log2 = bt.LaunchLog();
      await bs.pumpBorrowers(
        tester,
        width: 400,
        role: Role.collector,
        seed: bt.listFixture(),
        launches: log2,
      );
      await _openProfile(tester, 'b2');
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byKey(k('borrower_new_loan')), findsNothing);
      expect(find.text('New loan'), findsNothing);
      await tapProfileAction(tester, 'borrower_call');
      expect(log2.launched.single.scheme, 'tel');
    });

    testWidgets('P4 360 × 1.3: the New loan FAB sits above the action bar '
        'and the primary stays tappable', (WidgetTester tester) async {
      await bs.pumpBorrowers(
        tester,
        width: 360,
        seed: bt.listFixture(),
        textScale: 1.3,
      );
      await _openProfile(tester, 'b2');
      final bar = tester.getRect(find.byKey(k('borrower_action_bar')));
      final fab = tester.getRect(find.byKey(k('borrower_new_loan')));
      expect(fab.bottom, lessThanOrEqualTo(bar.top));
      expect(find.byKey(k('speed_dial_scrim')), findsNothing);
      await tester.tap(find.byKey(k('profile_record_payment')));
      await tester.pumpAndSettle();
      expect(find.byKey(k('contract_pay_c4')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('P5 owner ⋮: Onboard opens onboarding, Edit opens the form, '
        'Archive asks first', (WidgetTester tester) async {
      await bs.pumpBorrowers(tester, width: 400, seed: bt.listFixture());
      await _openProfile(tester, 'b2');
      await tapProfileMenuItem(tester, 'borrower_edit');
      await tester.pumpAndSettle();
      expect(find.byType(BorrowerForm), findsOneWidget);

      await bs.pumpBorrowers(tester, width: 400, seed: bt.listFixture());
      await _openProfile(tester, 'b2');
      await tapProfileMenuItem(tester, 'borrower_existing_loan');
      await tester.pumpAndSettle();
      // /contracts/onboard?borrowerId=b2 (the harness's :id placeholder).
      expect(find.byKey(k('contract_detail_onboard')), findsOneWidget);

      await bs.pumpBorrowers(tester, width: 400, seed: bt.listFixture());
      // b3 has no loans (b2's active loan blocks archiving, as before).
      await _openProfile(tester, 'b3');
      await tapProfileMenuItem(tester, 'borrower_archive');
      await tester.pumpAndSettle();
      expect(find.byKey(k('archive_confirm')), findsOneWidget);
    });

    testWidgets('P6 Directions and Set / Update location for both roles; '
        'Add attachment in Files and the ⋮ for both roles', (
      WidgetTester tester,
    ) async {
      for (final role in Role.values) {
        await bs.pumpBorrowers(
          tester,
          width: 400,
          role: role,
          seed: _withLocation(),
        );
        await _openProfile(tester, 'b2');
        await openProfileMenu(tester);
        expect(
          find.byKey(k('borrower_directions_menu')),
          findsOneWidget,
          reason: role.name,
        );
        final add = tester.widget<MenuItemButton>(
          find.byKey(k('borrower_add_attachment')),
        );
        expect(add.onPressed, isNotNull, reason: role.name);
        final owner = role == Role.owner;
        for (final key in <String>[
          'borrower_existing_loan',
          'borrower_edit',
          'borrower_archive',
        ]) {
          expect(
            find.byKey(k(key)),
            owner ? findsOneWidget : findsNothing,
            reason: '$key ${role.name}',
          );
        }
        await _closePopup(tester);
        await openProfileTab(tester, 'Details');
        expect(find.byKey(k('borrower_directions')), findsOneWidget);
        expect(find.byKey(k('borrower_set_location')), findsOneWidget);
        expect(find.text('Update location'), findsOneWidget);
        await openProfileTab(tester, 'Files');
        expect(
          find.byKey(k('attachment_add')),
          findsOneWidget,
          reason: role.name,
        );
      }
    });

    testWidgets('P7 1200dp ×1.3 and 360dp ×1.3, both roles: every tab, the '
        'menu, the header icons and the FAB with no overflow', (
      WidgetTester tester,
    ) async {
      for (final width in <double>[1200, 360]) {
        for (final role in Role.values) {
          await bs.pumpBorrowers(
            tester,
            width: width,
            role: role,
            seed: _withLocation(),
            textScale: 1.3,
          );
          await _openProfile(tester, 'b2');
          expect(tester.takeException(), isNull);
          for (final tab in <String>['Promises', 'Files', 'Details', 'Loans']) {
            await openProfileTab(tester, tab);
            expect(
              tester.takeException(),
              isNull,
              reason: '$tab ${role.name} @$width',
            );
          }
          await openProfileMenu(tester);
          expect(tester.takeException(), isNull);
          await _closePopup(tester);
          final menu = tester.getRect(find.byKey(k('borrower_menu')));
          expect(menu.right, lessThanOrEqualTo(width));
          final wa = tester.getRect(find.byKey(k('borrower_whatsapp')));
          expect(wa.right, lessThanOrEqualTo(width));
          expect(
            find.byType(FloatingActionButton),
            role == Role.owner ? findsOneWidget : findsNothing,
          );
        }
      }
    });

    testWidgets('P8 row insets: Details and Loans card rows keep off the card '
        'edges (360 × 1.3)', (WidgetTester tester) async {
      final seed = _withLocation();
      final i = seed.borrowers.indexWhere((Borrower b) => b.id == 'b2');
      seed.borrowers[i] = seed.borrowers[i].copyWith(
        locality: 'Anna Nagar',
        notes: 'Shop opposite the bus stand',
      );
      await bs.pumpBorrowers(tester, width: 360, seed: seed, textScale: 1.3);
      await _openProfile(tester, 'b2');
      expect(_rowInsetViolations(tester), isEmpty, reason: 'Loans');
      await openProfileTab(tester, 'Details');
      expect(_rowInsetViolations(tester), isEmpty, reason: 'Details');
    });
  });

  // ==========================================================================
  group('Attempt 3: compact Borrower profile (Stitch 407544ab)', () {
    bt.LedgerSeed seedWith(Borrower Function(Borrower) edit) {
      final seed = bt.listFixture();
      final i = seed.borrowers.indexWhere((Borrower b) => b.id == 'b2');
      seed.borrowers[i] = edit(seed.borrowers[i]);
      return seed;
    }

    testWidgets('Q1 header Call / WhatsApp: 48dp, inside the header card, '
        'and WhatsApp works for collectors too', (WidgetTester tester) async {
      for (final role in Role.values) {
        final log = bt.LaunchLog();
        await bs.pumpBorrowers(
          tester,
          width: 360,
          role: role,
          seed: bt.listFixture(),
          launches: log,
          textScale: 1.3,
        );
        await _openProfile(tester, 'b2');
        final header = tester.getRect(find.byKey(k('borrower_summary_header')));
        for (final key in <String>['borrower_call', 'borrower_whatsapp']) {
          final r = tester.getRect(find.byKey(k(key)));
          expect(r.width, greaterThanOrEqualTo(48), reason: key);
          expect(r.height, greaterThanOrEqualTo(48), reason: key);
          expect(header.contains(r.topLeft), isTrue, reason: key);
          expect(r.right, lessThanOrEqualTo(header.right), reason: key);
        }
        await tester.tap(find.byKey(k('borrower_whatsapp')));
        await bs.pumpFrames(tester);
        expect(log.launched.single.host, 'wa.me', reason: role.name);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('Q2 no phone: Call and WhatsApp are disabled and launch '
        'nothing', (WidgetTester tester) async {
      final log = bt.LaunchLog();
      await bs.pumpBorrowers(
        tester,
        width: 400,
        seed: seedWith((Borrower b) => b.copyWith(phoneE164: '')),
        launches: log,
      );
      await _openProfile(tester, 'b2');
      for (final key in <String>['borrower_call', 'borrower_whatsapp']) {
        final button = find.descendant(
          of: find.byKey(k(key)),
          matching: find.byType(IconButton),
          matchRoot: true,
        );
        expect(
          tester.widget<IconButton>(button.first).onPressed,
          isNull,
          reason: key,
        );
        await tester.tap(find.byKey(k(key)), warnIfMissed: false);
        await bs.pumpFrames(tester);
      }
      expect(log.launched, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Q3 extra phones: Call and WhatsApp open the number picker '
        'for both roles; picking dials that number', (
      WidgetTester tester,
    ) async {
      for (final role in Role.values) {
        final log = bt.LaunchLog();
        await bs.pumpBorrowers(
          tester,
          width: 400,
          role: role,
          seed: seedWith(
            (Borrower b) => b.copyWith(
              otherPhones: const <BorrowerPhone>[
                BorrowerPhone(e164: '+919900112244', label: 'Shop'),
              ],
            ),
          ),
          launches: log,
        );
        await _openProfile(tester, 'b2');
        expect(find.textContaining('1 more'), findsOneWidget);
        for (final key in <String>['borrower_call', 'borrower_whatsapp']) {
          await tester.tap(find.byKey(k(key)));
          await tester.pumpAndSettle();
          expect(
            find.byKey(k('number_picker')),
            findsOneWidget,
            reason: '$key ${role.name}',
          );
          expect(log.launched, isEmpty);
          await tester.tap(find.byKey(k('number_picker_cancel')));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(k('borrower_call')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(k('number_pick_1')));
        await tester.pumpAndSettle();
        expect(log.launched.single.scheme, 'tel', reason: role.name);
        expect(log.launched.single.toString(), contains('9900112244'));
      }
    });

    testWidgets('Q4 Reliability expands in place inside the header card '
        '(no route change) and collapses again', (WidgetTester tester) async {
      await bs.pumpBorrowers(tester, width: 400, seed: bt.listFixture());
      await _openProfile(tester, 'b1');
      final header0 = tester.getRect(find.byKey(k('borrower_summary_header')));
      final tabs0 = tester.getRect(find.byKey(k('profile_tabs'))).top;
      await tester.tap(find.byKey(k('reliability_toggle')));
      await tester.pumpAndSettle();
      final header1 = tester.getRect(find.byKey(k('borrower_summary_header')));
      expect(header1.height, greaterThan(header0.height));
      expect(
        tester.getRect(find.byKey(k('profile_tabs'))).top,
        greaterThan(tabs0),
      );
      // Still the profile (nothing pushed), and the body is in the header.
      expect(find.byKey(k('borrower_profile_b1')), findsOneWidget);
      final body = find.descendant(
        of: find.byKey(k('borrower_summary_header')),
        matching: find.byWidgetPredicate(
          (Widget w) =>
              w.key == const ValueKey<String>('reliability_how') ||
              w.key == const ValueKey<String>('reliability_caption') ||
              w.key == const ValueKey<String>('reliability_unavailable'),
        ),
      );
      expect(body, findsWidgets);
      await tester.tap(find.byKey(k('reliability_toggle')));
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(k('borrower_summary_header'))).height,
        closeTo(header0.height, 0.5),
      );
    });

    testWidgets('Q5 360×640 owner, scrolled to the end: the last content is '
        'above the New loan FAB', (WidgetTester tester) async {
      await bs.pumpBorrowers(tester, width: 360, seed: bt.listFixture());
      tester.view.physicalSize = const Size(360, 640);
      await bs.pumpFrames(tester);
      await _openProfile(tester, 'b1');
      final list = find.byKey(k('borrower_profile_b1'));
      await tester.drag(list, const Offset(0, -6000));
      await tester.pumpAndSettle();
      final fab = tester.getRect(find.byKey(k('borrower_new_loan')));
      final listRect = tester.getRect(list);
      var lowest = 0.0;
      for (final e
          in find
              .descendant(of: list, matching: find.byType(RichText))
              .evaluate()) {
        final b = e.renderObject! as RenderBox;
        if (!b.hasSize || !b.attached) continue;
        final r = b.localToGlobal(Offset.zero) & b.size;
        if (r.top < listRect.bottom && r.bottom > lowest) lowest = r.bottom;
      }
      expect(lowest, greaterThan(0));
      expect(lowest, lessThanOrEqualTo(fab.top));
      expect(tester.takeException(), isNull);
    });

    Rect menuPanel(WidgetTester tester) {
      Rect? u;
      for (final e in find.byType(MenuItemButton).evaluate()) {
        final b = e.renderObject! as RenderBox;
        final r = b.localToGlobal(Offset.zero) & b.size;
        u = u == null ? r : u.expandToInclude(r);
      }
      return u!;
    }

    void expectLtrMenu(WidgetTester tester, double width, String where) {
      final panel = menuPanel(tester);
      for (final e in find.byType(MenuItemButton).evaluate()) {
        expect(Directionality.of(e), TextDirection.ltr, reason: where);
        final item = find.byElementPredicate((Element x) => identical(x, e));
        final icon = tester.getRect(
          find.descendant(of: item, matching: find.byType(Icon)).first,
        );
        final text = tester.getRect(
          find.descendant(of: item, matching: find.byType(Text)).first,
        );
        // Leading icon on the left, label after it, start-aligned.
        expect(icon.right, lessThanOrEqualTo(text.left), reason: where);
        expect(icon.left - panel.left, lessThan(32), reason: where);
        final para = tester.renderObject<RenderParagraph>(
          find.descendant(of: item, matching: find.byType(RichText)).first,
        );
        expect(para.textDirection, TextDirection.ltr, reason: where);
      }
      // The panel stays on screen with the 16dp reserve on both sides.
      expect(panel.left, greaterThanOrEqualTo(16), reason: '$where $panel');
      expect(
        panel.right,
        lessThanOrEqualTo(width - 16 + 0.5),
        reason: '$where $panel',
      );
    }

    testWidgets('Q6 profile ⋮ at 360 ×1.3 and 1200: 16dp from the edges, '
        'end-aligned to the button, items LTR (not mirrored)', (
      WidgetTester tester,
    ) async {
      for (final (width, scale) in <(double, double)>[
        (1200, 1),
        (400, 1),
        (360, 1),
        (360, 1.3),
      ]) {
        await bs.pumpBorrowers(
          tester,
          width: width,
          seed: bt.listFixture(),
          textScale: scale,
        );
        await _openProfile(tester, 'b2');
        final button = tester.getRect(find.byKey(k('borrower_menu')));
        await openProfileMenu(tester);
        expect(tester.takeException(), isNull);
        expectLtrMenu(tester, width, 'profile @$width');
        expect(
          menuPanel(tester).right,
          lessThanOrEqualTo(button.right + 16),
          reason: 'end-aligned @$width',
        );
        // Labels read in order (not reversed).
        expect(find.text('Edit details'), findsOneWidget);
        await _closePopup(tester);
      }
    });

    testWidgets('Q7 Loan detail ⋮ (active sticky bar and closed inline bar) '
        'at 360 ×1.3 and 1280: 16dp from the edges, items LTR', (
      WidgetTester tester,
    ) async {
      for (final (width, scale, status) in <(double, double, ContractStatus)>[
        (1280, 1, ContractStatus.active),
        (1280, 1.3, ContractStatus.closed),
        (360, 1, ContractStatus.active),
        (360, 1.3, ContractStatus.closed),
        (360, 1.3, ContractStatus.active),
      ]) {
        await ch.pumpContracts(
          tester,
          initial: '/contracts/c1',
          width: width,
          height: 2400,
          textScale: scale,
          seed: _stitchWith(status),
          today: cs.kStitchToday,
        );
        await openLoanMenu(tester);
        final where = '${status.name} @$width';
        expect(tester.takeException(), isNull, reason: where);
        expect(find.byKey(k('menu_rename_loan')), findsOneWidget);
        expectLtrMenu(tester, width, where);
        await closeLoanMenu(tester);
      }
    });

    List<String> menuOrder() => <String>[
      for (final e in find.byType(MenuItemButton).evaluate())
        (e.widget.key! as ValueKey<String>).value,
    ];

    testWidgets('Q9 attempt 4: collector profile ⋮ and a real 360×640 phone '
        '(×1, ×1.3): both edges, fully on screen vertically', (
      WidgetTester tester,
    ) async {
      for (final role in Role.values) {
        for (final scale in <double>[1, 1.3]) {
          await bs.pumpBorrowers(
            tester,
            width: 360,
            role: role,
            seed: bt.listFixture(),
            textScale: scale,
          );
          tester.view.physicalSize = const Size(360, 640);
          await bs.pumpFrames(tester);
          await _openProfile(tester, 'b1');
          await openProfileMenu(tester);
          final where = '${role.name} ×$scale';
          expect(tester.takeException(), isNull, reason: where);
          expectLtrMenu(tester, 360, where);
          final panel = menuPanel(tester);
          expect(panel.top, greaterThanOrEqualTo(0), reason: '$where $panel');
          expect(panel.bottom, lessThanOrEqualTo(640), reason: '$where $panel');
          for (final e in find.byType(MenuItemButton).evaluate()) {
            final b = e.renderObject! as RenderBox;
            expect(b.size.height, greaterThanOrEqualTo(48), reason: where);
          }
          await _closePopup(tester);
        }
      }
    });

    testWidgets('Q10 attempt 4: item order = action order (visual, focus '
        'traversal and semantics); closes on selection and on Escape / back', (
      WidgetTester tester,
    ) async {
      await bs.pumpBorrowers(tester, width: 360, seed: bt.listFixture());
      await _openProfile(tester, 'b1');
      await openProfileMenu(tester);
      final order = menuOrder();
      expect(order, <String>[
        'borrower_existing_loan',
        'borrower_promise',
        'borrower_edit',
        'borrower_archive',
        'borrower_add_attachment',
      ]);
      // Top to bottom in that order.
      final tops = <double>[
        for (final key in order) tester.getRect(find.byKey(k(key))).top,
      ];
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i], greaterThan(tops[i - 1]), reason: order[i]);
      }
      // Keyboard: focus the first item, then Down walks the rest in order.
      String? focusedItem() {
        final f = FocusManager.instance.primaryFocus?.context;
        String? key;
        f?.visitAncestorElements((Element a) {
          if (a.widget is MenuItemButton) {
            key = (a.widget.key! as ValueKey<String>).value;
            return false;
          }
          return true;
        });
        return key;
      }

      final firstFocus = find.descendant(
        of: find.byKey(k(order.first)),
        matching: find.byType(Text),
      );
      Focus.of(tester.element(firstFocus.first)).requestFocus();
      await tester.pump();
      final focused = <String?>[focusedItem()];
      for (var i = 1; i < order.length; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        focused.add(focusedItem());
      }
      expect(focused, order);
      // Semantics: each item's label is announced, top to bottom in order.
      final handle = tester.ensureSemantics();
      final texts = <String>[
        for (final key in order)
          (tester.widget<MenuItemButton>(find.byKey(k(key))).child! as Text)
              .data!,
      ];
      var lastTop = double.negativeInfinity;
      for (final text in texts) {
        final node = find.bySemanticsLabel(text);
        expect(node, findsOneWidget, reason: text);
        final top = tester.getRect(node).top;
        expect(top, greaterThan(lastTop), reason: text);
        lastTop = top;
      }
      handle.dispose();
      // Escape closes it and keeps the profile.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsNothing);
      expect(find.byKey(k('borrower_profile_b1')), findsOneWidget);
      // Selecting an item closes the menu and runs it.
      await tapProfileMenuItem(tester, 'borrower_edit');
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsNothing);
      expect(find.byType(BorrowerForm), findsOneWidget);
    });

    testWidgets('Q14 attempt 4: system back with the ⋮ open closes the menu '
        'and stays on the page (profile and Loan detail)', (
      WidgetTester tester,
    ) async {
      await bs.pumpBorrowers(tester, width: 360, seed: bt.listFixture());
      await _openProfile(tester, 'b1');
      await openProfileMenu(tester);
      expect(find.byType(MenuItemButton), findsWidgets);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final profileMenuClosed = find.byType(MenuItemButton).evaluate().isEmpty;
      final profileStayed = find
          .byKey(k('borrower_profile_b1'))
          .evaluate()
          .isNotEmpty;
      await tester.pumpWidget(const SizedBox());

      // Loan detail pushed over a home page, so back has somewhere to go.
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        width: 360,
        seed: cs.stitchSeed(),
        today: cs.kStitchToday,
      );
      await openLoanMenu(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final loanMenuClosed = find.byType(MenuItemButton).evaluate().isEmpty;
      final loanStayed = find.byKey(k('loan_action_bar')).evaluate().isNotEmpty;
      // ignore: avoid_print
      print(
        'Q14 profile closed=$profileMenuClosed stayed=$profileStayed; '
        'loan closed=$loanMenuClosed stayed=$loanStayed',
      );
      expect(profileMenuClosed, isTrue);
      expect(loanMenuClosed, isTrue);
      expect(
        profileStayed,
        isTrue,
        reason: 'back should close the menu, not leave the profile',
      );
    });

    testWidgets('Q11 attempt 4: which labels ellipsize at 360 ×1.3 (owner '
        'profile, collector profile, loan detail)', (
      WidgetTester tester,
    ) async {
      List<String> cut() => <String>[
        for (final e
            in find
                .descendant(
                  of: find.byType(MenuItemButton),
                  matching: find.byType(RichText),
                )
                .evaluate())
          if ((e.renderObject! as RenderParagraph).didExceedMaxLines)
            (e.widget as RichText).text.toPlainText(),
      ];
      for (final role in Role.values) {
        await bs.pumpBorrowers(
          tester,
          width: 360,
          role: role,
          seed: _withLocation(),
          textScale: 1.3,
        );
        await _openProfile(tester, 'b2');
        await openProfileMenu(tester);
        // ignore: avoid_print
        print(
          'Q11 profile ${role.name}: panel=${menuPanel(tester)} '
          'ellipsized=${cut()}',
        );
        await _closePopup(tester);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('Q11b attempt 4: loan detail labels at 360 ×1.3', (
      WidgetTester tester,
    ) async {
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        width: 360,
        height: 2400,
        textScale: 1.3,
        seed: cs.stitchSeed(),
        today: cs.kStitchToday,
      );
      await openLoanMenu(tester);
      final cut = <String>[
        for (final e
            in find
                .descendant(
                  of: find.byType(MenuItemButton),
                  matching: find.byType(RichText),
                )
                .evaluate())
          if ((e.renderObject! as RenderParagraph).didExceedMaxLines)
            (e.widget as RichText).text.toPlainText(),
      ];
      // ignore: avoid_print
      print('Q11 loan owner: panel=${menuPanel(tester)} ellipsized=$cut');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Q12 attempt 4: at 1200 the profile ⋮ opens by its button '
        '(right edges aligned, directly below or above it)', (
      WidgetTester tester,
    ) async {
      for (final scale in <double>[1, 1.3]) {
        await bs.pumpBorrowers(
          tester,
          width: 1200,
          seed: bt.listFixture(),
          textScale: scale,
        );
        await _openProfile(tester, 'b1');
        final button = tester.getRect(find.byKey(k('borrower_menu')));
        await openProfileMenu(tester);
        final panel = menuPanel(tester);
        // ignore: avoid_print
        print('Q12 ×$scale button=$button panel=$panel');
        expect((panel.right - button.right).abs(), lessThanOrEqualTo(16));
        final below = panel.top - button.bottom;
        final above = button.top - panel.bottom;
        expect(
          (below >= 0 && below <= 24) || (above >= 0 && above <= 24),
          isTrue,
          reason: 'button=$button panel=$panel',
        );
        await _closePopup(tester);
      }
    });

    testWidgets('Q8 loan cards at 360 ×1.3 and 1200 ×1.3: chips, footer and '
        'Record inside the card, no overflow', (WidgetTester tester) async {
      for (final width in <double>[360, 1200]) {
        await bs.pumpBorrowers(
          tester,
          width: width,
          seed: bt.listFixture(),
          textScale: 1.3,
        );
        await _openProfile(tester, 'b1');
        expect(tester.takeException(), isNull, reason: '@$width');
        for (final e
            in find
                .byWidgetPredicate(
                  (Widget w) =>
                      w.key is ValueKey<String> &&
                      (w.key! as ValueKey<String>).value.startsWith(
                        'contract_card_',
                      ),
                )
                .evaluate()) {
          final id = (e.widget.key! as ValueKey<String>).value.substring(14);
          final card = tester.getRect(find.byKey(k('contract_card_$id')));
          final rec = find.byKey(k('record_$id'));
          if (rec.evaluate().isNotEmpty) {
            final r = tester.getRect(rec);
            expect(r.right, lessThanOrEqualTo(card.right - 8), reason: id);
            expect(r.left, greaterThanOrEqualTo(card.left + 8), reason: id);
            expect(r.height, greaterThanOrEqualTo(48), reason: id);
          }
        }
        expect(_rowInsetViolations(tester), isEmpty, reason: '@$width');
      }
    });
  });

  // ==========================================================================
  group('Loan detail single ⋮ (Sprint 5 gate change)', () {
    testWidgets('L1 active loan: no app-bar ⋮; the action-bar ⋮ has the '
        'owner gates, and the collector none of them', (
      WidgetTester tester,
    ) async {
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: cs.stitchSeed(),
        today: cs.kStitchToday,
      );
      _expectNoAppBarMenu();
      final owner = await _loanMenuKeys(tester);
      expect(
        owner,
        containsAll(<String>[
          'menu_rollover',
          'menu_rename_loan',
          'cancel_loan',
          'menu_add_attachment',
        ]),
      );
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: cs.stitchSeed(),
        today: cs.kStitchToday,
        role: Role.collector,
      );
      _expectNoAppBarMenu();
      final collector = await _loanMenuKeys(tester);
      expect(collector.intersection(ownerLoanMenuKeys.toSet()), isEmpty);
      expect(collector, contains('menu_add_attachment'));
    });

    testWidgets('L2 closed standard loan: inline ⋮ only; owner Rename + '
        'Cancel; collector Add attachment only', (WidgetTester tester) async {
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: _stitchWith(ContractStatus.closed),
        today: cs.kStitchToday,
      );
      _expectNoAppBarMenu();
      expect(find.byKey(k('record_repayment')), findsNothing);
      expect(find.byKey(k('loan_overflow_bar')), findsOneWidget);
      final owner = await _loanMenuKeys(tester);
      expect(
        owner,
        containsAll(<String>[
          'menu_rename_loan',
          'cancel_loan',
          'menu_add_attachment',
        ]),
      );
      expect(owner, isNot(contains('menu_rollover')));
      expect(owner, isNot(contains('promise_to_pay')));

      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: _stitchWith(ContractStatus.closed),
        today: cs.kStitchToday,
        role: Role.collector,
      );
      _expectNoAppBarMenu();
      expect(await _loanMenuKeys(tester), <String>{'menu_add_attachment'});
    });

    testWidgets('L3 cancelled standard loan: no Rename / Cancel; the ⋮ '
        'still reaches Add attachment', (WidgetTester tester) async {
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: _stitchWith(ContractStatus.cancelled),
        today: cs.kStitchToday,
      );
      _expectNoAppBarMenu();
      final keys = await _loanMenuKeys(tester);
      expect(keys, contains('menu_add_attachment'));
      for (final key in <String>[
        'menu_rename_loan',
        'cancel_loan',
        'menu_rollover',
        'menu_reschedule',
      ]) {
        expect(keys, isNot(contains(key)), reason: key);
      }
      expect(tester.takeException(), isNull);
    });
  });

  // Last in the file: loads the bundled Inter font (global for the rest of
  // the run), so the ellipsis check uses real glyph widths instead of the
  // test font's 1em squares.
  group('Attempt 4: ⋮ labels with the real Inter font', () {
    List<String> cut() => <String>[
      for (final e
          in find
              .descendant(
                of: find.byType(MenuItemButton),
                matching: find.byType(RichText),
              )
              .evaluate())
        if ((e.renderObject! as RenderParagraph).didExceedMaxLines)
          (e.widget as RichText).text.toPlainText(),
    ];

    testWidgets('Q13 360 ×1.3 with Inter: owner profile and loan detail '
        'menus, no label ellipsized', (WidgetTester tester) async {
      await tester.runAsync(() async {
        final loader = FontLoader('Inter')
          ..addFont(rootBundle.load('assets/fonts/inter/Inter-Variable.ttf'));
        await loader.load();
      });
      await bs.pumpBorrowers(
        tester,
        width: 360,
        seed: _withLocation(),
        textScale: 1.3,
      );
      await _openProfile(tester, 'b2');
      await openProfileMenu(tester);
      final profile = cut();
      await _closePopup(tester);
      await tester.pumpWidget(const SizedBox());
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c1',
        width: 360,
        height: 2400,
        textScale: 1.3,
        seed: cs.stitchSeed(),
        today: cs.kStitchToday,
      );
      await openLoanMenu(tester);
      final loan = cut();
      // ignore: avoid_print
      print('Q13 Inter ellipsized: profile=$profile loan=$loan');
      expect(profile, isEmpty);
      expect(loan, isEmpty);
    });
  });
}
