// UX redesign — Tester final full regression (26 Dec 2026). Gap tests only:
// the medium width (600–839dp) at 1.3× text for the rebuilt screens (D8),
// medium-width role gating (D7 / B2) and the Today → Record payment tap
// depth (B3). Compact and expanded are covered by the per-screen tests.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/presentation/screens/contract_placeholder_screen.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/dashboard_screen.dart';

import '../features/borrowers/borrowers_screen_test.dart' show pumpBorrowers;
import '../features/borrowers/profile_test_helpers.dart';
import '../features/contracts/contract_test_support.dart' as cs;
import '../features/contracts/contract_widget_harness.dart' as ch;
import '../features/contracts/interest_widget_harness.dart' as iw;
import '../features/contracts/loan_detail_test_helpers.dart';
import '../features/dashboard/dashboard_test_support.dart';
import '../features/payments/payment_widget_harness.dart' as ph;

const double _medium = 700;

Finder _keyPrefix(String prefix) => find.byWidgetPredicate(
  (Widget w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith(prefix),
);

void _expectTouch(WidgetTester t, String key) {
  final s = t.getSize(find.byKey(k(key)));
  expect(s.height, greaterThanOrEqualTo(48), reason: '$key height');
  expect(s.width, greaterThanOrEqualTo(48), reason: '$key width');
}

void main() {
  group('FR D8 medium 700dp × 1.3', () {
    for (final role in <Role>[Role.owner, Role.collector]) {
      testWidgets('FR-01 Today (${role.name}): no overflow; owner overview '
          'opens; collector has no overview / New loan', (
        WidgetTester t,
      ) async {
        await pumpLedgerScreen(
          t,
          const DashboardScreen(),
          width: _medium,
          height: 2600,
          role: role,
          seed: aggregatesFixture(),
          textScale: 1.3,
        );
        expect(t.takeException(), isNull);
        for (final key in <String>[
          'kpi_due_today',
          'kpi_collected_today',
          'kpi_overdue',
          'kpi_promised_today',
        ]) {
          expect(find.byKey(k(key)), findsOneWidget, reason: key);
        }
        if (role == Role.owner) {
          expect(find.byKey(k('dashboard_new_loan')), findsOneWidget);
          _expectTouch(t, 'dashboard_new_loan');
          await openBusinessOverview(t);
          expect(t.takeException(), isNull);
          expect(find.byKey(k('collections_chart')), findsOneWidget);
          expect(find.byKey(k('kpi_net_disbursed')), findsOneWidget);
        } else {
          expect(find.byKey(k('dashboard_new_loan')), findsNothing);
          expect(find.byKey(k('business_overview')), findsNothing);
          expect(find.byKey(k('kpi_net_disbursed')), findsNothing);
          expect(find.byKey(k('collections_chart')), findsNothing);
          expect(find.byKey(k('dashboard_vault')), findsNothing);
        }
      });
    }

    for (final role in <Role>[Role.owner, Role.collector]) {
      testWidgets('FR-02 Loan detail upfront (${role.name}): header, '
          'primary + ⋮ ≥ 48, every tab, no overflow', (WidgetTester t) async {
        await ch.pumpContracts(
          t,
          initial: '/contracts/c1',
          width: _medium,
          height: 1600,
          role: role,
          seed: cs.stitchSeed(),
          today: cs.kStitchToday,
          textScale: 1.3,
        );
        expect(t.takeException(), isNull);
        expect(find.byKey(k('record_repayment')), findsOneWidget);
        _expectTouch(t, 'record_repayment');
        for (final tab in <String>[
          'Schedule',
          'History',
          'Files',
          'Overview',
        ]) {
          await openLoanTab(t, tab);
          expect(t.takeException(), isNull, reason: tab);
        }
        if (role == Role.collector) {
          await expectNoOwnerLoanActions(t);
        }
      });
    }

    testWidgets('FR-03 Loan detail interest (owner): every tab, no '
        'overflow, no Reschedule', (WidgetTester t) async {
      await iw.pumpInterest(
        t,
        contract: iw.interestLoan(),
        today: iw.day(2026, 12, 28),
        txs: iw.referenceTxs(),
        width: _medium,
        height: 1600,
        textScale: 1.3,
      );
      expect(t.takeException(), isNull);
      for (final tab in <String>['Schedule', 'History', 'Files', 'Overview']) {
        await openLoanTab(t, tab);
        expect(t.takeException(), isNull, reason: tab);
      }
      expect(await loanMenuHas(t, 'menu_reschedule'), isFalse);
    });

    testWidgets('FR-04 Record payment at medium: a dialog (max 560, as '
        'before this run; ia-redesign §3.2 says bottom sheet, see Bug FR-B4), '
        'amount and Save visible, More options open without overflow', (
      WidgetTester t,
    ) async {
      await ph.pumpPayments(t, width: _medium, height: 900, textScale: 1.3);
      expect(t.takeException(), isNull);
      expect(find.byType(Dialog), findsOneWidget);
      expect(
        t.getSize(find.byKey(k('record_payment_body'))).width,
        lessThanOrEqualTo(560),
      );
      expect(find.byKey(k('pay_amount')), findsOneWidget);
      final save = t.getRect(find.byKey(k('pay_confirm')));
      expect(save.bottom, lessThanOrEqualTo(900));
      expect(save.height, greaterThanOrEqualTo(48));
      await ph.openMoreOptions(t);
      expect(t.takeException(), isNull);
      expect(find.byKey(k('pay_confirm')), findsOneWidget);
    });

    for (final role in <Role>[Role.owner, Role.collector]) {
      testWidgets('FR-05 Borrower profile (${role.name}): header icons ≥ 48, '
          'every tab, FAB owner-only, no overflow', (WidgetTester t) async {
        await pumpBorrowers(
          t,
          width: _medium,
          role: role,
          seed: listFixture(),
          textScale: 1.3,
        );
        await t.tap(find.byKey(k('borrower_row_b1')));
        await t.pumpAndSettle();
        await pumpFrames(t);
        expect(t.takeException(), isNull);
        _expectTouch(t, 'borrower_call');
        _expectTouch(t, 'borrower_whatsapp');
        _expectTouch(t, 'borrower_menu');
        expect(
          find.byKey(k('borrower_new_loan')),
          role == Role.owner ? findsOneWidget : findsNothing,
        );
        for (final tab in <String>['Promises', 'Files', 'Details', 'Loans']) {
          await openProfileTab(t, tab);
          expect(t.takeException(), isNull, reason: tab);
        }
      });
    }
  });

  group('FR B3 integration', () {
    testWidgets('FR-06 Today due row "Record" is on screen and opens the '
        'payment route in 1 tap (collector, 360dp)', (WidgetTester t) async {
      await pumpLedgerScreen(
        t,
        const DashboardScreen(),
        width: 360,
        height: 2600,
        role: Role.collector,
        seed: aggregatesFixture(),
      );
      final record = _keyPrefix('due_record_');
      expect(record, findsWidgets);
      await t.ensureVisible(record.first);
      await t.tap(record.first);
      await t.pumpAndSettle();
      expect(find.byType(ContractPlaceholderScreen), findsOneWidget);
    });
  });
}
