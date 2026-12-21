import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/currency_field.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/vault_accounts.dart';
import '../../../../domain/ledger/vault_ledger.dart';
import '../../../../domain/ledger/vault_validation.dart';
import '../../../../domain/models/models.dart';
import '../../../contracts/presentation/widgets/date_field.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/vault_actions.dart';
import '../../application/vault_home_view.dart' show vaultAccountName;
import '../vault_form_support.dart';
import 'vault_account_field.dart';
import 'vault_negative_warning.dart';

/// Opens Transfer (Stitch V4): a bottom sheet on phones, a dialog (max
/// 560) on wider windows. Resolves to true when a transfer was recorded.
Future<bool?> showVaultTransferSheet(BuildContext context) =>
    showAdaptiveSheet<bool>(
      context,
      (BuildContext _) => const VaultTransferSheet(),
    );

/// Transfer (B-2): from / to (unarchived accounts, different), amount,
/// date and an optional note. `validateVaultTransfer` is the single error
/// list. Taking the source account below ₹0 shows a warning (B-3) but
/// never blocks.
class VaultTransferSheet extends ConsumerStatefulWidget {
  const VaultTransferSheet({super.key});

  @override
  ConsumerState<VaultTransferSheet> createState() => _VaultTransferSheetState();
}

class _VaultTransferSheetState extends ConsumerState<VaultTransferSheet>
    with VaultFormSave<VaultTransferSheet> {
  final TextEditingController _amountText = TextEditingController();
  final TextEditingController _note = TextEditingController();
  Money? _amount;
  String? _from;
  String? _to;
  bool _picked = false;
  CivilDate? _on;

  @override
  void dispose() {
    _amountText.dispose();
    _note.dispose();
    super.dispose();
  }

  /// From Cash to the default bank (or the first other account) until the
  /// owner picks.
  void _defaults(VaultFormView v, List<VaultAccount> accounts) {
    if (_picked) return;
    _from = cashAccountId;
    final bank = v.vault.company.defaultBankAccountId;
    _to = accounts.any((VaultAccount a) => a.id == bank)
        ? bank
        : accounts
              .where((VaultAccount a) => a.id != cashAccountId)
              .firstOrNull
              ?.id;
  }

  void _swap() => setState(() {
    _picked = true;
    final f = _from;
    _from = _to;
    _to = f;
  });

  @override
  Widget build(BuildContext context) {
    final live = watchVaultFormView(ref);
    if (live == null) return const VaultSheetLoading();
    final v = gate.frozenOr<VaultFormView>(live);
    final accounts = vaultPickableAccounts(v.vault.accounts);
    _defaults(v, accounts);
    final on = _on ?? v.today;
    final amount = _amount ?? Money.zero;
    final errors = validateVaultTransfer(
      amount: amount,
      on: on,
      fromAccountId: _from,
      toAccountId: _to,
      accounts: v.vault.accounts,
      startOn: v.settings.startOn,
      today: v.today,
      note: _note.text,
    );
    final busy = gate.saving;
    final balances = vaultBalancesOn(v.flows, v.vault.accounts, on);
    final from = _from;
    final warning = from == null || !amount.isPositive
        ? null
        : negativeBalanceWarning(v.flows, from, on, amount);

    return Column(
      key: const ValueKey<String>('vault_transfer_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(title: 'Transfer', busy: busy),
        if (accounts.length < 2) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          const LedgerBanner(
            key: ValueKey<String>('vault_transfer_one_account'),
            text:
                'A transfer needs two accounts. Add a bank account in '
                'Vault settings first.',
            kind: StatusKind.info,
            icon: Icons.info_outline,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        VaultAccountField(
          fieldKey: const ValueKey<String>('vault_transfer_from'),
          label: 'From account',
          accounts: accounts,
          value: _from,
          enabled: !busy,
          balanceOf: balances.of,
          errorText: gate.errorFor(errors, VaultFields.accountId),
          onChanged: (String id) => setState(() {
            _picked = true;
            _from = id;
            gate.touch(VaultFields.accountId);
          }),
        ),
        Center(
          child: IconButton.outlined(
            key: const ValueKey<String>('vault_transfer_swap'),
            tooltip: 'Swap accounts',
            icon: const Icon(Icons.swap_vert),
            onPressed: busy ? null : _swap,
          ),
        ),
        VaultAccountField(
          fieldKey: const ValueKey<String>('vault_transfer_to'),
          label: 'To account',
          accounts: accounts,
          value: _to,
          enabled: !busy,
          balanceOf: balances.of,
          errorText: gate.errorFor(errors, VaultFields.toAccountId),
          onChanged: (String id) => setState(() {
            _picked = true;
            _to = id;
            gate.touch(VaultFields.toAccountId);
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        CurrencyField(
          key: const ValueKey<String>('vault_transfer_amount'),
          controller: _amountText,
          label: 'Amount',
          enabled: !busy,
          errorText: gate.errorFor(errors, VaultFields.amount),
          onChanged: (Money? m) => setState(() {
            _amount = m;
            gate.touch(VaultFields.amount);
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        DateField(
          fieldKey: const ValueKey<String>('vault_transfer_date'),
          label: 'Date',
          value: on,
          first: v.settings.startOn,
          last: v.today,
          errorText: gate.errorFor(errors, VaultFields.on),
          onChanged: (CivilDate d) {
            if (busy) return;
            setState(() {
              _on = d;
              gate.touch(VaultFields.on);
            });
          },
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('vault_transfer_note'),
          controller: _note,
          enabled: !busy,
          maxLength: maxVaultNote,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (String _) => setState(() => gate.touch(VaultFields.note)),
          decoration: InputDecoration(
            labelText: 'Note (optional)',
            errorText: gate.errorFor(errors, VaultFields.note),
            counterText: '',
          ),
        ),
        if (warning != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          VaultNegativeWarning(
            key: const ValueKey<String>('vault_transfer_warning'),
            warning: warning,
            accountName: vaultAccountName(warning.accountId, v.vault.accounts),
            on: on,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        const LedgerBanner(
          text:
              'A transfer moves money between your accounts. Total cash in '
              "hand doesn't change.",
          kind: StatusKind.info,
          icon: Icons.info_outline,
        ),
        ...failureBanner('vault_transfer_failure'),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          key: const ValueKey<String>('vault_transfer_save'),
          onPressed: busy
              ? null
              : () => unawaited(
                  runVaultSave(
                    errors: errors,
                    freeze: v,
                    done: 'Transfer saved',
                    write: () => ref
                        .read(vaultActionsProvider)
                        .recordTransfer(
                          amount: amount,
                          on: on,
                          fromAccountId: _from!,
                          toAccountId: _to!,
                          note: _note.text,
                        ),
                  ),
                ),
          child: busy
              ? VaultFormSave.savingIndicator
              : Text(
                  amount.isPositive
                      ? 'Transfer ${formatInr(amount)}'
                      : 'Transfer',
                  style: AppTextStyles.tabular(const TextStyle()),
                ),
        ),
      ],
    );
  }
}
