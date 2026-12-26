// UX redesign Sprint 7: Tester gap tests for the rebuilt Vault home
// (Task 15) and the full-verification claims (Task 16). D5, D9-D11.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/vault/application/vault_providers.dart'
    show vaultReadableProvider;
import 'package:nordic_ledger/features/vault/presentation/screens/lenders_screen.dart';

import '../domain/ledger/ledger_fixtures.dart' show tx;
import '../domain/vault/vault_fixtures.dart';
import '../features/vault/vault_test_support.dart' show rs, vaultCompany;
import '../features/vault/vault_ui_support.dart';

Key k(String v) => ValueKey<String>(v);
Finder _key(String v) => find.byKey(k(v));

String _plain(WidgetTester t, String key) {
  final w = t.widget(_key(key));
  if (w is Text) return w.data!;
  return t
      .widget<Text>(find.descendant(of: _key(key), matching: find.byType(Text)))
      .data!;
}

TextStyle _rendered(WidgetTester t, Finder f) {
  final p = t.renderObject<RenderParagraph>(
    find.descendant(of: f, matching: find.byType(RichText)).first,
  );
  return p.text.style!;
}

bool _tabular(TextStyle s) => (s.fontFeatures ?? const <FontFeature>[])
    .contains(const FontFeature.tabularFigures());

final VaultLender _lender = VaultLender(
  id: 'l1',
  name: 'Ramesh Capital',
  nameLower: 'ramesh capital',
  interestType: LenderInterestType.monthlyOnOutstanding,
  dueDay: 1,
  rates: const <LenderRate>[
    LenderRate(from: CivilDate(2026, 4, 1), rateBps: 100),
  ],
  openingPrincipal: rs(200000),
  activityId: 'act-l1',
  recordedBy: 'uid-owner',
  recordedByName: 'Kani',
  clientRecordedAt: vt0,
  deviceId: 'dev',
);

/// Many entries so the compact page scrolls well past one screen.
VaultScenario _long() {
  const s = CivilDate(2026, 4, 1);
  return VaultScenario(
    entries: <VaultEntry>[
      synced(entry(VaultEntryType.openingCapital, rs(500000), s, id: 'o1')),
      for (var i = 0; i < 25; i++)
        synced(
          entry(
            VaultEntryType.withdrawal,
            rs(100 + i),
            CivilDate(2026, 5, 1 + i),
            id: 'w$i',
          ),
        ),
    ],
    loanTxs: const <LedgerTransaction>[],
  );
}

void main() {
  // ---- T1: tabular figures on every money figure ---------------------------
  testWidgets('S7-01 money on the balance card, account rows, year grid and '
      'lender rows renders tabular figures', (WidgetTester tester) async {
    await pumpVaultRoute(
      tester,
      overrides: VaultScenario(lenders: <VaultLender>[_lender]).overrides(),
      textScale: 1.3,
    );
    for (final key in <String>[
      'vault_cash_in_hand',
      'vault_cash_total',
      'vault_cash_caption',
      'vault_account_closing_cash',
      'vault_account_closing_$hdfc',
      'vault_account_opening_cash',
      'vault_year_opening',
      'vault_year_in',
      'vault_year_out',
      'vault_year_closing',
      'vault_fy_label',
    ]) {
      expect(_tabular(_rendered(tester, _key(key))), isTrue, reason: key);
    }
    await selectVaultTab(tester, 'Lenders');
    expect(
      _tabular(_rendered(tester, _key('vault_lender_owed_${_lender.id}'))),
      isTrue,
    );
  });

  // ---- T2: touch targets ---------------------------------------------------
  testWidgets('S7-02 at 360 × 1.3: Add entry, ⋮, FY chip, account rows, '
      'lender rows, Add lender and the ⋮ items are ≥ 48dp', (
    WidgetTester tester,
  ) async {
    const start = CivilDate(2025, 4, 1);
    await pumpVaultRoute(
      tester,
      overrides: VaultScenario(
        startOn: start,
        lenders: <VaultLender>[_lender],
      ).overrides(),
      textScale: 1.3,
    );
    void big(Finder f, String why) {
      final s = tester.getSize(f);
      expect(s.height, greaterThanOrEqualTo(48), reason: '$why h=$s');
      expect(s.width, greaterThanOrEqualTo(48), reason: '$why w=$s');
    }

    big(_key('vault_add_entry'), 'Add entry');
    big(_key('vault_menu'), '⋮');
    big(_key('vault_fy_switcher'), 'FY chip');
    big(_key('vault_account_cash'), 'Cash row');
    big(_key('vault_account_$hdfc'), 'HDFC row');
    await selectVaultTab(tester, 'Lenders');
    big(_key('vault_lender_row_${_lender.id}'), 'lender row');
    big(_key('vault_add_lender'), 'Add lender');
    await openVaultMenu(tester);
    for (final m in <String>[
      'vault_transfer',
      'vault_reverse',
      'vault_export',
      'vault_manage',
    ]) {
      big(_key(m), m);
    }
  });

  testWidgets('S7-03 at 360 × 1.3: each Year / Returns / Lenders tab '
      'segment is a ≥ 48dp tap target', (WidgetTester tester) async {
    await pumpVaultRoute(
      tester,
      overrides: VaultScenario().overrides(),
      textScale: 1.3,
    );
    // Attempt 2: the visible pill (the InkWell) stays 40dp. The tap target
    // is the opaque GestureDetector around it, which takes the track's 4dp
    // above and below. Measure that, and prove a tap in the strip above the
    // pill selects the tab.
    for (final label in <String>['Year', 'Returns', 'Lenders']) {
      final text = find.descendant(
        of: _key('vault_tabs'),
        matching: find.text(label),
      );
      final hit = find
          .ancestor(
            of: text,
            matching: find.byWidgetPredicate(
              (Widget w) => w is Padding && w.padding == AppInsets.segmentHit,
            ),
          )
          .first;
      expect(
        tester.getSize(hit).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
        reason: label,
      );
      final pill = tester.getRect(
        find.ancestor(of: text, matching: find.byType(InkWell)).first,
      );
      await tester.tapAt(Offset(pill.center.dx, pill.top - 2));
      await tester.pumpAndSettle();
      final selected = tester.getSemantics(
        find.ancestor(of: text, matching: find.byType(Semantics)).first,
      );
      expect(
        selected,
        isSemantics(isSelected: true),
        reason: '$label: a tap 2dp above the pill selects it',
      );
    }
  });

  // ---- T3: sticky on compact / medium --------------------------------------
  for (final width in <double>[360, 700]) {
    testWidgets('S7-04 at ${width.toInt()} × 1.3 on a short screen: the '
        'action bar stays pinned at the bottom while the page scrolls', (
      WidgetTester tester,
    ) async {
      await pumpVaultRoute(
        tester,
        overrides: _long().overrides(),
        width: width,
        height: 640,
        textScale: 1.3,
      );
      expect(tester.takeException(), isNull);
      expect(_key('vault_summary_pane'), findsNothing);
      final before = tester.getRect(_key('vault_add_entry'));
      expect(before.bottom, lessThanOrEqualTo(640));
      expect(before.top, greaterThan(640 - 120));
      await tester.drag(_key('vault_home'), const Offset(0, -2000));
      await pumpFrames(tester);
      final pos = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: _key('vault_home'),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      expect(pos.pixels, greaterThan(0), reason: 'page scrolled');
      expect(tester.getRect(_key('vault_add_entry')), before);
      expect(tester.takeException(), isNull);
    });
  }

  // ---- T4: expanded 4/8 split ----------------------------------------------
  testWidgets('S7-05 at 1200 × 1.3: a 4/8 split, the bar inline above the '
      'balance card in the left pane, no sticky bar', (
    WidgetTester tester,
  ) async {
    await pumpVaultRoute(
      tester,
      overrides: VaultScenario().overrides(),
      width: 1200,
      height: 1000,
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
    expect(_key('vault_sticky_bar'), findsNothing);
    final left = tester.getRect(_key('vault_summary_pane'));
    final right = tester.getRect(_key('vault_entries_pane'));
    final ratio = left.width / (left.width + right.width + AppSpacing.md);
    expect(ratio, closeTo(1 / 3, 0.02), reason: 'ratio $ratio');
    expect(right.left, greaterThanOrEqualTo(left.right));
    expect(
      tester.getRect(_key('vault_add_entry')).bottom,
      lessThan(tester.getRect(_key('vault_cash_card')).top),
    );
    expect(
      find.descendant(
        of: _key('vault_entries_pane'),
        matching: _key('vault_tabs'),
      ),
      findsOneWidget,
    );
    // The page side margin is the expanded margin (32).
    expect(left.left, greaterThanOrEqualTo(AppSpacing.xl));
  });

  // ---- T5: past FY wording and same figure source ---------------------------
  testWidgets('S7-06 a past FY: "Cash at close" equals the Cash row closing '
      'and "Closing balance" equals the year closing', (
    WidgetTester tester,
  ) async {
    const start = CivilDate(2025, 4, 1);
    final s = VaultScenario(
      startOn: start,
      entries: <VaultEntry>[
        synced(
          entry(VaultEntryType.openingCapital, rs(500000), start, id: 'o1'),
        ),
        synced(
          entry(
            VaultEntryType.openingCapital,
            rs(100000),
            start,
            id: 'o2',
            accountId: hdfc,
          ),
        ),
        synced(
          entry(
            VaultEntryType.withdrawal,
            rs(20000),
            const CivilDate(2026, 3, 31),
            id: 'w1',
          ),
        ),
        synced(
          entry(
            VaultEntryType.withdrawal,
            rs(5000),
            const CivilDate(2026, 6, 1),
            id: 'w2',
          ),
        ),
      ],
      loanTxs: const <LedgerTransaction>[],
    );
    await pumpVaultRoute(tester, overrides: s.overrides(), textScale: 1.3);
    // Current FY first.
    expect(_plain(tester, 'vault_cash_in_hand'), '₹4,75,000');
    expect(_plain(tester, 'vault_cash_total'), '₹5,75,000');
    await tester.tap(_key('vault_fy_switcher'));
    await pumpFrames(tester);
    await tester.tap(_key('vault_fy_2025'));
    await pumpFrames(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Cash at close'), findsOneWidget);
    expect(find.text('Closing balance'), findsOneWidget);
    expect(find.text('Cash in hand'), findsNothing);
    expect(_plain(tester, 'vault_cash_in_hand'), '₹4,80,000');
    expect(
      _plain(tester, 'vault_cash_in_hand'),
      _plain(tester, 'vault_account_closing_cash'),
    );
    expect(_plain(tester, 'vault_cash_total'), '₹5,80,000');
    expect(
      _plain(tester, 'vault_cash_total'),
      _plain(tester, 'vault_year_closing'),
    );
    expect(
      _plain(tester, 'vault_cash_caption'),
      'Across 2 accounts · as of 31 Mar 2026',
    );
  });

  // ---- T6: below ₹0 on the hero --------------------------------------------
  testWidgets('S7-07 a negative Cash: the hero says "Below ₹0" in words and '
      'terracotta, no overflow at 360 × 1.3', (WidgetTester tester) async {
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
    await pumpVaultRoute(tester, overrides: s.overrides(), textScale: 1.3);
    expect(tester.takeException(), isNull);
    expect(_plain(tester, 'vault_cash_in_hand'), '−₹2,000');
    expect(
      _rendered(tester, _key('vault_cash_in_hand')).color,
      AppColors.overdue,
    );
    expect(
      find.descendant(
        of: _key('vault_cash_card'),
        matching: find.text('Below ₹0'),
      ),
      findsWidgets,
    );
  });

  // ---- T7: very large figures ------------------------------------------------
  for (final (double width, double scale, int rupees)
      in <(double, double, int)>[
        (360, 1.3, 2500000),
        (360, 1, 10000000),
        (360, 1.3, 10000000),
        (1200, 1.3, 10000000),
      ]) {
    testWidgets('S7-08 ₹$rupees per account at '
        '${width.toInt()} × $scale: nothing overflows, figures stay in the '
        'card', (WidgetTester tester) async {
      const start = CivilDate(2026, 4, 1);
      final s = VaultScenario(
        entries: <VaultEntry>[
          synced(
            entry(VaultEntryType.openingCapital, rs(rupees), start, id: 'o1'),
          ),
          synced(
            entry(
              VaultEntryType.openingCapital,
              rs(rupees),
              start,
              id: 'o2',
              accountId: hdfc,
            ),
          ),
        ],
        loanTxs: <LedgerTransaction>[
          tx('c1', rs(1), const CivilDate(2026, 5, 1)),
        ],
      );
      await pumpVaultRoute(
        tester,
        overrides: s.overrides(),
        width: width,
        textScale: scale,
      );
      expect(tester.takeException(), isNull);
      final card = tester.getRect(_key('vault_cash_card'));
      for (final key in <String>[
        'vault_cash_in_hand',
        'vault_cash_total',
        'vault_account_closing_$hdfc',
      ]) {
        final r = tester.getRect(_key(key));
        expect(r.right, lessThanOrEqualTo(card.right), reason: key);
        expect(r.left, greaterThanOrEqualTo(card.left), reason: key);
      }
      for (final tab in <String>['Returns', 'Lenders', 'Year']) {
        await selectVaultTab(tester, tab);
        expect(tester.takeException(), isNull, reason: tab);
      }
    });
  }

  // ---- T8: account scope toggles -------------------------------------------
  testWidgets('S7-09 scope: tapping the selected row again clears the check '
      'and the caption; switching tabs keeps the scope', (
    WidgetTester tester,
  ) async {
    await pumpVaultRoute(tester, overrides: VaultScenario().overrides());
    await tester.tap(_key('vault_account_cash'));
    await pumpFrames(tester);
    expect(_key('vault_account_check_cash'), findsOneWidget);
    await selectVaultTab(tester, 'Returns');
    await selectVaultTab(tester, 'Year');
    expect(_key('vault_account_check_cash'), findsOneWidget);
    expect(_plain(tester, 'vault_scope_caption'), 'Showing: Cash');
    expect(_plain(tester, 'vault_year_closing'), '₹2,00,000');
    await tester.ensureVisible(_key('vault_account_cash'));
    await tester.tap(_key('vault_account_cash'));
    await pumpFrames(tester);
    expect(_key('vault_account_check_cash'), findsNothing);
    expect(_plain(tester, 'vault_scope_caption'), 'Showing: All accounts');
  });

  // ---- T9: Reverse an entry, nothing to reverse -----------------------------
  testWidgets('S7-10 Reverse an entry with only loan money: an empty state, '
      'no rows', (WidgetTester tester) async {
    await pumpVaultRoute(
      tester,
      overrides: VaultScenario(entries: const <VaultEntry>[]).overrides(),
    );
    await tapVaultMenuItem(tester, 'vault_reverse');
    expect(_key('vault_reverse_picker'), findsOneWidget);
    expect(_key('vault_reverse_empty'), findsOneWidget);
    expect(find.text('Nothing to reverse in this year'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // ---- T10: Bug 3 regression on the Vault ⋮ ----------------------------------
  testWidgets('S7-11 system back with the ⋮ open closes only the menu', (
    WidgetTester tester,
  ) async {
    final router = await pumpVaultRoute(
      tester,
      overrides: VaultScenario().overrides(),
      location: AppRoutes.home,
    );
    router.push(AppRoutes.vault);
    await pumpFrames(tester);
    await openVaultMenu(tester);
    expect(_key('vault_transfer'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await pumpFrames(tester);
    expect(_key('vault_transfer'), findsNothing);
    expect(_key('vault_cash_card'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_key('vault_cash_card'), findsNothing);
    expect(find.text('home'), findsOneWidget);
  });

  // ---- T11: owner-only gating ------------------------------------------------
  testWidgets('S7-12 collector and loading role: no balance, bar, tabs or '
      'Set up; vaultReadable false; /vault redirects', (
    WidgetTester tester,
  ) async {
    for (final role in <Role?>[Role.collector, null]) {
      await pumpVaultRoute(
        tester,
        overrides: VaultScenario().overrides(role: role),
      );
      expect(_key('vault_cash_card'), findsNothing, reason: '$role');
      expect(_key('vault_action_bar'), findsNothing, reason: '$role');
      expect(_key('vault_tabs'), findsNothing, reason: '$role');
      expect(_key('vault_set_up'), findsNothing, reason: '$role');
      final c = ProviderContainer(
        overrides: <Override>[currentRoleProvider.overrideWithValue(role)],
      );
      addTearDown(c.dispose);
      expect(c.read(vaultReadableProvider), isFalse, reason: '$role');
    }
    expect(vaultRedirect(Role.collector), AppRoutes.home);
    expect(vaultRedirect(null), AppRoutes.home);
    expect(vaultRedirect(Role.owner), isNull);
  });

  // ---- T12: no-Vault card at both widths, white filled label ----------------
  for (final width in <double>[360, 1200]) {
    testWidgets('S7-13 no Vault at ${width.toInt()} × 1.3: one card, a white '
        '"Set up Vault" label, nothing overflows', (WidgetTester tester) async {
      await pumpVaultRoute(
        tester,
        overrides: VaultScenario(
          settingsNull: true,
          company: vaultCompany(),
        ).overrides(),
        width: width,
        textScale: 1.3,
      );
      expect(tester.takeException(), isNull);
      expect(tester.widget(_key('vault_set_up')), isA<FilledButton>());
      final label = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: _key('vault_set_up'),
          matching: find.text('Set up Vault'),
        ),
      );
      expect(label.text.style!.color, AppColors.onPrimary);
      expect(
        tester.getSize(_key('vault_set_up')).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
      expect(_key('vault_action_bar'), findsNothing);
    });
  }

  // ---- T13: lender row navigation -------------------------------------------
  testWidgets('S7-14 Lenders tab: a lender row opens that lender', (
    WidgetTester tester,
  ) async {
    await pumpVaultRoute(
      tester,
      overrides: VaultScenario(lenders: <VaultLender>[_lender]).overrides(),
    );
    await selectVaultTab(tester, 'Lenders');
    await tester.ensureVisible(_key('vault_lender_row_${_lender.id}'));
    await tester.tap(_key('vault_lender_row_${_lender.id}'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<LendersScreen>(find.byType(LendersScreen)).lenderId,
      _lender.id,
    );
    expect(tester.takeException(), isNull);
  });

  // ---- T14: D9 static scan ---------------------------------------------------
  test('S7-15 D9: the Sprint 7 Vault files use tokens only', () {
    final files = <String>[
      'lib/features/vault/presentation/screens/vault_home_screen.dart',
      'lib/features/vault/presentation/widgets/vault_balance_card.dart',
      'lib/features/vault/presentation/widgets/vault_accounts_card.dart',
      'lib/features/vault/presentation/widgets/vault_year_card.dart',
      'lib/features/vault/presentation/widgets/vault_item_tile.dart',
      'lib/features/vault/presentation/widgets/vault_lenders_tab.dart',
      'lib/features/vault/presentation/widgets/vault_export_sheet.dart',
      'lib/features/vault/presentation/widgets/vault_reverse_picker.dart',
      'lib/features/vault/presentation/widgets/vault_export_bar.dart',
      'lib/core/widgets/list_detail_layout.dart',
      'lib/core/widgets/action_bar.dart',
    ];
    final bad = <RegExp>[
      RegExp(r'Color\(0x'),
      RegExp(r'(?<![A-Za-z])Colors\.(?!transparent)\w'),
      RegExp(r'fontSize\s*:'),
      RegExp(r'BoxShadow\('),
      RegExp(r'DateTime\.now\(\)'),
      RegExp(r'EdgeInsets\.\w+\([^)]*\b[1-9]\d*(\.\d+)?\b'),
      RegExp(r'circular\(\s*[1-9]'),
      RegExp(r'SizedBox\((width|height):\s*[1-9]'),
      RegExp(r'Text\(\s*(formatInr|.*\.paise)'),
    ];
    final hits = <String>[];
    for (final f in files) {
      final lines = File(f).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final l = lines[i];
        if (l.trimLeft().startsWith('//')) continue;
        for (final r in bad) {
          if (r.hasMatch(l)) hits.add('$f:${i + 1}: ${l.trim()}');
        }
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
    expect(
      File(
        'lib/features/vault/presentation/widgets/vault_cash_card.dart',
      ).existsSync(),
      isFalse,
    );
  });

  // ---- Device QA 26 Dec: clipped rows covered the card border -----------
  testWidgets('S7-16 no clipped card paints its border under its rows '
      '(Accounts, Year entries, Lenders)', (WidgetTester tester) async {
    await pumpVaultRoute(tester, overrides: VaultScenario().overrides());
    void check(String where) {
      for (final clip in find.byType(ClipRRect).evaluate()) {
        DecoratedBox? bg;
        clip.visitAncestorElements((Element e) {
          final w = e.widget;
          if (w is DecoratedBox &&
              w.position == DecorationPosition.background) {
            bg = w;
            return false;
          }
          return true;
        });
        final d = bg?.decoration;
        final border = d is BoxDecoration ? d.border : null;
        expect(
          border == null || !border.isUniform || border.top.width == 0,
          isTrue,
          reason:
              '$where: a ClipRRect under a background border '
              '(rows would cover it; use AppDecorations.cardOutline)',
        );
      }
    }

    check('home');
    for (final tab in <String>['Year', 'Lenders']) {
      await selectVaultTab(tester, tab);
      check(tab);
    }
  });
}
