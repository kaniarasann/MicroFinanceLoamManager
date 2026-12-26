// Tester — UX redesign Sprint 4 (atoms, contractNoticesFor, More hub).
// Targeted gap tests on top of the team's own suites.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/app.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/core/widgets/action_bar.dart';
import 'package:nordic_ledger/core/widgets/detail_section.dart';
import 'package:nordic_ledger/core/widgets/detail_tabs.dart';
import 'package:nordic_ledger/core/widgets/notice_stack.dart';
import 'package:nordic_ledger/core/widgets/speed_dial_fab.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/activity/presentation/screens/activity_screen.dart';
import 'package:nordic_ledger/features/company/presentation/widgets/company_switcher_sheet.dart';
import 'package:nordic_ledger/features/contracts/application/contract_notices.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/dashboard/presentation/screens/home_screen.dart';
import 'package:nordic_ledger/features/onboarding/presentation/screens/join_company_screen.dart';
import 'package:nordic_ledger/features/reports/presentation/screens/reports_screen.dart';
import 'package:nordic_ledger/features/settings/presentation/screens/more_hub_screen.dart';
import 'package:nordic_ledger/features/settings/presentation/screens/settings_screen.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_home_screen.dart';

import '../domain/ledger/ledger_fixtures.dart';
import '../features/settings/settings_test_support.dart';
import '../helpers/pump_app.dart';

Finder _key(String k) => find.byKey(ValueKey<String>(k));

ProviderContainer _container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(App)));

void _go(WidgetTester tester, String location) =>
    _container(tester).read(appRouterProvider).go(location);

int _selected(WidgetTester tester) {
  final bar = find.byType(NavigationBar);
  if (bar.evaluate().isNotEmpty) {
    return tester.widget<NavigationBar>(bar).selectedIndex;
  }
  return tester
      .widget<NavigationRail>(find.byType(NavigationRail))
      .selectedIndex!;
}

ContractView _view(Contract c, CivilDate today) {
  final inst = scheduleFor(c);
  return ContractView(
    projection: projectAny(
      contract: c,
      installments: inst,
      transactions: const <LedgerTransaction>[],
      events: const <ContractEvent>[],
      today: today,
    ),
    installments: inst,
    transactions: const <LedgerTransaction>[],
    events: const <ContractEvent>[],
  );
}

void main() {
  // ---------------------------------------------------------------- More
  group('More hub — role gates (B2/D7)', () {
    testWidgets('T1 collector: no Vault / Reports / Activity / Company '
        'settings by text, and deep links to them do not open the screens', (
      WidgetTester tester,
    ) async {
      await pumpSettingsApp(tester, role: 'collector', openMore: true);
      expect(find.byType(MoreHubScreen), findsOneWidget);
      for (final t in <String>[
        'Business',
        'Vault',
        'Set up Vault',
        'Reports',
        'Activity',
        'Company settings',
        'Members & invites',
      ]) {
        expect(find.text(t), findsNothing, reason: t);
      }
      // Role gate unchanged on the routes themselves.
      for (final (String route, Type screen) in <(String, Type)>[
        (AppRoutes.reports, ReportsScreen),
        (AppRoutes.vault, VaultHomeScreen),
        (AppRoutes.activity, ActivityScreen),
      ]) {
        _go(tester, route);
        await settle(tester);
        expect(find.byType(screen), findsNothing, reason: route);
      }
    });

    testWidgets('T2 collector at 600dp (rail): /home?tab=settings lands on '
        'More with More selected', (WidgetTester tester) async {
      await pumpSettingsApp(
        tester,
        role: 'collector',
        width: 700,
        height: 900,
        openSettings: false,
      );
      expect(find.byType(NavigationRail), findsOneWidget);
      _go(tester, AppRoutes.settings);
      await settle(tester);
      expect(find.byType(MoreHubScreen), findsOneWidget);
      expect(_selected(tester), HomeScreen.moreIndex);
      expect(tester.takeException(), isNull);
    });

    testWidgets('T3 owner /settings/app: no Profile, Reports, Vault, Company, '
        'Members, MPIN, sign-out or delete tiles', (WidgetTester tester) async {
      await pumpSettingsApp(tester, vaultEnabled: true);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('App settings'), findsOneWidget);
      for (final t in <String>[
        'Reports',
        'Vault',
        'Set up Vault',
        'Company settings',
        'Members & invites',
        'Change MPIN',
        'Sign out',
        'Delete account',
        'Switch company',
      ]) {
        expect(
          find.descendant(
            of: find.byType(SettingsScreen),
            matching: find.text(t),
          ),
          findsNothing,
          reason: t,
        );
      }
      expect(_key('settings_profile'), findsNothing);
      expect(_key('more_vault'), findsNothing);
    });

    testWidgets('T4 collector: TM-04 Join with a code is reachable through '
        'Switch company', (WidgetTester tester) async {
      await pumpSettingsApp(tester, role: 'collector', openMore: true);
      await tapSetting(tester, 'more_switch_company');
      expect(find.byType(CompanySwitcherSheet), findsOneWidget);
      await tester.tap(find.text('Join another company'));
      await settle(tester);
      expect(find.byType(JoinCompanyScreen), findsOneWidget);
    });

    for (final (double width, String role) in <(double, String)>[
      (360, 'collector'),
      (600, 'collector'),
      (600, 'owner'),
    ]) {
      testWidgets('T5 $role @${width.toInt()}dp ×1.3: no overflow on More, '
          'every row ≥ 48dp', (WidgetTester tester) async {
        await pumpSettingsApp(
          tester,
          role: role,
          width: width,
          height: 640,
          textScale: 1.3,
          openSettings: false,
        );
        _go(tester, AppRoutes.more);
        await settle(tester);
        expect(find.byType(MoreHubScreen), findsOneWidget);
        final scroll = tester.state<ScrollableState>(
          find
              .descendant(
                of: _key('more_hub'),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        final max = scroll.position.maxScrollExtent;
        for (var p = 0.0; p <= max; p += 200) {
          scroll.position.jumpTo(p);
          await tester.pump();
          expect(tester.takeException(), isNull, reason: 'at $p');
        }
        scroll.position.jumpTo(max);
        await tester.pump();
        expect(tester.takeException(), isNull);
        for (final k in <String>[
          'more_members',
          'more_switch_company',
          'more_change_mpin',
          'more_sign_out',
          'more_delete_account',
        ]) {
          await tester.ensureVisible(_key(k));
          await tester.pump();
          expect(
            tester.getSize(_key(k)).height,
            greaterThanOrEqualTo(48),
            reason: k,
          );
        }
      });
    }
  });

  // ---------------------------------------------------- contractNoticesFor
  group('contractNoticesFor', () {
    final overdueDay = d(2023, 11, 14);

    test('T6 control: an active loan two weeks in shows overdue', () {
      final n = contractNoticesFor(
        _view(makeContract(), overdueDay),
        role: Role.owner,
        today: overdueDay,
      );
      expect(
        n.map((ContractNotice x) => x.kind),
        contains(ContractNoticeKind.overdue),
      );
    });

    test('T7 cancelled-with-overdue (collector, rolled over to c2): overdue '
        'suppressed, link kept above cancelled', () {
      final c = makeContract(
        status: ContractStatus.cancelled,
      ).copyWith(rolledOverToContractId: 'c2');
      final n = contractNoticesFor(
        _view(c, overdueDay),
        role: Role.collector,
        today: overdueDay,
      );
      expect(n.map((ContractNotice x) => x.kind), <ContractNoticeKind>[
        ContractNoticeKind.rolledOverTo,
        ContractNoticeKind.cancelled,
      ]);
      expect(n.first.action!.type, NoticeActionType.openLinkedLoan);
      expect(n.first.action!.contractId, 'c2');
      expect(n.last.action, isNull);
      // Severity is non-increasing down the list.
      for (var i = 1; i < n.length; i++) {
        expect(
          n[i].severity.index,
          greaterThanOrEqualTo(n[i - 1].severity.index),
        );
      }
    });
  });

  // ---------------------------------------------------------------- atoms
  group('atoms', () {
    testWidgets('T8 SpeedDialFab: empty renders no FAB; one action is a '
        'plain extended FAB that fires without a scrim', (
      WidgetTester tester,
    ) async {
      await pumpThemed(
        tester,
        const SpeedDialFab(actions: <SpeedDialAction>[]),
      );
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.bySemanticsLabel('Actions'), findsNothing);
      expect(tester.getSize(find.byType(SpeedDialFab)), Size.zero);

      var taps = 0;
      await pumpThemed(
        tester,
        SpeedDialFab(
          actions: <SpeedDialAction>[
            SpeedDialAction(
              icon: Icons.add,
              label: 'New loan',
              onPressed: () => taps++,
            ),
          ],
        ),
      );
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.text('New loan'), findsOneWidget);
      await tester.tap(find.text('New loan'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(_key('speed_dial_scrim'), findsNothing);
    });

    testWidgets('T9 NoticeStack: one notice has no toggle; "2 more notices" '
        'expands then collapses', (WidgetTester tester) async {
      await pumpThemed(
        tester,
        const NoticeStack(notices: <Widget>[Text('N1')]),
      );
      expect(find.text('N1'), findsOneWidget);
      expect(find.textContaining('more notice'), findsNothing);

      await pumpThemed(
        tester,
        const SingleChildScrollView(
          child: NoticeStack(
            notices: <Widget>[Text('N1'), Text('N2'), Text('N3')],
            semanticsLabel: 'N1',
          ),
        ),
      );
      expect(find.text('N1'), findsOneWidget);
      expect(find.text('N2'), findsNothing);
      expect(find.text('N3'), findsNothing);
      expect(find.text('2 more notices'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('3 notices. Most important: N1')),
        findsOneWidget,
      );

      await tester.tap(find.text('2 more notices'));
      await tester.pumpAndSettle();
      expect(find.text('N2'), findsOneWidget);
      expect(find.text('N3'), findsOneWidget);
      expect(find.text(NoticeStack.fewerLabel), findsOneWidget);
      expect(
        tester.getSize(find.text(NoticeStack.fewerLabel)).height,
        greaterThan(0),
      );

      await tester.tap(find.text(NoticeStack.fewerLabel));
      await tester.pumpAndSettle();
      expect(find.text('N2'), findsNothing);
      expect(find.text('2 more notices'), findsOneWidget);
    });

    for (final bounded in <bool>[false, true]) {
      testWidgets(
        'T10 DetailTabs (${bounded ? 'bounded' : 'in a page '
                  'scroll'}): lazy build, built once, state kept, onChanged',
        (WidgetTester tester) async {
          final builds = <int>[0, 0, 0];
          final changes = <int>[];
          Widget tabBody(int i) => _Counter(
            key: ValueKey<String>('tab$i'),
            onBuild: () => builds[i]++,
          );
          final tabs = DetailTabs(
            onChanged: changes.add,
            tabs: <DetailTab>[
              for (final (int i, String l) in <(int, String)>[
                (0, 'Overview'),
                (1, 'Schedule'),
                (2, 'Activity'),
              ])
                DetailTab(label: l, builder: (_) => tabBody(i)),
            ],
          );
          await pumpThemed(
            tester,
            bounded
                ? SizedBox(height: 400, child: tabs)
                : SingleChildScrollView(child: tabs),
            width: 400,
          );
          expect(builds, <int>[1, 0, 0]);
          expect(_key('tab1'), findsNothing);
          expect(_key('tab2'), findsNothing);

          // Bump tab 0's state, then visit tab 2 and come back.
          await tester.tap(find.text('+0'));
          await tester.pump();
          expect(find.text('+1'), findsOneWidget);

          await tester.tap(find.text('Activity'));
          await tester.pumpAndSettle();
          expect(builds[1], 0, reason: 'Schedule never selected');
          expect(builds[2], 1);
          expect(changes, <int>[2]);

          await tester.tap(find.text('Overview'));
          await tester.pumpAndSettle();
          expect(builds[0], 1, reason: 'kept alive, not rebuilt from scratch');
          expect(find.text('+1'), findsOneWidget, reason: 'state kept');
          // Re-tapping the selected tab does not report a change.
          await tester.tap(find.text('Overview'));
          await tester.pumpAndSettle();
          expect(changes, <int>[2, 0]);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('T11 DetailSection: a collapsed body keeps its field text', (
      WidgetTester tester,
    ) async {
      await pumpThemed(
        tester,
        const SingleChildScrollView(
          child: DetailSection(
            title: 'More options',
            initiallyExpanded: true,
            child: TextField(key: ValueKey<String>('note')),
          ),
        ),
        width: 400,
      );
      await tester.enterText(_key('note'), 'Paid at shop');
      await tester.tap(find.text('More options'));
      await tester.pumpAndSettle();
      expect(_key('note').hitTestable(), findsNothing);
      await tester.tap(find.text('More options'));
      await tester.pumpAndSettle();
      expect(find.text('Paid at shop'), findsOneWidget);
      expect(
        tester
            .getSize(
              find
                  .ancestor(
                    of: find.text('More options'),
                    matching: find.byType(InkWell),
                  )
                  .first,
            )
            .height,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('T12 PrimaryActionBar: no ⋮ without secondary; a destructive '
        'overflow item is terracotta and fires', (WidgetTester tester) async {
      await pumpThemed(
        tester,
        PrimaryActionBar(
          primary: BarAction(
            icon: Icons.payments_outlined,
            label: 'Record payment',
            onPressed: () {},
          ),
        ),
        width: 360,
      );
      expect(find.text('Record payment'), findsOneWidget);
      expect(find.byTooltip('More actions'), findsNothing);
      expect(find.byType(MenuAnchor), findsNothing);

      var reversed = 0;
      await pumpThemed(
        tester,
        PrimaryActionBar(
          primary: BarAction(
            icon: Icons.payments_outlined,
            label: 'Record payment',
            onPressed: () {},
          ),
          secondary: <BarAction>[
            BarAction(
              icon: Icons.undo,
              label: 'Reverse',
              destructive: true,
              onPressed: () => reversed++,
            ),
          ],
        ),
        width: 360,
      );
      await tester.tap(find.byTooltip('More actions'));
      await tester.pumpAndSettle();
      final label = tester.widget<Text>(find.text('Reverse'));
      final style = DefaultTextStyle.of(
        tester.element(find.text('Reverse')),
      ).style.merge(label.style);
      final item = tester.widget<MenuItemButton>(
        find.ancestor(
          of: find.text('Reverse'),
          matching: find.byType(MenuItemButton),
        ),
      );
      final fg = item.style?.foregroundColor?.resolve(<WidgetState>{});
      expect(fg ?? style.color, AppColors.overdue);
      await tester.tap(find.text('Reverse'));
      await tester.pumpAndSettle();
      expect(reversed, 1);
    });
  });
}

/// A tab body with a tap counter, to check builds and kept state.
class _Counter extends StatefulWidget {
  const _Counter({required this.onBuild, super.key});

  final VoidCallback onBuild;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int _n = 0;

  @override
  void initState() {
    super.initState();
    widget.onBuild();
  }

  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: () => setState(() => _n++), child: Text('+$_n'));
}
