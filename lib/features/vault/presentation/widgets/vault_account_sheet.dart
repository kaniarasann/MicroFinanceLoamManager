import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/vault_validation.dart';
import '../../../../domain/models/models.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/vault_actions.dart';
import '../vault_form_support.dart';

/// Opens Add bank account ([account] null) or Edit account: a bottom
/// sheet on phones, a dialog (max 560) on wider windows.
Future<bool?> showVaultAccountSheet(
  BuildContext context, {
  VaultAccount? account,
}) => showAdaptiveSheet<bool>(
  context,
  (BuildContext _) => VaultAccountSheet(account: account),
);

/// Add a bank account, or rename an account / change a bank's last 4
/// digits (B-1). Name 1–40 characters, unique ignoring case (archived
/// accounts included); last 4 optional, exactly 4 digits. Cash has no
/// account number. One error list (`validateVaultAccountName` +
/// `validateLast4`, as the repository) drives the errors and Save.
class VaultAccountSheet extends ConsumerStatefulWidget {
  const VaultAccountSheet({this.account, super.key});

  /// The account being edited; null to add a bank account.
  final VaultAccount? account;

  @override
  ConsumerState<VaultAccountSheet> createState() => _VaultAccountSheetState();
}

class _VaultAccountSheetState extends ConsumerState<VaultAccountSheet>
    with VaultFormSave<VaultAccountSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.account?.name ?? '',
  );
  late final TextEditingController _last4 = TextEditingController(
    text: widget.account?.last4 ?? '',
  );

  @override
  void dispose() {
    _name.dispose();
    _last4.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = watchVaultFormView(ref);
    if (live == null) return const VaultSheetLoading();
    final v = gate.frozenOr<VaultFormView>(live);
    final account = widget.account;
    final isCash = account?.isCash ?? false;
    final last4 = _last4.text.trim().isEmpty ? null : _last4.text.trim();
    final errors = <FieldError>[
      ...validateVaultAccountName(
        _name.text,
        v.vault.accounts,
        exceptId: account?.id,
      ),
      if (!isCash) ...validateLast4(last4),
    ];
    final busy = gate.saving;
    final bank = v.vault.company.defaultBankAccountId;
    final hasDefault = v.vault.accounts.any(
      (VaultAccount a) => a.id == bank && !a.isCash && !a.archived,
    );

    return Column(
      key: const ValueKey<String>('vault_account_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(
          title: account == null ? 'Add bank account' : 'Edit account',
          busy: busy,
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('vault_account_name'),
          controller: _name,
          enabled: !busy,
          autofocus: account == null,
          maxLength: maxVaultAccountName,
          maxLengthEnforcement: MaxLengthEnforcement.none,
          textCapitalization: TextCapitalization.words,
          onChanged: (String _) => setState(() => gate.touch(VaultFields.name)),
          decoration: InputDecoration(
            labelText: isCash ? 'Name' : 'Bank name',
            hintText: isCash ? null : 'e.g. HDFC Current',
            errorText: gate.errorFor(errors, VaultFields.name),
            counterText: '',
          ),
        ),
        if (!isCash) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const ValueKey<String>('vault_account_last4'),
            controller: _last4,
            enabled: !busy,
            keyboardType: TextInputType.number,
            style: AppTextStyles.bodyLgTabular,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
            onChanged: (String _) =>
                setState(() => gate.touch(VaultFields.last4)),
            decoration: InputDecoration(
              labelText: 'Last 4 digits (optional)',
              errorText: gate.errorFor(errors, VaultFields.last4),
            ),
          ),
        ],
        if (account == null && !hasDefault) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          const LedgerBanner(
            key: ValueKey<String>('vault_account_becomes_default'),
            text:
                'This becomes the default bank: UPI and bank payments are '
                'saved to it.',
            kind: StatusKind.info,
            icon: Icons.info_outline,
          ),
        ],
        ...failureBanner('vault_account_failure'),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const ValueKey<String>('vault_account_save'),
          onPressed: busy
              ? null
              : () => unawaited(
                  runVaultSave(
                    errors: errors,
                    freeze: v,
                    done: account == null ? 'Account added' : 'Account saved',
                    write: () {
                      final actions = ref.read(vaultActionsProvider);
                      return account == null
                          ? actions.addAccount(name: _name.text, last4: last4)
                          : actions.editAccount(
                              accountId: account.id,
                              name: _name.text,
                              last4: isCash ? null : last4,
                            );
                    },
                  ),
                ),
          child: busy
              ? VaultFormSave.savingIndicator
              : Text(account == null ? 'Add account' : 'Save changes'),
        ),
      ],
    );
  }
}
