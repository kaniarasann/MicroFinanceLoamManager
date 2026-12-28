import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import '../../application/vault_home_view.dart' show vaultAccountName;
import '../vault_form_support.dart';

/// Opens Change default bank: a bottom sheet on phones, a dialog (max
/// 560) on wider windows.
Future<bool?> showVaultDefaultBankSheet(
  BuildContext context, {
  String? initial,
}) => showAdaptiveSheet<bool>(
  context,
  (BuildContext _) => VaultDefaultBankSheet(initial: initial),
);

/// The re-attribution note of a default-bank change (E-3, Gate 1), naming
/// the new default [to].
String vaultDefaultBankNote(String to) =>
    'Only new UPI and bank payments go to $to. Payments already recorded '
    'keep the account they were saved with. Older payments saved without '
    'an account (from before the Vault) always count in the current '
    'default bank, so they move to $to. The total across accounts does not '
    'change.';

/// Change the default bank (E-3): one of the unarchived bank accounts.
/// The note explains that only new collector / UPI / bank payments change
/// and earlier ones keep their account.
class VaultDefaultBankSheet extends ConsumerStatefulWidget {
  const VaultDefaultBankSheet({this.initial, super.key});

  /// The bank pre-selected (from a row's "Make default"); else the current
  /// default.
  final String? initial;

  @override
  ConsumerState<VaultDefaultBankSheet> createState() =>
      _VaultDefaultBankSheetState();
}

class _VaultDefaultBankSheetState extends ConsumerState<VaultDefaultBankSheet>
    with VaultFormSave<VaultDefaultBankSheet> {
  late String? _picked = widget.initial;

  @override
  Widget build(BuildContext context) {
    final live = watchVaultFormView(ref);
    if (live == null) return const VaultSheetLoading();
    final v = gate.frozenOr<VaultFormView>(live);
    final banks = <VaultAccount>[
      for (final a in vaultPickableAccounts(v.vault.accounts))
        if (!a.isCash) a,
    ];
    final current = v.vault.company.defaultBankAccountId;
    final chosen = _picked ?? current;
    final errors = <FieldError>[
      if (!banks.any((VaultAccount a) => a.id == chosen))
        const FieldError(VaultFields.accountId, 'Choose a bank account.')
      else if (chosen == current)
        const FieldError(
          VaultFields.accountId,
          'This is already the default bank.',
        ),
    ];
    final busy = gate.saving;
    final error = gate.errorFor(errors, VaultFields.accountId);

    return Column(
      key: const ValueKey<String>('vault_default_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(title: 'Default bank', busy: busy),
        const SizedBox(height: AppSpacing.sm),
        RadioGroup<String>(
          groupValue: chosen,
          onChanged: (String? id) {
            if (busy || id == null) return;
            setState(() {
              _picked = id;
              gate.touch(VaultFields.accountId);
            });
          },
          child: Column(
            children: <Widget>[
              for (final a in banks)
                RadioListTile<String>(
                  key: ValueKey<String>('vault_default_${a.id}'),
                  contentPadding: EdgeInsets.zero,
                  value: a.id,
                  title: Text(
                    vaultAccountLabel(a),
                    style: AppTextStyles.bodyLgTabular,
                  ),
                  subtitle: a.id == current
                      ? const Text(
                          'Current default',
                          style: AppTextStyles.bodySm,
                        )
                      : null,
                ),
            ],
          ),
        ),
        if (error != null)
          Text(
            error,
            key: const ValueKey<String>('vault_default_error'),
            style: AppTextStyles.bodySm.copyWith(color: AppColors.overdue),
          ),
        const SizedBox(height: AppSpacing.md),
        LedgerBanner(
          key: const ValueKey<String>('vault_default_note'),
          text: vaultDefaultBankNote(
            chosen == null
                ? 'the new default bank'
                : vaultAccountName(chosen, v.vault.accounts),
          ),
          kind: StatusKind.info,
          icon: Icons.info_outline,
        ),
        ...failureBanner('vault_default_failure'),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const ValueKey<String>('vault_default_save'),
          onPressed: busy
              ? null
              : () => unawaited(
                  runVaultSave(
                    errors: errors,
                    freeze: v,
                    done: 'Default bank changed',
                    write: () => ref
                        .read(vaultActionsProvider)
                        .setDefaultBank(accountId: chosen!),
                  ),
                ),
          child: busy
              ? VaultFormSave.savingIndicator
              : const Text('Make default'),
        ),
      ],
    );
  }
}
