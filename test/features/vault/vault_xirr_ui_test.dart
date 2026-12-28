import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/xirr.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/dashboard_screen.dart';
import 'package:nordic_ledger/features/vault/application/vault_providers.dart'
    hide vaultSettings;
import 'package:nordic_ledger/features/vault/application/vault_xirr_providers.dart';
import 'package:nordic_ledger/features/vault/data/vault_ledger_repository.dart';
import 'package:nordic_ledger/features/vault/presentation/widgets/vault_card.dart';

import '../../domain/ledger/ledger_fixtures.dart'
    show installment, makeContract, tx;
import '../../domain/vault/vault_fixtures.dart';
import '../dashboard/dashboard_test_support.dart' show pumpLedgerScreen;
import 'vault_test_support.dart' show rs, vaultCompany;
import 'vault_ui_support.dart';

// Task 14: the XIRR panel + explainer on the Vault home and the dashboard
// Vault card, on the G-4 worked example (FY 2026-27, start 1 Apr 2026,
// today 31 Mar 2027).

const CivilDate _start = CivilDate(2026, 4, 1);
const CivilDate _yearEnd = CivilDate(2027, 3, 31);
const FinancialYear _fy = FinancialYear(2026);

Finder _key(String k) => find.byKey(ValueKey<String>(k));

Finder _in(String key, String text) =>
    find.descendant(of: _key(key), matching: find.text(text));

final Contract _loan = makeContract(
  id: 'c1',
  loanNo: 7,
  borrowerName: 'Anita Sharma',
  sanctioned: rs(110000),
  installment: rs(60000),
  frequency: Frequency.monthly,
  weekday: null,
  monthDay: 1,
  firstDue: const CivilDate(2026, 10, 1),
  disbursedOn: _start,
  netDisbursed: rs(100000),
);

List<LedgerTransaction> _txs() => <LedgerTransaction>[
  tx(
    'c1',
    rs(100000),
    _start,
    type: TxType.disbursement,
    id: 'c1-disb',
  ).copyWith(recordedAt: kSynced, loanNo: 7, borrowerName: 'Anita Sharma'),
  tx(
    'c1',
    rs(60000),
    const CivilDate(2026, 10, 1),
    id: 'c1-pay',
  ).copyWith(recordedAt: kSynced, loanNo: 7, borrowerName: 'Anita Sharma'),
];

VaultLedgerData _ledger(CivilDate secondDue) => VaultLedgerData(
  contracts: <Contract>[_loan],
  installments: <Installment>[
    installment(_loan, 1, const CivilDate(2026, 10, 1), rs(60000)),
    installment(_loan, 2, secondDue, rs(50000)),
  ],
  transactions: _txs(),
  events: const <ContractEvent>[],
  promises: const <Promise>[],
);

final VaultLender _lender = VaultLender(
  id: 'l1',
  name: 'Ramesh Capital',
  nameLower: 'ramesh capital',
  interestType: LenderInterestType.monthlyOnOutstanding,
  dueDay: 1,
  rates: const <LenderRate>[LenderRate(from: _start, rateBps: 100)],
  openingPrincipal: Money.zero,
  activityId: 'act-l1',
  recordedBy: 'uid-owner',
  recordedByName: 'Kani',
  clientRecordedAt: vt0,
  deviceId: 'dev',
);

VaultEntry _lenderEntry(VaultEntryType type, int rupees, CivilDate on) =>
    synced(
      entry(
        type,
        rs(rupees),
        on,
        id: '${type.name}-$on',
        accountId: hdfc,
        lenderId: 'l1',
      ),
    );

List<VaultEntry> _entries({bool lender = true}) => <VaultEntry>[
  synced(
    entry(VaultEntryType.openingCapital, rs(500000), _start, id: 'open-cash'),
  ),
  synced(
    entry(
      VaultEntryType.openingCapital,
      rs(200000),
      _start,
      id: 'open-hdfc',
      accountId: hdfc,
    ),
  ),
  if (lender) ...<VaultEntry>[
    _lenderEntry(VaultEntryType.lenderReceived, 50000, _start),
    _lenderEntry(
      VaultEntryType.lenderPrincipalRepaid,
      50000,
      const CivilDate(2026, 10, 1),
    ),
    _lenderEntry(
      VaultEntryType.lenderInterestPaid,
      3000,
      const CivilDate(2026, 10, 1),
    ),
  ],
];

/// G-4: lending 14.1%, net of funding 15.1% (or −63.9% lending when the
/// last ₹50,000 is 120 days overdue).
VaultScenario _g4({
  bool overdue = false,
  Stream<List<VaultEntry>>? entriesStream,
}) => VaultScenario(
  entries: _entries(),
  entriesStream: entriesStream,
  loanTxs: _txs(),
  lenders: <VaultLender>[_lender],
  ledger: _ledger(
    overdue ? const CivilDate(2026, 12, 1) : const CivilDate(2027, 4, 1),
  ),
);

/// No loan money and no lender: nothing to solve.
VaultScenario _empty() => VaultScenario(
  entries: _entries(lender: false),
  loanTxs: const <LedgerTransaction>[],
);

Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  });
  await pumpFrames(tester);
}

Future<void> _scrollTo(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  group('formatXirrRate', () {
    test('one decimal, minus sign, no rate → null', () {
      expect(formatXirrRate(const XirrResult.ok(0.14096)), '14.1%');
      expect(formatXirrRate(const XirrResult.ok(-0.63899)), '−63.9%');
      expect(formatXirrRate(const XirrResult.ok(-0.0001)), '0.0%');
      expect(formatXirrRate(const XirrResult.notEnoughData()), isNull);
      expect(formatXirrRate(const XirrResult.noConvergence()), isNull);
    });
  });

  group('vaultXirrProvider', () {
    ProviderContainer container(VaultScenario s, {Role role = Role.owner}) {
      final c = ProviderContainer(
        overrides: s.overrides(role: role, today: _yearEnd),
      );
      addTearDown(c.dispose);
      return c;
    }

    test('G-4: both views from the FY load and the live Vault', () async {
      final s = _g4();
      final c = container(s);
      final sub = c.listen(vaultXirrProvider(_fy), (_, _) {});
      addTearDown(sub.close);
      final f = (await c.read(vaultXirrProvider(_fy).future))!;
      expect(f.lending.rate! * 100, closeTo(14.1, 0.1));
      expect(f.netOfFunding.rate! * 100, closeTo(15.1, 0.1));
      expect(f.complete, isTrue);
      expect(f.excludedLoanCount, 0);
      expect(s.ledgerRepo.loads, 1);
    });

    test('a Vault change re-loads and re-solves (debounced); the old '
        'figures stay meanwhile', () async {
      final entries = StreamController<List<VaultEntry>>()..add(_entries());
      addTearDown(entries.close);
      final s = _g4(entriesStream: entries.stream);
      final c = container(s);
      final sub = c.listen(vaultXirrProvider(_fy), (_, _) {});
      addTearDown(sub.close);
      final first = (await c.read(vaultXirrProvider(_fy).future))!;
      expect(first.netOfFunding.rate! * 100, closeTo(15.1, 0.1));
      expect(s.ledgerRepo.loads, 1);

      // Another interest payment to the lender: the net view moves.
      entries.add(<VaultEntry>[
        ..._entries(),
        _lenderEntry(
          VaultEntryType.lenderInterestPaid,
          1000,
          const CivilDate(2027, 1, 1),
        ),
      ]);
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(s.ledgerRepo.loads, 2);
      final second = c.read(vaultXirrProvider(_fy)).value!;
      expect(identical(second, first), isFalse);
      expect(second.lending.rate! * 100, closeTo(14.1, 0.1));
      expect(
        second.netOfFunding.rate!,
        isNot(closeTo(first.netOfFunding.rate!, 1e-6)),
      );
    });

    test('a collector: null, no load, no Vault listener', () async {
      final s = _g4();
      final c = container(s, role: Role.collector);
      expect(await c.read(vaultXirrProvider(_fy).future), isNull);
      expect(s.ledgerRepo.loads, 0);
      expect(c.exists(vaultEntriesProvider), isFalse);
      expect(c.exists(vaultLoanTransactionsProvider), isFalse);
      expect(c.exists(vaultFlowsProvider), isFalse);
    });

    test('before set-up: null, no load', () async {
      final s = VaultScenario(settingsNull: true);
      final c = container(s);
      final sub = c.listen(vaultXirrProvider(_fy), (_, _) {});
      addTearDown(sub.close);
      expect(await c.read(vaultXirrProvider(_fy).future), isNull);
      expect(s.ledgerRepo.loads, 0);
    });

    test('a load error surfaces as an error (not as a rate)', () async {
      final s = _g4();
      final c = ProviderContainer(overrides: s.overrides(today: _yearEnd));
      addTearDown(c.dispose);
      s.ledgerRepo.failWith = StateError('boom');
      final sub = c.listen(vaultXirrProvider(_fy), (_, _) {});
      addTearDown(sub.close);
      await expectLater(
        c.read(vaultXirrProvider(_fy).future),
        throwsA(isA<StateError>()),
      );
    });
  });

  for (final (double width, double scale) in <(double, double)>[
    (360, 1),
    (360, 1.3),
    (1024, 1),
    (1024, 1.3),
  ]) {
    group('Vault home at ${width.toInt()}dp × $scale', () {
      testWidgets('G-4: both XIRRs and the explainer (flows used)', (
        WidgetTester tester,
      ) async {
        await pumpVaultRoute(
          tester,
          overrides: _g4().overrides(today: _yearEnd),
          width: width,
          height: 2400,
          textScale: scale,
        );
        await _settle(tester);
        // Sprint 7: the XIRR lives in the Returns tab.
        await selectVaultTab(tester, 'Returns');
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(_in('vault_xirr_lending', '14.1%'), findsOneWidget);
        expect(_in('vault_xirr_net', '15.1%'), findsOneWidget);
        expect(find.text('Return on lending'), findsOneWidget);
        expect(find.text('Return after funding costs'), findsOneWidget);
        expect(_key('vault_xirr_not_counted'), findsNothing);

        await _scrollTo(tester, _key('vault_xirr_how'));
        expect(
          tester.getSize(_key('vault_xirr_how')).height,
          greaterThanOrEqualTo(48),
        );
        await tester.tap(_key('vault_xirr_how'));
        await pumpFrames(tester);
        expect(tester.takeException(), isNull);
        expect(_key('vault_xirr_explainer'), findsOneWidget);
        expect(find.text('Loan money used (3)'), findsOneWidget);
        expect(find.text('Loan paid out · #7 Anita Sharma'), findsOneWidget);
        expect(
          find.text('Still open at the end · #7 Anita Sharma'),
          findsOneWidget,
        );
        expect(find.text('+₹50,000'), findsWidgets);
        expect(find.text('Received from Ramesh Capital'), findsOneWidget);
        expect(find.text('Interest paid to Ramesh Capital'), findsOneWidget);
        expect(
          find.text('Loans left out, 90+ days overdue (0)'),
          findsOneWidget,
        );
        await _scrollTo(tester, _key('vault_xirr_got_it'));
        await tester.tap(_key('vault_xirr_got_it'));
        await pumpFrames(tester);
        expect(_key('vault_xirr_explainer'), findsNothing);
      });

      testWidgets('90+ days overdue: valued at ₹0, noted, listed apart', (
        WidgetTester tester,
      ) async {
        await pumpVaultRoute(
          tester,
          overrides: _g4(overdue: true).overrides(today: _yearEnd),
          width: width,
          height: 2400,
          textScale: scale,
        );
        await _settle(tester);
        // Sprint 7: the XIRR lives in the Returns tab.
        await selectVaultTab(tester, 'Returns');
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(_in('vault_xirr_lending', '−63.9%'), findsOneWidget);
        expect(_key('vault_xirr_not_counted'), findsOneWidget);
        await _scrollTo(tester, _key('vault_xirr_how'));
        await tester.tap(_key('vault_xirr_how'));
        await pumpFrames(tester);
        expect(
          find.text('Loans left out, 90+ days overdue (1)'),
          findsOneWidget,
        );
        expect(find.text('120 days overdue on 31 Mar 2027'), findsOneWidget);
        // Not a flow: no closing value row for the loan.
        expect(
          find.text('Still open at the end · #7 Anita Sharma'),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('no flows: "Not enough data", never 0%', (
        WidgetTester tester,
      ) async {
        await pumpVaultRoute(
          tester,
          overrides: _empty().overrides(today: _yearEnd),
          width: width,
          height: 2400,
          textScale: scale,
        );
        await _settle(tester);
        // Sprint 7: the XIRR lives in the Returns tab.
        await selectVaultTab(tester, 'Returns');
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(_in('vault_xirr_lending', 'Not enough data'), findsOneWidget);
        expect(_in('vault_xirr_net', 'Not enough data'), findsOneWidget);
        expect(find.textContaining('0.0%'), findsNothing);
        expect(_key('vault_xirr_error'), findsNothing);
      });
    });

    group('dashboard VaultCard at ${width.toInt()}dp × $scale', () {
      Widget card() =>
          const Scaffold(body: SingleChildScrollView(child: VaultCard()));

      testWidgets('owner: cash in hand, Cash vs bank, both XIRRs', (
        WidgetTester tester,
      ) async {
        await pumpVaultRoute(
          tester,
          overrides: _g4().overrides(today: _yearEnd),
          width: width,
          textScale: scale,
          home: card,
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
        // Cash 5,00,000 − 1,00,000 = 4,00,000; HDFC 2,00,000 + 60,000
        // collected + 50,000 received − 53,000 repaid = 2,57,000.
        expect(_in('vault_card_total', '₹6,57,000'), findsOneWidget);
        expect(_in('vault_card_cash', '₹4,00,000'), findsOneWidget);
        expect(_in('vault_card_bank', '₹2,57,000'), findsOneWidget);
        expect(_in('vault_card_xirr_lending', '14.1%'), findsOneWidget);
        expect(_in('vault_card_xirr_net', '15.1%'), findsOneWidget);
        expect(_in('vault_card_fy', 'FY 2026-27'), findsOneWidget);
        expect(
          tester.getSize(_key('vault_card')).height,
          greaterThanOrEqualTo(48),
        );
        final semantics = tester.getSemantics(_key('vault_card'));
        expect(semantics.label, contains('Return on lending 14.1%'));
      });

      testWidgets('owner, no flows: "Not enough data" on the card', (
        WidgetTester tester,
      ) async {
        await pumpVaultRoute(
          tester,
          overrides: _empty().overrides(today: _yearEnd),
          width: width,
          textScale: scale,
          home: card,
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(
          _in('vault_card_xirr_lending', 'Not enough data'),
          findsOneWidget,
        );
        expect(_in('vault_card_xirr_net', 'Not enough data'), findsOneWidget);
      });

      testWidgets('owner before set-up: "Set up Vault", no Vault listener', (
        WidgetTester tester,
      ) async {
        final s = VaultScenario(
          settingsNull: true,
          company: vaultCompany(enabled: false),
        );
        await pumpVaultRoute(
          tester,
          overrides: s.overrides(today: _yearEnd),
          width: width,
          textScale: scale,
          home: card,
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
        expect(_key('vault_card_set_up'), findsOneWidget);
        expect(_key('vault_card_set_up_button'), findsOneWidget);
        expect(_key('vault_card'), findsNothing);
        final c = ProviderScope.containerOf(
          tester.element(find.byType(VaultCard)),
        );
        expect(c.exists(vaultEntriesProvider), isFalse);
        expect(s.ledgerRepo.loads, 0);
      });
    });
  }

  for (final width in <double>[400, 1024]) {
    testWidgets('collector dashboard @${width.toInt()}: unchanged, no Vault '
        'card and no Vault provider', (WidgetTester tester) async {
      await pumpLedgerScreen(
        tester,
        const DashboardScreen(),
        width: width,
        height: 2600,
        role: Role.collector,
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(_key('vault_card'), findsNothing);
      expect(_key('vault_card_set_up'), findsNothing);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(DashboardScreen)),
      );
      expect(c.exists(vaultEntriesProvider), isFalse);
      expect(c.exists(vaultBalancesProvider), isFalse);
      expect(c.exists(vaultFlowsProvider), isFalse);
      expect(c.exists(vaultLedgerRepositoryProvider), isFalse);
    });
  }

  // Device QA 26 Dec: the FY pill was cut to "FY 2026-…" at 412dp. Real
  // fonts (not the test font) so the widths match the device. Kept last:
  // the loaded fonts stay for the rest of this file.
  group('VaultCard FY pill with the bundled fonts', () {
    for (final (double width, double scale) in <(double, double)>[
      (412, 1),
      (360, 1),
      (360, 1.3),
    ]) {
      testWidgets('${width.toInt()}dp × $scale: "FY 2026-27" is never cut', (
        WidgetTester tester,
      ) async {
        await tester.runAsync(() async {
          for (final (family, asset) in <(String, String)>[
            ('Inter', 'assets/fonts/inter/Inter-Variable.ttf'),
            (
              'PlusJakartaSans',
              'assets/fonts/plus_jakarta_sans/PlusJakartaSans-Variable.ttf',
            ),
          ]) {
            await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
          }
        });
        await pumpVaultRoute(
          tester,
          overrides: _g4().overrides(today: _yearEnd),
          width: width,
          textScale: scale,
          home: () =>
              const Scaffold(body: SingleChildScrollView(child: VaultCard())),
        );
        await _settle(tester);
        expect(tester.takeException(), isNull);
        final pill = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: _key('vault_card_fy'),
            matching: find.text('FY 2026-27'),
          ),
        );
        expect(pill.didExceedMaxLines, isFalse);
        final title = tester.renderObject<RenderParagraph>(
          find.descendant(of: _key('vault_card'), matching: find.text('Vault')),
        );
        expect(title.didExceedMaxLines, isFalse, reason: '"Vault" is cut');
      });
    }
  });
}
