import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/clock_provider.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/contracts/application/ledger_providers.dart'
    show companyContractEventsProvider;
import 'package:nordic_ledger/features/promises/application/promise_providers.dart'
    show companyPromisesProvider;
import 'package:nordic_ledger/features/vault/application/vault_providers.dart'
    hide vaultSettings;
import 'package:nordic_ledger/features/vault/application/vault_xirr_providers.dart';
import 'package:nordic_ledger/features/vault/data/vault_ledger_repository.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/lenders_screen.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_home_screen.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_set_up_screen.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_settings_screen.dart';
import 'package:nordic_ledger/features/vault/presentation/widgets/lender_entry_sheet.dart'
    show lenderInterestPage;

import '../../domain/ledger/ledger_fixtures.dart' show tx;
import '../../domain/vault/vault_fixtures.dart';
import 'vault_test_support.dart' show kVaultCid, kOwnerUid, rs, vaultCompany;

final DateTime kSynced = DateTime.utc(2026, 12, 17, 6);

/// Synced (the server has acknowledged it).
VaultEntry synced(VaultEntry e) => e.copyWith(recordedAt: kSynced);

/// The Vault home scenario (start 1 Apr 2026, today 17 Dec 2026):
/// - opening Cash ₹5,00,000 and HDFC Current ··4521 (default) ₹20,00,000;
/// - a loan paid out of Cash ₹1,00,000 on 1 May, a UPI collection
///   ₹11,000 on 1 Jun (→ HDFC, the default bank);
/// - capital added ₹1,00,000 into HDFC on 20 Nov, **not yet synced**;
/// - a ₹2,00,000 transfer Cash → HDFC on 1 Dec;
/// - a ₹3,000 Fuel expense from Cash on 16 Dec, reversed on 17 Dec.
///
/// Cash ₹2,00,000 + HDFC ₹23,11,000 = ₹25,11,000.
final class VaultScenario {
  VaultScenario({
    CivilDate? startOn,
    List<VaultEntry>? entries,
    List<LedgerTransaction>? loanTxs,
    this.company,
    this.settingsNull = false,
    this.lenders = const <VaultLender>[],
    this.entriesStream,
    this.promisesStream,
    this.eventsStream,
    VaultLedgerData ledger = VaultLedgerData.empty,
  }) : startOn = startOn ?? const CivilDate(2026, 4, 1),
       entries = entries ?? _defaultEntries(startOn),
       loanTxs = loanTxs ?? _defaultTxs(),
       ledgerRepo = FakeVaultLedgerRepository(ledger);

  final CivilDate startOn;
  final List<VaultEntry> entries;
  final List<LedgerTransaction> loanTxs;
  final Company? company;
  final bool settingsNull;
  final List<VaultLender> lenders;

  /// Replaces [entries] with a live stream (later emissions = new entries).
  final Stream<List<VaultEntry>>? entriesStream;

  /// The company's live promise docs (default: none, no Firestore).
  final Stream<List<Promise>>? promisesStream;

  /// The company's live contract events (default: none, no Firestore).
  final Stream<List<ContractEvent>>? eventsStream;

  /// What the XIRR's one-shot FY load returns (no Firestore).
  final FakeVaultLedgerRepository ledgerRepo;

  static final VaultEntry fuel = synced(
    entry(
      VaultEntryType.expense,
      rs(3000),
      const CivilDate(2026, 12, 16),
      id: 'fuel',
      categoryId: 'fuel',
      note: 'Bike fuel',
    ),
  );

  static List<VaultEntry> _defaultEntries(CivilDate? start) {
    final s = start ?? const CivilDate(2026, 4, 1);
    return <VaultEntry>[
      synced(
        entry(VaultEntryType.openingCapital, rs(500000), s, id: 'open-cash'),
      ),
      synced(
        entry(
          VaultEntryType.openingCapital,
          rs(2000000),
          s,
          id: 'open-hdfc',
          accountId: hdfc,
        ),
      ),
      // Pending: recordedAt is still the unresolved server timestamp.
      entry(
        VaultEntryType.capitalAdded,
        rs(100000),
        const CivilDate(2026, 11, 20),
        id: 'capital',
        accountId: hdfc,
      ),
      synced(
        entry(
          VaultEntryType.transfer,
          rs(200000),
          const CivilDate(2026, 12, 1),
          id: 'move',
          toAccountId: hdfc,
        ),
      ),
      fuel,
      synced(reversalOf(fuel, const CivilDate(2026, 12, 17))),
    ];
  }

  static List<LedgerTransaction> _defaultTxs() => <LedgerTransaction>[
    tx(
      'c1',
      rs(100000),
      const CivilDate(2026, 5, 1),
      type: TxType.disbursement,
      id: 'payout',
    ).copyWith(recordedAt: kSynced, borrowerName: 'Meena S.', loanNo: 4),
    tx(
      'c1',
      rs(11000),
      const CivilDate(2026, 6, 1),
      id: 'collect',
    ).copyWith(recordedAt: kSynced, borrowerName: 'Meena S.', loanNo: 4),
  ];

  List<VaultAccount> get accounts => <VaultAccount>[
    vaultAccount('cash'),
    vaultAccount(hdfc, name: 'HDFC Current').copyWith(last4: '4521'),
  ];

  Company get theCompany =>
      company ?? vaultCompany(enabled: true, defaultBank: hdfc);

  List<Override> overrides({
    Role? role = Role.owner,
    CivilDate today = const CivilDate(2026, 12, 17),
  }) => <Override>[
    clockProvider.overrideWithValue(
      FixedClock.ist(today.year, today.month, today.day, 11),
    ),
    activeCompanyIdProvider.overrideWithValue(
      const AsyncData<String?>(kVaultCid),
    ),
    currentUidProvider.overrideWithValue(kOwnerUid),
    currentRoleProvider.overrideWithValue(role),
    activeCompanyProvider.overrideWith(
      (Ref ref) => Stream<Company?>.value(theCompany),
    ),
    vaultSettingsProvider.overrideWith(
      (Ref ref) => Stream<VaultSettings?>.value(
        settingsNull ? null : vaultSettings(startOn),
      ),
    ),
    vaultAccountsProvider.overrideWith(
      (Ref ref) => Stream<List<VaultAccount>>.value(accounts),
    ),
    vaultEntriesProvider.overrideWith(
      (Ref ref) => entriesStream ?? Stream<List<VaultEntry>>.value(entries),
    ),
    vaultCategoriesProvider.overrideWith(
      (Ref ref) => Stream<List<VaultCategory>>.value(const <VaultCategory>[]),
    ),
    vaultLoanTransactionsProvider.overrideWith(
      (Ref ref) => Stream<List<LedgerTransaction>>.value(loanTxs),
    ),
    vaultCancelledContractsProvider.overrideWith(
      (Ref ref) => Stream<List<Contract>>.value(const <Contract>[]),
    ),
    vaultLendersProvider.overrideWith(
      (Ref ref) => Stream<List<VaultLender>>.value(lenders),
    ),
    companyPromisesProvider.overrideWith(
      (Ref ref) =>
          promisesStream ?? Stream<List<Promise>>.value(const <Promise>[]),
    ),
    companyContractEventsProvider.overrideWith(
      (Ref ref) =>
          eventsStream ??
          Stream<List<ContractEvent>>.value(const <ContractEvent>[]),
    ),
    ...xirrOverrides(ledgerRepo),
  ];
}

/// The XIRR's FY load from [repo], solved inline (no isolate) with no
/// debounce (one microtask).
List<Override> xirrOverrides(VaultLedgerRepository repo) => <Override>[
  vaultLedgerRepositoryProvider.overrideWithValue(repo),
  vaultXirrRunnerProvider.overrideWithValue(
    (VaultXirrJob job) async => runVaultXirrJob(job),
  ),
  vaultXirrDebounceProvider.overrideWithValue(Duration.zero),
];

/// A [VaultLedgerRepository] that returns [data] (settable) and counts the
/// loads.
final class FakeVaultLedgerRepository extends VaultLedgerRepository {
  FakeVaultLedgerRepository(this.data)
    : super(firestore: FakeFirebaseFirestore());

  VaultLedgerData data;

  /// Thrown by [load] when set.
  Object? failWith;
  int loads = 0;

  @override
  Future<VaultLedgerData> load(
    String cid,
    FinancialYear fy, {
    required CivilDate startOn,
    required CivilDate today,
  }) async {
    loads++;
    final e = failWith;
    if (e != null) throw e;
    return data;
  }
}

/// Pumps a minimal router (`/`, `/vault`, `/vault/setup`,
/// `/vault/settings`) at [width] and [textScale], starting at [location].
Future<GoRouter> pumpVaultRoute(
  WidgetTester tester, {
  required List<Override> overrides,
  String location = AppRoutes.vault,
  double width = 360,
  double height = 1800,
  double textScale = 1,
  Widget Function()? home,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final router = GoRouter(
    initialLocation: location,
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) =>
            const Scaffold(body: Text('root')),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (BuildContext context, GoRouterState state) =>
            const Scaffold(body: Text('home')),
      ),
      GoRoute(
        path: AppRoutes.vault,
        builder: (BuildContext context, GoRouterState state) =>
            home?.call() ?? const VaultHomeScreen(),
        routes: <RouteBase>[
          GoRoute(
            path: 'setup',
            builder: (BuildContext context, GoRouterState state) =>
                const VaultSetUpScreen(),
          ),
          GoRoute(
            path: 'settings',
            builder: (BuildContext context, GoRouterState state) =>
                const VaultSettingsScreen(),
          ),
          GoRoute(
            path: 'lenders',
            builder: (BuildContext context, GoRouterState state) =>
                const LendersScreen(),
            routes: <RouteBase>[
              GoRoute(
                path: ':id',
                builder: (BuildContext context, GoRouterState state) =>
                    LendersScreen(lenderId: state.pathParameters['id']),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'interest',
                    pageBuilder: (BuildContext context, GoRouterState state) =>
                        lenderInterestPage(state),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  await pumpFrames(tester);
  return router;
}

Future<void> pumpFrames(WidgetTester tester, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Opens the Vault home's ⋮ (Transfer, Reverse an entry, Export statement,
/// Vault settings; Sprint 7 Task 15).
Future<void> openVaultMenu(WidgetTester tester) async {
  final menu = find.byKey(const ValueKey<String>('vault_menu'));
  await tester.ensureVisible(menu);
  await tester.tap(menu);
  await pumpFrames(tester);
}

/// Opens the ⋮ and taps its item [key].
Future<void> tapVaultMenuItem(WidgetTester tester, String key) async {
  await openVaultMenu(tester);
  await tester.tap(find.byKey(ValueKey<String>(key)));
  await pumpFrames(tester);
}

/// Selects the Vault home tab [label] (Year, Returns, Lenders).
Future<void> selectVaultTab(WidgetTester tester, String label) async {
  final tab = find.descendant(
    of: find.byKey(const ValueKey<String>('vault_tabs')),
    matching: find.text(label),
  );
  await tester.ensureVisible(tab.first);
  await tester.tap(tab.first);
  await pumpFrames(tester);
}
