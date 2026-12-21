import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_home_screen.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_set_up_screen.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_settings_screen.dart';

import '../../domain/vault/vault_fixtures.dart';
import 'vault_test_support.dart' show rs, vaultCompany;
import 'vault_ui_support.dart';

Finder _key(String k) => find.byKey(ValueKey<String>(k));

Text _t(WidgetTester tester, String key) => tester.widget<Text>(
  find.descendant(of: _key(key), matching: find.byType(Text)),
);

String _plain(WidgetTester tester, String key) {
  final w = tester.widget(_key(key));
  if (w is Text) return w.data!;
  return tester
      .widget<Text>(find.descendant(of: _key(key), matching: find.byType(Text)))
      .data!;
}

void main() {
  for (final (double width, double scale) in <(double, double)>[
    (360, 1),
    (360, 1.3),
    (1024, 1),
    (1024, 1.3),
  ]) {
    group('at ${width.toInt()}dp × $scale', () {
      testWidgets('figures: cash in hand, accounts, year in / out by type, '
          'today', (WidgetTester tester) async {
        await pumpVaultRoute(
          tester,
          overrides: VaultScenario().overrides(),
          width: width,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(VaultHomeScreen), findsOneWidget);
        // A pushed screen: back arrow, no app navigation bar.
        expect(find.byType(NavigationBar), findsNothing);
        expect(_plain(tester, 'vault_fy_label'), 'FY 2026-27');

        expect(_plain(tester, 'vault_cash_total'), '₹25,11,000');
        expect(
          _plain(tester, 'vault_cash_caption'),
          'Across 2 accounts · as of 17 Dec 2026',
        );
        expect(_plain(tester, 'vault_account_closing_cash'), '₹2,00,000');
        expect(_plain(tester, 'vault_account_closing_$hdfc'), '₹23,11,000');
        expect(
          _plain(tester, 'vault_account_opening_cash'),
          'Opening ₹5,00,000',
        );
        expect(find.text('Default'), findsOneWidget);

        expect(_plain(tester, 'vault_year_opening'), '₹25,00,000');
        expect(_plain(tester, 'vault_year_in'), '+₹3,14,000');
        expect(_plain(tester, 'vault_year_in_capitalAdded'), '₹1,00,000');
        expect(_plain(tester, 'vault_year_in_loanCollection'), '₹11,000');
        expect(_plain(tester, 'vault_year_in_transfer'), '₹2,00,000');
        expect(_plain(tester, 'vault_year_in_vaultReversal'), '₹3,000');
        expect(_plain(tester, 'vault_year_out'), '−₹3,03,000');
        expect(_plain(tester, 'vault_year_out_expense'), '₹3,000');
        expect(_plain(tester, 'vault_year_out_loanDisbursement'), '₹1,00,000');
        expect(_plain(tester, 'vault_year_closing'), '₹25,11,000');
        expect(find.text('Today'), findsWidgets);
        expect(find.text('Transfers in'), findsOneWidget);
        expect(find.text('Transfers out'), findsOneWidget);
      });

      testWidgets('itemised list: markers, pending mark, one-line signed '
          'amounts, outflows not terracotta', (WidgetTester tester) async {
        await pumpVaultRoute(
          tester,
          overrides: VaultScenario().overrides(),
          width: width,
          textScale: scale,
        );
        await tester.ensureVisible(_key('vault_item_reversed_fuel'));
        expect(_key('vault_item_reversed_fuel'), findsOneWidget);
        expect(_key('vault_item_reversal_rev-fuel'), findsOneWidget);
        expect(_key('vault_item_pending_capital'), findsOneWidget);
        expect(find.text('Waiting to sync'), findsOneWidget);
        expect(find.textContaining('Expense · Fuel'), findsWidgets);
        expect(
          find.text('Loan paid out · Meena S. · Loan #04'),
          findsOneWidget,
        );

        final out = _t(tester, 'vault_item_amount_payout_cash');
        expect(out.data, '−₹1,00,000');
        expect(out.maxLines, 1);
        expect(out.softWrap, isFalse);
        expect(out.style!.color, AppColors.textPrimary);
        expect(
          out.style!.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
        final moneyIn = _t(tester, 'vault_item_amount_collect_$hdfc');
        expect(moneyIn.data, '+₹11,000');
        expect(moneyIn.style!.color, AppColors.collected);
        // A transfer across all accounts: one unsigned row.
        expect(_t(tester, 'vault_item_amount_move_cash').data, '₹2,00,000');
        expect(_key('vault_item_amount_move_$hdfc'), findsNothing);
        // One line: the amount's text box is a single line high.
        final h = tester.getSize(_key('vault_item_amount_payout_cash')).height;
        expect(h, lessThan(AppTextStyles.currencyItem.fontSize! * scale * 2));
        expect(tester.takeException(), isNull);
      });

      testWidgets('ListDetailLayout: the list beside the summary only on '
          'expanded', (WidgetTester tester) async {
        await pumpVaultRoute(
          tester,
          overrides: VaultScenario().overrides(),
          width: width,
          textScale: scale,
        );
        final split = width >= 840;
        expect(
          _key('vault_summary_pane'),
          split ? findsOneWidget : findsNothing,
        );
        expect(
          _key('vault_entries_pane'),
          split ? findsOneWidget : findsNothing,
        );
        expect(_key('vault_home'), split ? findsNothing : findsOneWidget);
        if (split) {
          expect(
            tester.getTopLeft(_key('vault_entries')).dx,
            greaterThan(tester.getTopRight(_key('vault_cash_card')).dx),
          );
        }
      });
    });
  }

  testWidgets('account filter: the year figures and the list follow the '
      'tapped account; tapping again shows every account', (
    WidgetTester tester,
  ) async {
    await pumpVaultRoute(tester, overrides: VaultScenario().overrides());
    await tester.tap(_key('vault_account_cash'));
    await pumpFrames(tester);
    expect(_key('vault_scope_pill'), findsOneWidget);
    expect(_plain(tester, 'vault_year_opening'), '₹5,00,000');
    expect(_plain(tester, 'vault_year_closing'), '₹2,00,000');
    expect(_t(tester, 'vault_item_amount_move_cash').data, '−₹2,00,000');
    expect(_key('vault_item_amount_collect_$hdfc'), findsNothing);
    await tester.ensureVisible(_key('vault_account_cash'));
    await tester.tap(_key('vault_account_cash'));
    await pumpFrames(tester);
    expect(_key('vault_scope_pill'), findsNothing);
    expect(_plain(tester, 'vault_year_closing'), '₹25,11,000');
  });

  testWidgets('type filter menu narrows the list', (WidgetTester tester) async {
    await pumpVaultRoute(tester, overrides: VaultScenario().overrides());
    await tester.ensureVisible(_key('vault_filter_type'));
    await tester.tap(_key('vault_filter_type'));
    await pumpFrames(tester);
    await tester.tap(_key('vault_filter_type_collection'));
    await pumpFrames(tester);
    expect(_key('vault_item_amount_collect_$hdfc'), findsOneWidget);
    expect(_key('vault_item_amount_payout_cash'), findsNothing);
    await tester.ensureVisible(_key('vault_filter_type'));
    await tester.tap(_key('vault_filter_type'));
    await pumpFrames(tester);
    await tester.tap(_key('vault_filter_type_withdrawal'));
    await pumpFrames(tester);
    expect(_key('vault_items_empty'), findsOneWidget);
    expect(find.text('No entries match these filters'), findsOneWidget);
  });

  testWidgets('FY switcher: a past year shows its closing as of 31 Mar and '
      'the next year opens with it (F-6)', (WidgetTester tester) async {
    const start = CivilDate(2026, 1, 1);
    final s = VaultScenario(
      startOn: start,
      entries: <VaultEntry>[
        synced(
          entry(VaultEntryType.openingCapital, rs(500000), start, id: 'o1'),
        ),
        synced(
          entry(
            VaultEntryType.withdrawal,
            rs(20000),
            const CivilDate(2026, 3, 31),
            id: 'w1',
          ),
        ),
      ],
      loanTxs: const <LedgerTransaction>[],
    );
    await pumpVaultRoute(tester, overrides: s.overrides());
    expect(_plain(tester, 'vault_fy_label'), 'FY 2026-27');
    expect(_plain(tester, 'vault_year_opening'), '₹4,80,000');
    await tester.tap(_key('vault_fy_switcher'));
    await pumpFrames(tester);
    await tester.tap(_key('vault_fy_2025'));
    await pumpFrames(tester);
    expect(_plain(tester, 'vault_fy_label'), 'FY 2025-26');
    expect(_plain(tester, 'vault_year_opening'), '₹5,00,000');
    expect(_plain(tester, 'vault_year_closing'), '₹4,80,000');
    expect(find.text('Closing 31 Mar 2026'), findsOneWidget);
    expect(find.text('Closing balance'), findsOneWidget);
    // F-5: a mid-year start says when its first year starts.
    expect(_key('vault_mid_year_note'), findsOneWidget);
    expect(_key('vault_item_amount_w1_cash'), findsOneWidget);
  });

  testWidgets('a negative account is terracotta and labelled "Below ₹0" '
      '(B-3)', (WidgetTester tester) async {
    const start = CivilDate(2026, 4, 1);
    final s = VaultScenario(
      entries: <VaultEntry>[
        synced(entry(VaultEntryType.openingCapital, rs(1000), start, id: 'o1')),
        synced(
          entry(
            VaultEntryType.withdrawal,
            rs(3000),
            const CivilDate(2026, 6, 1),
            id: 'w1',
          ),
        ),
      ],
      loanTxs: const <LedgerTransaction>[],
    );
    await pumpVaultRoute(tester, overrides: s.overrides());
    final t = _t(tester, 'vault_account_closing_cash');
    expect(t.data, '−₹2,000');
    expect(t.style!.color, AppColors.overdue);
    expect(_key('vault_account_below_cash'), findsOneWidget);
  });

  testWidgets("phone date before the Vault start: a clear message, not a "
      "silent ₹0 year", (WidgetTester tester) async {
    await pumpVaultRoute(
      tester,
      overrides: VaultScenario(
        startOn: const CivilDate(2027, 1, 1),
      ).overrides(today: const CivilDate(2026, 12, 17)),
    );
    expect(_key('vault_clock_before_start'), findsOneWidget);
    expect(find.textContaining('17 Dec 2026'), findsOneWidget);
    expect(find.textContaining('1 Jan 2027'), findsOneWidget);
    expect(_key('vault_cash_total'), findsNothing);
  });

  testWidgets('before set-up: "Set up Vault" opens the set-up screen', (
    WidgetTester tester,
  ) async {
    await pumpVaultRoute(
      tester,
      overrides: VaultScenario(
        settingsNull: true,
        company: vaultCompany(),
      ).overrides(),
    );
    expect(_key('vault_set_up_prompt'), findsOneWidget);
    await tester.tap(_key('vault_set_up'));
    await pumpFrames(tester);
    expect(find.byType(VaultSetUpScreen), findsOneWidget);
  });

  testWidgets('enabled on the company doc but settings not here yet: wait, '
      'never offer a second set-up', (WidgetTester tester) async {
    await pumpVaultRoute(
      tester,
      overrides: VaultScenario(settingsNull: true).overrides(),
    );
    expect(_key('vault_set_up_prompt'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('Add entry / Transfer open their sheets; Manage opens Vault '
      'settings (Task 8)', (WidgetTester tester) async {
    await pumpVaultRoute(tester, overrides: VaultScenario().overrides());
    for (final (String k, String sheet) in <(String, String)>[
      ('vault_add_entry', 'vault_entry_sheet'),
      ('vault_transfer', 'vault_transfer_sheet'),
    ]) {
      await tester.ensureVisible(_key(k));
      await tester.tap(_key(k));
      await pumpFrames(tester);
      expect(_key(sheet), findsOneWidget);
      await tester.tap(_key('vault_sheet_close'));
      await pumpFrames(tester);
      expect(_key(sheet), findsNothing);
    }
    await tester.ensureVisible(_key('vault_manage'));
    await tester.tap(_key('vault_manage'));
    await pumpFrames(tester);
    expect(find.byType(VaultSettingsScreen), findsOneWidget);
  });

  testWidgets('a collector who reaches the screen sees no Vault', (
    WidgetTester tester,
  ) async {
    await pumpVaultRoute(
      tester,
      overrides: VaultScenario().overrides(role: Role.collector),
    );
    expect(_key('vault_owner_only'), findsOneWidget);
    expect(_key('vault_cash_total'), findsNothing);
  });
}
