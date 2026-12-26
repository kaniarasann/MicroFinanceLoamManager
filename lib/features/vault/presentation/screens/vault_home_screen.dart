import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/money/money.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/action_bar.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/detail_tabs.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/list_detail_layout.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../../../domain/ledger/vault_accounts.dart' show cashAccountId;
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/vault_home_view.dart';
import '../../application/vault_providers.dart';
import '../vault_entry_points.dart';
import '../widgets/vault_accounts_card.dart';
import '../widgets/vault_balance_card.dart';
import '../widgets/vault_entries_section.dart';
import '../widgets/vault_export_sheet.dart';
import '../widgets/vault_fy_switcher.dart';
import '../widgets/vault_lenders_tab.dart';
import '../widgets/vault_reverse_picker.dart';
import '../widgets/vault_xirr_panel.dart';
import '../widgets/vault_year_card.dart';

/// Vault home copy.
abstract final class VaultHomeCopy {
  static const String title = 'Vault';
  static const String addEntry = 'Add entry';
  static const String transfer = 'Transfer';
  static const String reverse = 'Reverse an entry';
  static const String export = 'Export statement';
  static const String settings = 'Vault settings';
  static const String menuTooltip = 'Vault options';

  /// "Showing: All accounts" / "Showing: HDFC Current ··4521" (VA-07).
  static String showing(String scope) => 'Showing: $scope';
}

/// `/vault` (owners only, see `vaultRedirect`): the Vault home (v2,
/// Sprint 7 owner layout; tablet after Stitch `91b9cd02`).
///
/// - Before set-up: one card with "Set up Vault" (VA-02).
/// - After:
///   - the app bar: "Vault" and the FY picker chip (VA-08);
///   - ONE balance card: "Cash in hand" (the Cash account) beside "Total
///     across accounts" (today, or the year's closing for a past FY), then
///     Cash and each bank as slim rows (tap to scope, VA-07) and
///     "Showing: …";
///   - [PrimaryActionBar]: Add entry (VA-12), and the ⋮ with Transfer,
///     Reverse an entry, Export statement (CSV / PDF, H-1) and Vault
///     settings;
///   - [DetailTabs]: Year (the FY figures as a 2-column grid, then the
///     itemised list with account and type filters, F-7), Returns (the
///     FY's two XIRRs, worked out in a background isolate, with "How is
///     this calculated?") and Lenders (the lender summary, each lender
///     inline, Add lender and the link to every lender).
///
/// A pushed screen: app bar with a back arrow, no bottom navigation. On
/// compact and medium windows one column with the action bar sticky at
/// the bottom; on expanded windows a 4 / 8 `ListDetailLayout` with the
/// action bar, the balance card on the left and the tabs on the right.
///
/// Every figure comes from the Vault providers (`vaultBalances`,
/// `vaultYears`, `vaultYearSummary`, `vaultItemsList`, `vaultXirr`,
/// `lenderStates`); nothing is computed here.
class VaultHomeScreen extends ConsumerStatefulWidget {
  const VaultHomeScreen({super.key});

  @override
  ConsumerState<VaultHomeScreen> createState() => _VaultHomeScreenState();
}

class _VaultHomeScreenState extends ConsumerState<VaultHomeScreen> {
  FinancialYear? _fy;
  String? _accountId;
  VaultItemFilter _filter = VaultItemFilter.all;

  /// "Vault" and the FY picker chip (VA-08). The chip sits in the app bar's
  /// actions, so a 360dp phone at 1.3x text keeps both on one line.
  AppBar _appBar(Widget? fyPicker) => AppBar(
    title: const Text(VaultHomeCopy.title),
    actions: <Widget>[
      ?fyPicker,
      const SizedBox(width: AppSpacing.md),
    ],
  );

  Scaffold _plain(Widget body, {Widget? fyPicker}) =>
      Scaffold(appBar: _appBar(fyPicker), body: body);

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(currentRoleProvider);
    if (role != Role.owner) {
      return _plain(
        role == null
            ? const Center(child: CircularProgressIndicator())
            : const EmptyState(
                key: ValueKey<String>('vault_owner_only'),
                icon: Icons.lock_outline,
                title: 'Only owners can see the Vault',
              ),
      );
    }
    final company = ref.watch(activeCompanyProvider);
    final settings = ref.watch(vaultSettingsProvider);
    final c = company.value;
    if (company.hasError || settings.hasError) {
      return _plain(_loadError());
    }
    if (c == null || !settings.hasValue) {
      return _plain(const Center(child: CircularProgressIndicator()));
    }
    final s = settings.value;
    if (s == null) {
      // The company doc says the Vault exists but its settings have not
      // reached this phone yet: wait rather than offer a second set-up.
      if (c.vaultEnabled) {
        return _plain(const Center(child: CircularProgressIndicator()));
      }
      return _plain(_setUpPrompt(context));
    }

    final today = ref.watch(todayProvider);
    if (today.isBefore(s.startOn)) {
      return _plain(_clockBeforeStart(today, s.startOn));
    }
    final years = ref.watch(vaultYearsProvider);
    final current = FinancialYear.of(today);
    final fy = _fy != null && years.contains(_fy) ? _fy! : current;
    final summaryAsync = ref.watch(vaultYearSummaryProvider(fy));
    final balancesAsync = ref.watch(vaultBalancesProvider);
    final accounts =
        ref.watch(vaultAccountsProvider).value ?? const <VaultAccount>[];
    final summary = summaryAsync.value;
    final balances = balancesAsync.value;
    final lenders = ref.watch(lenderStatesProvider).value;

    final fyPicker = years.isEmpty
        ? null
        : VaultFySwitcher(
            years: years,
            selected: fy,
            onChanged: (FinancialYear y) => setState(() => _fy = y),
          );
    if (summaryAsync.hasError || balancesAsync.hasError) {
      return _plain(_loadError(), fyPicker: fyPicker);
    }
    if (summary == null || balances == null) {
      return _plain(
        const Center(child: CircularProgressIndicator()),
        fyPicker: fyPicker,
      );
    }

    final size = WindowSize.of(context);
    final split = size.isExpanded;
    final shown = vaultAccountsShown(accounts, summary);
    final accountId = shown.any((VaultAccount a) => a.id == _accountId)
        ? _accountId
        : null;
    final isCurrent = fy == current;
    final closingLabel = isCurrent
        ? 'Today'
        : 'Closing ${formatCivilDate(summary.window.to)}';
    final query = VaultItemsQuery(
      fy: fy,
      accountId: accountId,
      filter: _filter,
    );
    // The same figures as before the rebuild: the total is today's
    // balances (current FY) or the FY's closing; "Cash in hand" is the Cash
    // account's figure on the same basis.
    final total = isCurrent ? balances.total : summary.total.closing;
    final cash = isCurrent
        ? balances.of(cashAccountId)
        : summary.byAccount[cashAccountId]?.closing ?? Money.zero;

    final summaryChildren = <Widget>[
      VaultBalanceCard(
        key: const ValueKey<String>('vault_cash_card'),
        cashLabel: isCurrent ? 'Cash in hand' : 'Cash at close',
        cash: cash,
        totalLabel: isCurrent ? 'Total across accounts' : 'Closing balance',
        total: total,
        caption:
            'Across ${shown.length} '
            '${shown.length == 1 ? 'account' : 'accounts'} · as of '
            '${formatCivilDate(isCurrent ? today : summary.window.to)}',
        closingLabel: isCurrent ? 'Today' : 'Closing',
        scopeCaption: VaultHomeCopy.showing(
          accountId == null
              ? 'All accounts'
              : vaultAccountName(accountId, accounts),
        ),
        accounts: VaultAccountsCard(
          key: const ValueKey<String>('vault_accounts'),
          accounts: shown,
          summary: summary,
          defaultBankId: c.defaultBankAccountId,
          closingLabel: isCurrent ? 'Today' : 'Closing',
          selectedAccountId: accountId,
          onSelect: (String? id) => setState(() => _accountId = id),
          embedded: true,
        ),
      ),
      // F-5: a mid-year start's first FY runs from the start.
      if (FinancialYear.of(s.startOn) == fy &&
          s.startOn != fy.from) ...<Widget>[
        const SizedBox(height: AppSpacing.sm),
        Text(
          'This year starts on the Vault start, '
          '${formatCivilDate(s.startOn)}.',
          key: const ValueKey<String>('vault_mid_year_note'),
          style: AppTextStyles.bodyMdTabular.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    ];

    final bar = PrimaryActionBar(
      key: const ValueKey<String>('vault_action_bar'),
      primary: BarAction(
        key: const ValueKey<String>('vault_add_entry'),
        icon: Icons.add,
        label: VaultHomeCopy.addEntry,
        onPressed: () => unawaited(VaultEntryPoints.addEntry(context)),
      ),
      secondary: _overflow(fy),
      overflowKey: const ValueKey<String>('vault_menu'),
      overflowTooltip: VaultHomeCopy.menuTooltip,
    );

    final tabs = DetailTabs(
      key: const ValueKey<String>('vault_tabs'),
      tabs: <DetailTab>[
        DetailTab(
          label: 'Year',
          builder: (BuildContext _) => Column(
            key: const ValueKey<String>('vault_year_tab'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _yearHeader(fy, isCurrent, accountId, accounts),
              VaultYearCard(
                key: const ValueKey<String>('vault_year'),
                figures: accountId == null
                    ? summary.total
                    : summary.byAccount[accountId] ?? summary.total,
                closingLabel: closingLabel,
              ),
              VaultEntriesSection(
                key: const ValueKey<String>('vault_entries'),
                query: query,
                accounts: shown,
                onAccountChanged: (String? id) =>
                    setState(() => _accountId = id),
                onFilterChanged: (VaultItemFilter f) =>
                    setState(() => _filter = f),
                onTapItem: _openItem,
              ),
            ],
          ),
        ),
        // G-1 to G-5: both XIRR views of the FY shown (every account; the
        // account filter does not apply to a return).
        DetailTab(
          label: 'Returns',
          builder: (BuildContext _) => Column(
            key: const ValueKey<String>('vault_returns_tab'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                isCurrent ? 'Return this year' : 'Return in ${fy.label}',
                style: AppTextStyles.titleMdTabular,
              ),
              const SizedBox(height: AppSpacing.sm),
              VaultXirrPanel(key: const ValueKey<String>('vault_xirr'), fy: fy),
            ],
          ),
        ),
        // D-2: what is owed to capital lenders (as of today) and the
        // interest paid in the year shown.
        DetailTab(
          label: 'Lenders',
          builder: (BuildContext _) =>
              VaultLendersTab(states: lenders, fy: fy, isCurrent: isCurrent),
        ),
      ],
    );

    Widget scroll(List<Widget> children, String key) => SingleChildScrollView(
      key: ValueKey<String>(key),
      padding: AppInsets.pageBody,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );

    final body = ListDetailLayout(
      // Expanded: 4 of 12 columns for the summary, 8 for the tabs.
      listFlex: 1,
      detailFlex: 2,
      list: split
          ? scroll(<Widget>[
              bar,
              const SizedBox(height: AppSpacing.md),
              ...summaryChildren,
            ], 'vault_summary_pane')
          : scroll(<Widget>[
              ...summaryChildren,
              const SizedBox(height: AppSpacing.lg),
              tabs,
            ], 'vault_home'),
      detail: split
          ? Padding(
              padding: const EdgeInsets.only(left: AppSpacing.md),
              child: scroll(<Widget>[tabs], 'vault_entries_pane'),
            )
          : null,
      emptyDetail: const SizedBox.shrink(),
    );

    return Scaffold(
      appBar: _appBar(fyPicker),
      // Compact / medium: Add entry and the ⋮ sticky at the bottom.
      bottomNavigationBar: split
          ? null
          : DecoratedBox(
              key: const ValueKey<String>('vault_sticky_bar'),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: size.margin,
                    vertical: AppSpacing.sm,
                  ),
                  child: bar,
                ),
              ),
            ),
      // A pushed page sits outside AdaptiveScaffold: it applies the
      // breakpoint margin, the content cap and the side insets itself.
      body: SafeArea(
        top: false,
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: WindowSize.maxContentWidth,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: size.margin),
              child: body,
            ),
          ),
        ),
      ),
    );
  }

  /// The ⋮ items (owner only, as is the whole screen): everything the old
  /// home offered besides Add entry.
  List<BarAction> _overflow(FinancialYear fy) => <BarAction>[
    BarAction(
      key: const ValueKey<String>('vault_transfer'),
      icon: Icons.swap_horiz,
      label: VaultHomeCopy.transfer,
      onPressed: () => unawaited(VaultEntryPoints.transfer(context)),
    ),
    BarAction(
      key: const ValueKey<String>('vault_reverse'),
      icon: Icons.undo,
      label: VaultHomeCopy.reverse,
      onPressed: () => unawaited(showVaultReversePicker(context, fy)),
    ),
    BarAction(
      key: const ValueKey<String>('vault_export'),
      icon: Icons.ios_share,
      label: VaultHomeCopy.export,
      onPressed: () => unawaited(showVaultExportSheet(context, fy)),
    ),
    BarAction(
      key: const ValueKey<String>('vault_manage'),
      icon: Icons.settings_outlined,
      label: VaultHomeCopy.settings,
      onPressed: () => unawaited(VaultEntryPoints.settings(context)),
    ),
  ];

  Widget _yearHeader(
    FinancialYear fy,
    bool isCurrent,
    String? accountId,
    List<VaultAccount> accounts,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            isCurrent ? 'This year' : fy.label,
            style: AppTextStyles.titleMdTabular,
          ),
        ),
        if (accountId != null)
          StatusPill(
            key: const ValueKey<String>('vault_scope_pill'),
            label: vaultAccountName(accountId, accounts),
            kind: StatusKind.info,
            icon: Icons.filter_alt_outlined,
          ),
      ],
    ),
  );

  /// A loan row opens its loan; a reversible Vault entry the reversal
  /// sheet (Task 8). Reversals and reversed entries do nothing.
  void _openItem(VaultItem item) {
    final tx = item.tx;
    if (tx != null) {
      unawaited(context.push<void>(AppRoutes.contract(tx.contractId)));
      return;
    }
    if (item.reversible) unawaited(VaultEntryPoints.reverse(context, item));
  }

  Widget _loadError() => const EmptyState(
    key: ValueKey<String>('vault_error'),
    icon: Icons.cloud_off_outlined,
    title: "Couldn't load the Vault",
    message: 'Check your access to this company and try again.',
  );

  Widget _setUpPrompt(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: AppInsets.emptyState,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.dialogMaxWidth),
        child: AppCard(
          padding: AppCardPadding.spacious,
          child: Column(
            key: const ValueKey<String>('vault_set_up_prompt'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Center(
                child: CircleAvatar(
                  radius: AppSizes.emptyStateBadge / 2,
                  backgroundColor: AppColors.primarySubtle,
                  child: Icon(
                    Icons.account_balance_outlined,
                    size: AppSizes.iconLg,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'Set up Vault',
                textAlign: TextAlign.center,
                style: AppTextStyles.headlineSm,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                "See each account's balance, money in and out, and each "
                "financial year's opening and closing balance in one place.",
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyMd.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                key: const ValueKey<String>('vault_set_up'),
                onPressed: () =>
                    unawaited(context.push<void>(AppRoutes.vaultSetup)),
                child: const Text('Set up Vault'),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// Tester note (Sprint 1): a phone date before the Vault start would
  /// show a silent ₹0 year. Say what is wrong instead.
  Widget _clockBeforeStart(CivilDate today, CivilDate startOn) => Padding(
    padding: AppInsets.emptyState,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.dialogMaxWidth),
        child: LedgerBanner(
          key: const ValueKey<String>('vault_clock_before_start'),
          kind: StatusKind.upcoming,
          icon: Icons.schedule,
          text:
              "This phone's date (${formatCivilDate(today)}) is before the "
              'Vault start (${formatCivilDate(startOn)}). Check the date '
              'and time in the phone settings. Figures show from the start '
              'date.',
        ),
      ),
    ),
  );
}
