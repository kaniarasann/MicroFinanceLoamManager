import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/activity/activity_builder.dart'
    show vaultAccountLabel;
import '../../../../domain/ledger/vault_accounts.dart';
import '../../../../domain/ledger/vault_ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../application/vault_home_view.dart' show vaultAccountName;
import '../../application/vault_providers.dart';
import '../../data/vault_repository.dart' show VaultSnapshot;
import '../widgets/vault_account_sheet.dart';
import '../widgets/vault_archive_sheet.dart';
import '../widgets/vault_category_sheet.dart';
import '../widgets/vault_correct_opening_sheet.dart';
import '../widgets/vault_default_bank_sheet.dart';
import '../widgets/vault_start_date_sheet.dart';

/// The menu actions of an account row.
enum _AccountAction { edit, makeDefault, archive }

/// `/vault/settings` (owners only, see `vaultRedirect`): Vault settings
/// (Stitch V6), a pushed screen (app bar with a back arrow, no bottom
/// navigation; V6's bottom bar is not reproduced).
///
/// - **Accounts:** Cash, the banks by name, archived ones last, each with
///   its balance today; Edit, Make default and Archive per account; Add
///   bank account.
/// - **Default bank:** opens the change sheet (with the re-attribution
///   note).
/// - **Vault start:** opens the start-date sheet (with the blocker).
/// - **Opening capital:** each account's current opening entry, with
///   Correct.
/// - **Expense categories:** the presets and custom ones; Add category.
///
/// Every change is a sheet (bottom sheet on phones, dialog max 560 on
/// wider windows) using `FormGate`, saved as one batch with one activity
/// entry.
class VaultSettingsScreen extends ConsumerWidget {
  const VaultSettingsScreen({super.key});

  static const String _title = 'Vault settings';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Scaffold plain(Widget body) => Scaffold(
      appBar: AppBar(title: const Text(_title)),
      body: body,
    );

    final role = ref.watch(currentRoleProvider);
    if (role != Role.owner) {
      return plain(
        role == null
            ? const Center(child: CircularProgressIndicator())
            : const EmptyState(
                key: ValueKey<String>('vault_settings_owner_only'),
                icon: Icons.lock_outline,
                title: 'Only owners can manage the Vault',
              ),
      );
    }
    final snapshot = ref.watch(vaultSnapshotProvider);
    final balancesAsync = ref.watch(vaultBalancesProvider);
    if (snapshot.hasError || balancesAsync.hasError) {
      return plain(
        const EmptyState(
          key: ValueKey<String>('vault_settings_error'),
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load the Vault",
          message: 'Check your access to this company and try again.',
        ),
      );
    }
    final vault = snapshot.value;
    final balances = balancesAsync.value;
    final settings = vault?.settings;
    if (vault == null || balances == null) {
      return plain(const Center(child: CircularProgressIndicator()));
    }
    if (settings == null) {
      return plain(
        Center(
          child: Padding(
            padding: AppInsets.emptyState,
            child: Column(
              key: const ValueKey<String>('vault_settings_not_set_up'),
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text(
                  'Set up the Vault first.',
                  style: AppTextStyles.bodyLg,
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () => context.go(AppRoutes.vault),
                  child: const Text('Open Vault'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final size = WindowSize.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(_title)),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.dialogMaxWidth,
            ),
            child: SingleChildScrollView(
              key: const ValueKey<String>('vault_settings'),
              padding: EdgeInsets.fromLTRB(
                size.margin,
                AppSpacing.sm,
                size.margin,
                AppSpacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  ..._accounts(context, vault, balances),
                  ..._defaultBank(context, vault),
                  ..._start(context, settings),
                  ..._openings(context, vault),
                  ..._categories(context, vault),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Widget _card(List<Widget> rows, {Key? key}) => Container(
    key: key,
    decoration: const BoxDecoration(
      color: AppColors.surface,
      borderRadius: AppRadii.lgAll,
    ),
    foregroundDecoration: AppDecorations.cardOutline,
    child: ClipRRect(
      borderRadius: AppRadii.lgAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < rows.length; i++) ...<Widget>[
            if (i > 0) const Divider(height: AppSizes.borderWidth),
            rows[i],
          ],
        ],
      ),
    ),
  );

  static Widget _caption(String text, {Key? key}) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Text(
      text,
      key: key,
      style: AppTextStyles.bodyMdTabular.copyWith(
        color: AppColors.textSecondary,
      ),
    ),
  );

  // ----------------------------------------------------------- accounts

  List<Widget> _accounts(
    BuildContext context,
    VaultSnapshot vault,
    VaultBalances balances,
  ) {
    final sorted = <VaultAccount>[...vault.accounts]
      ..sort((VaultAccount a, VaultAccount b) {
        if (a.archived != b.archived) return a.archived ? 1 : -1;
        if (a.isCash != b.isCash) return a.isCash ? -1 : 1;
        return a.nameLower.compareTo(b.nameLower);
      });
    return <Widget>[
      const SectionHeader(title: 'Accounts'),
      _card(<Widget>[
        for (final a in sorted) _accountRow(context, vault, balances, a),
      ], key: const ValueKey<String>('vault_settings_accounts')),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey<String>('vault_settings_add_account'),
          onPressed: () => unawaited(showVaultAccountSheet(context)),
          icon: const Icon(Icons.add),
          label: const Text('Add bank account'),
        ),
      ),
    ];
  }

  Widget _accountRow(
    BuildContext context,
    VaultSnapshot vault,
    VaultBalances balances,
    VaultAccount a,
  ) {
    final isDefault = !a.isCash && a.id == vault.defaultBankId;
    final balance = balances.of(a.id);
    final actions = <_AccountAction>[
      if (!a.archived) _AccountAction.edit,
      if (!a.archived && !a.isCash && !isDefault) _AccountAction.makeDefault,
      if (!a.archived && !a.isCash) _AccountAction.archive,
    ];
    return ConstrainedBox(
      key: ValueKey<String>('vault_settings_account_${a.id}'),
      constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
      child: Padding(
        padding: AppInsets.listRow,
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    vaultAccountLabel(a),
                    style: AppTextStyles.titleMdTabular,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (isDefault || a.archived) ...<Widget>[
                    const SizedBox(height: AppSpacing.xs),
                    if (isDefault)
                      const StatusPill(
                        label: 'Default',
                        kind: StatusKind.info,
                        icon: Icons.star_outline,
                      ),
                    if (a.archived)
                      const StatusPill(
                        label: 'Archived',
                        kind: StatusKind.neutral,
                        icon: Icons.inventory_2_outlined,
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            MoneyText(
              balance,
              key: ValueKey<String>('vault_settings_balance_${a.id}'),
              color: balance.isNegative ? AppColors.overdue : null,
            ),
            if (actions.isEmpty)
              const SizedBox(width: AppSizes.minTouchTarget)
            else
              PopupMenuButton<_AccountAction>(
                key: ValueKey<String>('vault_settings_menu_${a.id}'),
                tooltip: 'Account actions',
                onSelected: (_AccountAction action) =>
                    unawaited(switch (action) {
                      _AccountAction.edit => showVaultAccountSheet(
                        context,
                        account: a,
                      ),
                      _AccountAction.makeDefault => showVaultDefaultBankSheet(
                        context,
                        initial: a.id,
                      ),
                      _AccountAction.archive => showVaultArchiveSheet(
                        context,
                        account: a,
                      ),
                    }),
                itemBuilder: (BuildContext _) =>
                    <PopupMenuEntry<_AccountAction>>[
                      for (final action in actions)
                        PopupMenuItem<_AccountAction>(
                          key: ValueKey<String>(
                            'vault_settings_${action.name}_${a.id}',
                          ),
                          value: action,
                          child: Text(switch (action) {
                            _AccountAction.edit => 'Edit',
                            _AccountAction.makeDefault => 'Make default',
                            _AccountAction.archive => 'Archive',
                          }),
                        ),
                    ],
              ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------- default bank

  List<Widget> _defaultBank(BuildContext context, VaultSnapshot vault) {
    final id = vault.defaultBankId;
    final hasBank = vault.accounts.any(
      (VaultAccount a) => !a.isCash && !a.archived,
    );
    final name = id == null ? null : vault.account(id);
    return <Widget>[
      const SectionHeader(title: 'Default bank'),
      _card(<Widget>[
        _tile(
          key: const ValueKey<String>('vault_settings_default'),
          label: name == null ? 'None' : vaultAccountLabel(name),
          enabled: hasBank,
          onTap: () => unawaited(showVaultDefaultBankSheet(context)),
        ),
      ]),
      _caption(
        hasBank
            ? 'UPI and bank payments are saved to this account. Changing it '
                  'only affects payments recorded from now on.'
            : 'Add a bank account to choose a default bank. Until then UPI '
                  'and bank payments go to Cash.',
      ),
    ];
  }

  static Widget _tile({
    required Key key,
    required String label,
    required VoidCallback onTap,
    String? value,
    bool enabled = true,
  }) => InkWell(
    key: key,
    onTap: enabled ? onTap : null,
    highlightColor: AppColors.pressed,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.inputHeight),
      child: Padding(
        padding: AppInsets.listRow,
        child: Row(
          children: <Widget>[
            Expanded(child: Text(label, style: AppTextStyles.bodyLgTabular)),
            if (value != null) ...<Widget>[
              const SizedBox(width: AppSpacing.sm),
              Text(value, style: AppTextStyles.bodyLgTabular),
            ],
            const SizedBox(width: AppSpacing.sm),
            Icon(
              Icons.chevron_right,
              color: enabled ? AppColors.textSecondary : AppColors.textTertiary,
            ),
          ],
        ),
      ),
    ),
  );

  // -------------------------------------------------------------- start

  List<Widget> _start(BuildContext context, VaultSettings settings) => <Widget>[
    const SectionHeader(title: 'Vault start'),
    _card(<Widget>[
      _tile(
        key: const ValueKey<String>('vault_settings_start'),
        label: 'Start date',
        value: formatCivilDate(settings.startOn),
        onTap: () => unawaited(showVaultStartDateSheet(context)),
      ),
    ]),
    _caption("Can't move later while entries exist before the new date."),
  ];

  // ------------------------------------------------------------ opening

  List<Widget> _openings(BuildContext context, VaultSnapshot vault) {
    final reversed = <String>{
      for (final e in vault.entries)
        if (e.isReversal && e.reversesEntryId != null) e.reversesEntryId!,
    };
    final openings =
        <VaultEntry>[
          for (final e in vault.entries)
            if (e.type == VaultEntryType.openingCapital &&
                !reversed.contains(e.id))
              e,
        ]..sort(
          (VaultEntry a, VaultEntry b) =>
              (a.accountId == cashAccountId) != (b.accountId == cashAccountId)
              ? (a.accountId == cashAccountId ? -1 : 1)
              : vaultAccountName(
                  a.accountId,
                  vault.accounts,
                ).compareTo(vaultAccountName(b.accountId, vault.accounts)),
        );
    return <Widget>[
      const SectionHeader(title: 'Opening capital'),
      if (openings.isEmpty)
        _caption('No opening capital is recorded.')
      else
        _card(<Widget>[
          for (final e in openings)
            ConstrainedBox(
              key: ValueKey<String>('vault_settings_opening_${e.id}'),
              constraints: const BoxConstraints(
                minHeight: AppSizes.minTouchTarget,
              ),
              child: Padding(
                padding: AppInsets.listRow,
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            vaultAccountName(e.accountId, vault.accounts),
                            style: AppTextStyles.bodyLgTabular,
                          ),
                          MoneyText(
                            e.amount,
                            key: ValueKey<String>(
                              'vault_settings_opening_amount_${e.id}',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    TextButton(
                      key: ValueKey<String>('vault_settings_correct_${e.id}'),
                      onPressed: () => unawaited(
                        showVaultCorrectOpeningSheet(context, opening: e),
                      ),
                      child: const Text('Correct'),
                    ),
                  ],
                ),
              ),
            ),
        ]),
      _caption(
        'A correction reverses the old amount and records the new one on '
        'the Vault start. Nothing is edited or deleted.',
      ),
    ];
  }

  // --------------------------------------------------------- categories

  List<Widget> _categories(BuildContext context, VaultSnapshot vault) {
    final custom = <VaultCategory>[...vault.categories]
      ..sort(
        (VaultCategory a, VaultCategory b) =>
            a.nameLower.compareTo(b.nameLower),
      );
    return <Widget>[
      const SectionHeader(title: 'Expense categories'),
      Wrap(
        key: const ValueKey<String>('vault_settings_categories'),
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          for (final p in presetExpenseCategories) Chip(label: Text(p.name)),
          for (final c in custom)
            Chip(
              key: ValueKey<String>('vault_settings_category_${c.id}'),
              label: Text(c.name),
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.sm),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey<String>('vault_settings_add_category'),
          onPressed: () => unawaited(showVaultCategorySheet(context)),
          icon: const Icon(Icons.add),
          label: const Text('Add category'),
        ),
      ),
      _caption('"Other" always needs a note on the entry.'),
    ];
  }
}
