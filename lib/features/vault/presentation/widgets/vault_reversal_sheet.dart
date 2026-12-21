import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/ledger/vault_ledger.dart';
import '../../../../domain/ledger/vault_validation.dart';
import '../../../../domain/models/models.dart';
import '../../../contracts/presentation/widgets/date_field.dart';
import '../../application/vault_actions.dart';
import '../../application/vault_home_view.dart';
import '../../application/vault_providers.dart';
import '../vault_form_support.dart';
import 'vault_negative_warning.dart';

/// Opens Reverse entry (Stitch V5) for a reversible [item]
/// ([VaultItem.reversible]): a bottom sheet on phones, a dialog (max 560)
/// on wider windows. Resolves to true when the reversal was recorded.
Future<bool?> showVaultReversalSheet(BuildContext context, VaultItem item) =>
    showAdaptiveSheet<bool>(
      context,
      (BuildContext _) => VaultReversalSheet(item: item),
    );

/// The entry types that add money to their account.
const Set<VaultEntryType> _inflows = <VaultEntryType>{
  VaultEntryType.openingCapital,
  VaultEntryType.capitalAdded,
  VaultEntryType.lenderReceived,
};

/// Reverse a Vault entry (C-3): a reason (required) and the reversal's
/// own date (from the entry's date, and the Vault start, to today). The
/// entry stays in the history. `validateVaultReversal` is the single error
/// list. When the reversal takes money out of an account (reversing an
/// inflow, or a transfer's destination) and that goes below ₹0, a warning
/// shows (B-3) but never blocks.
class VaultReversalSheet extends ConsumerStatefulWidget {
  const VaultReversalSheet({required this.item, super.key});

  final VaultItem item;

  @override
  ConsumerState<VaultReversalSheet> createState() => _VaultReversalSheetState();
}

class _VaultReversalSheetState extends ConsumerState<VaultReversalSheet>
    with VaultFormSave<VaultReversalSheet> {
  final TextEditingController _reason = TextEditingController();
  CivilDate? _on;

  @override
  void initState() {
    super.initState();
    // "Already reversed" (another device) shows at once.
    gate.touch(VaultFields.vault);
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// The account the reversal takes money out of, or null when it only
  /// puts money back.
  static String? _outOf(VaultEntry e) {
    if (e.type == VaultEntryType.transfer) return e.toAccountId;
    return _inflows.contains(e.type) ? e.accountId : null;
  }

  String _effect(VaultEntry e, Money amount, List<VaultAccount> accounts) {
    final a = vaultAccountName(e.accountId, accounts);
    if (e.type == VaultEntryType.transfer) {
      final to = vaultAccountName(e.toAccountId ?? '', accounts);
      return '${formatInr(amount)} moves back from $to to $a.';
    }
    return _inflows.contains(e.type)
        ? '$a goes down by ${formatInr(amount)}.'
        : '$a goes back up by ${formatInr(amount)}.';
  }

  @override
  Widget build(BuildContext context) {
    final live = watchVaultFormView(ref);
    if (live == null) return const VaultSheetLoading();
    final v = gate.frozenOr<VaultFormView>(live);
    final item = widget.item;
    final original = item.entry!;
    final start = v.settings.startOn;
    final first = original.on.isAfter(start) ? original.on : start;
    final on = _on ?? v.today;
    final errors = validateVaultReversal(
      original: original,
      entries: v.vault.entries,
      on: on,
      reason: _reason.text,
      startOn: start,
      today: v.today,
      lenders: ref.watch(vaultLendersProvider).value ?? const <VaultLender>[],
    );
    final busy = gate.saving;
    final out = _outOf(original);
    final warning = out == null
        ? null
        : negativeBalanceWarning(v.flows, out, on, original.amount);
    final general = gate.errorFor(errors, VaultFields.vault);

    return Column(
      key: const ValueKey<String>('vault_reversal_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(title: 'Reverse this entry?', busy: busy),
        const SizedBox(height: AppSpacing.md),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadii.lgAll,
            border: Border.all(color: AppColors.border),
          ),
          child: Padding(
            padding: AppInsets.cardCompact,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Text(item.title, style: AppTextStyles.titleMd),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    MoneyText(
                      original.amount,
                      key: const ValueKey<String>('vault_reversal_amount'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '${item.accountLabel} · ${formatCivilDate(item.date)}',
                  style: AppTextStyles.bodyMdTabular.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                if (item.note != null)
                  Text(
                    item.note!,
                    style: AppTextStyles.bodyMd.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Recorded by ${original.recordedByName}',
                  style: AppTextStyles.labelMd.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'The entry stays in the history. A reversal entry is added on '
          '${formatCivilDate(on)}: '
          '${_effect(original, original.amount, v.vault.accounts)}',
          key: const ValueKey<String>('vault_reversal_effect'),
          style: AppTextStyles.bodyMdTabular,
        ),
        const SizedBox(height: AppSpacing.md),
        DateField(
          fieldKey: const ValueKey<String>('vault_reversal_date'),
          label: 'Reversal date',
          value: on,
          first: first,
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
          key: const ValueKey<String>('vault_reversal_reason'),
          controller: _reason,
          enabled: !busy,
          maxLength: maxVaultNote,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (String _) =>
              setState(() => gate.touch(VaultFields.reason)),
          decoration: InputDecoration(
            labelText: 'Reason',
            hintText: 'e.g. Entered twice',
            errorText: gate.errorFor(errors, VaultFields.reason),
            counterText: '',
          ),
        ),
        if (warning != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          VaultNegativeWarning(
            key: const ValueKey<String>('vault_reversal_warning'),
            warning: warning,
            accountName: vaultAccountName(warning.accountId, v.vault.accounts),
            on: on,
          ),
        ],
        if (general != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            general,
            key: const ValueKey<String>('vault_reversal_error'),
            style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
          ),
        ],
        ...failureBanner('vault_reversal_failure'),
        const SizedBox(height: AppSpacing.lg),
        Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton(
                key: const ValueKey<String>('vault_reversal_cancel'),
                onPressed: busy ? null : () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: FilledButton(
                key: const ValueKey<String>('vault_reversal_save'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.overdue,
                ),
                onPressed: busy
                    ? null
                    : () => unawaited(_save(v, original, on, errors)),
                child: busy
                    ? VaultFormSave.savingIndicator
                    : const Text('Reverse entry'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _save(
    VaultFormView v,
    VaultEntry original,
    CivilDate on,
    List<FieldError> errors,
  ) => runVaultSave(
    errors: errors,
    freeze: v,
    done: 'Entry reversed',
    write: () => ref
        .read(vaultActionsProvider)
        .reverseEntry(original: original, on: on, reason: _reason.text),
  );
}
