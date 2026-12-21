import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/activity/activity_builder.dart'
    show vaultAccountLabel;
import '../../../../domain/ledger/vault_validation.dart';
import '../../../../domain/models/models.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/vault_actions.dart';
import '../vault_form_support.dart';

/// Opens Archive account for the bank [account]: a bottom sheet on
/// phones, a dialog (max 560) on wider windows.
Future<bool?> showVaultArchiveSheet(
  BuildContext context, {
  required VaultAccount account,
}) => showAdaptiveSheet<bool>(
  context,
  (BuildContext _) => VaultArchiveSheet(account: account),
);

/// Archive a bank account (B-1): hidden from pickers, never deleted, and
/// only when its balance today is ₹0. Archiving the default bank moves the
/// default in the same save: the owner picks another unarchived bank, or,
/// when there is none, the default becomes none (UPI and bank payments
/// then go to Cash). The errors show as soon as they apply and Save stays
/// disabled while any applies (`FormGate.immediate`).
class VaultArchiveSheet extends ConsumerStatefulWidget {
  const VaultArchiveSheet({required this.account, super.key});

  final VaultAccount account;

  @override
  ConsumerState<VaultArchiveSheet> createState() => _VaultArchiveSheetState();
}

class _VaultArchiveSheetState extends ConsumerState<VaultArchiveSheet>
    with VaultFormSave<VaultArchiveSheet> {
  @override
  FormGate newGate() => FormGate.immediate();

  String? _newDefault;

  @override
  Widget build(BuildContext context) {
    final live = watchVaultFormView(ref);
    if (live == null) return const VaultSheetLoading();
    final v = gate.frozenOr<VaultFormView>(live);
    final account = widget.account;
    final name = vaultAccountLabel(account);
    final balance = vaultBalancesOn(
      v.flows,
      v.vault.accounts,
      v.today,
    ).of(account.id);
    final isDefault = v.vault.company.defaultBankAccountId == account.id;
    final others = <VaultAccount>[
      for (final a in vaultPickableAccounts(v.vault.accounts))
        if (!a.isCash && a.id != account.id) a,
    ];
    final errors = <FieldError>[
      if (!balance.isZero)
        FieldError(
          VaultFields.accountId,
          'Archive only when the balance is ₹0. $name has '
          '${formatInr(balance)} today: transfer it out first.',
        ),
      if (isDefault &&
          others.isNotEmpty &&
          !others.any((VaultAccount a) => a.id == _newDefault))
        const FieldError(
          VaultFields.toAccountId,
          'Choose the new default bank.',
        ),
    ];
    final busy = gate.saving;
    final balanceError = gate.errorFor(errors, VaultFields.accountId);
    final defaultError = gate.errorFor(errors, VaultFields.toAccountId);

    return Column(
      key: const ValueKey<String>('vault_archive_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(title: 'Archive $name?', busy: busy),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'An archived account is hidden from the account pickers. Its '
          'history stays, and it is never deleted.',
          style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
        ),
        if (balanceError != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          LedgerBanner(
            key: const ValueKey<String>('vault_archive_balance_error'),
            text: balanceError,
            kind: StatusKind.overdue,
            icon: Icons.error_outline,
          ),
        ],
        if (isDefault && others.isEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          const LedgerBanner(
            key: ValueKey<String>('vault_archive_no_default'),
            text:
                'This is the default bank and there is no other bank '
                'account. After archiving there is no default bank: UPI '
                'and bank payments go to Cash until you add one.',
            kind: StatusKind.info,
            icon: Icons.info_outline,
          ),
        ],
        if (isDefault && others.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          const Text(
            'This is the default bank. Choose the new default bank:',
            style: AppTextStyles.titleMd,
          ),
          RadioGroup<String>(
            groupValue: _newDefault,
            onChanged: (String? id) {
              if (busy || id == null) return;
              setState(() => _newDefault = id);
            },
            child: Column(
              children: <Widget>[
                for (final a in others)
                  RadioListTile<String>(
                    key: ValueKey<String>('vault_archive_default_${a.id}'),
                    contentPadding: EdgeInsets.zero,
                    value: a.id,
                    title: Text(
                      vaultAccountLabel(a),
                      style: AppTextStyles.bodyLgTabular,
                    ),
                  ),
              ],
            ),
          ),
          if (defaultError != null)
            Text(
              defaultError,
              key: const ValueKey<String>('vault_archive_default_error'),
              style: AppTextStyles.bodySm.copyWith(color: AppColors.overdue),
            ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Payments already recorded keep their account.',
            style: AppTextStyles.bodySm.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
        ...failureBanner('vault_archive_failure'),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const ValueKey<String>('vault_archive_save'),
          onPressed: gate.canSave(errors)
              ? () => unawaited(
                  runVaultSave(
                    errors: errors,
                    freeze: v,
                    done: 'Account archived',
                    write: () => ref
                        .read(vaultActionsProvider)
                        .archiveAccount(
                          accountId: account.id,
                          newDefaultBankId: isDefault ? _newDefault : null,
                        ),
                  ),
                )
              : null,
          child: busy
              ? VaultFormSave.savingIndicator
              : const Text('Archive account'),
        ),
      ],
    );
  }
}
