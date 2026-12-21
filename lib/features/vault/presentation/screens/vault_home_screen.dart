import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/list_detail_layout.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/lender_view.dart';
import '../../application/vault_exporter.dart';
import '../../application/vault_home_view.dart';
import '../../application/vault_providers.dart';
import '../vault_entry_points.dart';
import '../widgets/vault_accounts_card.dart';
import '../widgets/vault_cash_card.dart';
import '../widgets/lender_summary_card.dart';
import '../widgets/vault_entries_section.dart';
import '../widgets/vault_export_bar.dart';
import '../widgets/vault_fy_switcher.dart';
import '../widgets/vault_xirr_panel.dart';
import '../widgets/vault_year_card.dart';

/// `/vault` (owners only, see `vaultRedirect`): the Vault home (Stitch V1).
///
/// - Before set-up: "Set up Vault" (A-2).
/// - After: the FY picker, cash in hand (today) or the year's closing,
///   Add entry / Transfer, the accounts (opening and closing per account),
///   the year's opening / money in by type / money out by type / closing
///   for every account or the selected one, the FY's two XIRRs with the
///   "How is this calculated?" explainer (`VaultXirrPanel`), the lender
///   summary, and the itemised list with
///   account and type filters (F-7).
/// - A sticky "Share CSV / Share PDF" bar for the FY shown (H-1).
///
/// A pushed screen: app bar with a back arrow, no bottom navigation (the
/// app's convention for pushed routes). Compact and medium windows show one
/// column; expanded windows a `ListDetailLayout` with the summary on the
/// left and the itemised list on the right.
///
/// Every figure comes from the Vault providers (`vaultBalances`,
/// `vaultYears`, `vaultYearSummary`, `vaultItemsList`); nothing is
/// computed here.
class VaultHomeScreen extends ConsumerStatefulWidget {
  const VaultHomeScreen({super.key});

  @override
  ConsumerState<VaultHomeScreen> createState() => _VaultHomeScreenState();
}

class _VaultHomeScreenState extends ConsumerState<VaultHomeScreen> {
  FinancialYear? _fy;
  String? _accountId;
  VaultItemFilter _filter = VaultItemFilter.all;

  /// The statement being exported (H-1), or null.
  VaultExportFormat? _exporting;

  static const String _title = 'Vault';

  /// H-1: builds [fy]'s statement from the data on this phone (offline
  /// too) in a background isolate and opens the share sheet.
  Future<void> _export(FinancialYear fy, VaultExportFormat format) async {
    setState(() => _exporting = format);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(vaultStatementExportProvider).export(fy, format);
    } on Object catch (e, st) {
      developer.log(
        'Vault statement export failed',
        name: 'vault',
        error: e,
        stackTrace: st,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            e is VaultStatementNotReady
                ? 'The Vault is still loading. Try again in a moment.'
                : "Couldn't create the ${format.label}. Try again.",
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = null);
    }
  }

  Scaffold _plain(Widget body, {List<Widget>? actions}) => Scaffold(
    appBar: AppBar(title: const Text(_title), actions: actions),
    body: body,
  );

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
      return _plain(
        const EmptyState(
          key: ValueKey<String>('vault_error'),
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load the Vault",
          message: 'Check your access to this company and try again.',
        ),
      );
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

    final actions = <Widget>[
      if (years.isNotEmpty)
        VaultFySwitcher(
          years: years,
          selected: fy,
          onChanged: (FinancialYear y) => setState(() {
            _fy = y;
          }),
        ),
      const SizedBox(width: AppSpacing.md),
    ];
    if (summaryAsync.hasError || balancesAsync.hasError) {
      return _plain(
        const EmptyState(
          key: ValueKey<String>('vault_error'),
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load the Vault",
          message: 'Check your access to this company and try again.',
        ),
        actions: actions,
      );
    }
    if (summary == null || balances == null) {
      return _plain(
        const Center(child: CircularProgressIndicator()),
        actions: actions,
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

    final summaryChildren = <Widget>[
      VaultCashCard(
        key: const ValueKey<String>('vault_cash_card'),
        title: isCurrent ? 'Cash in hand' : 'Closing balance',
        total: isCurrent ? balances.total : summary.total.closing,
        caption:
            'Across ${shown.length} '
            '${shown.length == 1 ? 'account' : 'accounts'} · as of '
            '${formatCivilDate(isCurrent ? today : summary.window.to)}',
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
      const SizedBox(height: AppSpacing.md),
      _actionsRow(),
      SectionHeader(
        title: 'Accounts',
        trailing: TextButton(
          key: const ValueKey<String>('vault_manage'),
          onPressed: () => unawaited(VaultEntryPoints.settings(context)),
          child: const Text('Manage'),
        ),
      ),
      VaultAccountsCard(
        key: const ValueKey<String>('vault_accounts'),
        accounts: shown,
        summary: summary,
        defaultBankId: c.defaultBankAccountId,
        closingLabel: isCurrent ? 'Today' : 'Closing',
        selectedAccountId: accountId,
        onSelect: (String? id) => setState(() => _accountId = id),
      ),
      SectionHeader(
        title: isCurrent ? 'This year' : fy.label,
        trailing: accountId == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(left: AppSpacing.sm),
                child: StatusPill(
                  key: const ValueKey<String>('vault_scope_pill'),
                  label: vaultAccountName(accountId, accounts),
                  kind: StatusKind.info,
                  icon: Icons.filter_alt_outlined,
                ),
              ),
      ),
      VaultYearCard(
        key: const ValueKey<String>('vault_year'),
        figures: accountId == null
            ? summary.total
            : summary.byAccount[accountId] ?? summary.total,
        closingLabel: closingLabel,
      ),
      // G-1 to G-5: both XIRR views of the FY shown (every account; the
      // account filter does not apply to a return).
      SectionHeader(
        title: isCurrent ? 'Return this year' : 'Return in ${fy.label}',
      ),
      VaultXirrPanel(key: const ValueKey<String>('vault_xirr'), fy: fy),
      // D-2: what is owed to capital lenders (as of today) and the
      // interest paid in the year shown.
      if (lenders != null) ...<Widget>[
        const SectionHeader(title: 'Lenders'),
        LenderSummaryCard(
          key: const ValueKey<String>('vault_lender_summary'),
          totals: lenderTotals(lenders, fy),
          paidLabel: isCurrent
              ? 'Interest paid this year'
              : 'Interest paid in ${fy.label}',
          onView: () => unawaited(VaultEntryPoints.lenders(context)),
        ),
      ],
    ];

    final entries = VaultEntriesSection(
      key: const ValueKey<String>('vault_entries'),
      query: query,
      accounts: shown,
      onAccountChanged: (String? id) => setState(() => _accountId = id),
      onFilterChanged: (VaultItemFilter f) => setState(() => _filter = f),
      onTapItem: _openItem,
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
      list: split
          ? scroll(summaryChildren, 'vault_summary_pane')
          : scroll(<Widget>[
              ...summaryChildren,
              const SizedBox(height: AppSpacing.md),
              entries,
            ], 'vault_home'),
      detail: split
          ? Padding(
              padding: const EdgeInsets.only(left: AppSpacing.md),
              child: scroll(<Widget>[entries], 'vault_entries_pane'),
            )
          : null,
      emptyDetail: const SizedBox.shrink(),
    );

    return Scaffold(
      appBar: AppBar(title: const Text(_title), actions: actions),
      // H-1: the selected FY's statement, sticky at the bottom (V11).
      bottomNavigationBar: VaultExportBar(
        fy: fy,
        busy: _exporting,
        maxWidth: split ? AppSizes.dialogMaxWidth : double.infinity,
        onExport: (VaultExportFormat f) => unawaited(_export(fy, f)),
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

  Widget _actionsRow() => Row(
    children: <Widget>[
      Expanded(
        child: FilledButton.icon(
          key: const ValueKey<String>('vault_add_entry'),
          onPressed: () => unawaited(VaultEntryPoints.addEntry(context)),
          icon: const Icon(Icons.add),
          label: const Text('Add entry'),
        ),
      ),
      const SizedBox(width: AppSpacing.md),
      Expanded(
        child: OutlinedButton.icon(
          key: const ValueKey<String>('vault_transfer'),
          onPressed: () => unawaited(VaultEntryPoints.transfer(context)),
          icon: const Icon(Icons.swap_horiz),
          label: const Text('Transfer'),
        ),
      ),
    ],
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

  Widget _setUpPrompt(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: AppInsets.emptyState,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.dialogMaxWidth),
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
              'See cash in hand per account, money in and out, and each '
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
