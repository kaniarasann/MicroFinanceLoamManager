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
import '../../../../domain/ledger/vault_validation.dart';
import '../../../../domain/models/models.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/vault_actions.dart';
import '../../application/vault_home_view.dart' show vaultAccountName;
import '../vault_form_support.dart';

/// Opens Correct opening capital for the opening entry [opening]: a bottom
/// sheet on phones, a dialog (max 560) on wider windows.
Future<bool?> showVaultCorrectOpeningSheet(
  BuildContext context, {
  required VaultEntry opening,
}) => showAdaptiveSheet<bool>(
  context,
  (BuildContext _) => VaultCorrectOpeningSheet(opening: opening),
);

/// The note shown in the correction flow: the correction counts on the
/// Vault start [start] and can't be undone; it moves with the start.
String vaultCorrectionStartNote(CivilDate start) =>
    'The correction counts on the Vault start, ${formatCivilDate(start)}, '
    "and can't be undone. If the start date changes later, the corrected "
    'opening moves with it.';

/// Correct opening capital (A-3): the opening entry is reversed and a new
/// one recorded, both on the Vault start, in one save; never an edit.
/// `validateVaultOpeningCorrection` (shared with the repository) is the
/// error list: a new amount above ₹0 that differs, and a reason.
class VaultCorrectOpeningSheet extends ConsumerStatefulWidget {
  const VaultCorrectOpeningSheet({required this.opening, super.key});

  final VaultEntry opening;

  @override
  ConsumerState<VaultCorrectOpeningSheet> createState() =>
      _VaultCorrectOpeningSheetState();
}

class _VaultCorrectOpeningSheetState
    extends ConsumerState<VaultCorrectOpeningSheet>
    with VaultFormSave<VaultCorrectOpeningSheet> {
  final TextEditingController _amountText = TextEditingController();
  final TextEditingController _reason = TextEditingController();
  Money? _amount;

  @override
  void initState() {
    super.initState();
    // "Already reversed" (another device) shows at once.
    gate.touch(VaultFields.vault);
  }

  @override
  void dispose() {
    _amountText.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = watchVaultFormView(ref);
    if (live == null) return const VaultSheetLoading();
    final v = gate.frozenOr<VaultFormView>(live);
    final opening = widget.opening;
    final start = v.settings.startOn;
    final errors = validateVaultOpeningCorrection(
      original: opening,
      entries: v.vault.entries,
      newAmount: _amount,
      reason: _reason.text,
      startOn: start,
      today: v.today,
    );
    final busy = gate.saving;
    final account = vaultAccountName(opening.accountId, v.vault.accounts);
    final general = gate.errorFor(errors, VaultFields.vault);
    final dateError = gate.errorFor(errors, VaultFields.on);

    return Column(
      key: const ValueKey<String>('vault_correct_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(
          title: 'Correct opening capital',
          subtitle: '$account · now ${formatInr(opening.amount)}',
          busy: busy,
        ),
        const SizedBox(height: AppSpacing.md),
        CurrencyField(
          key: const ValueKey<String>('vault_correct_amount'),
          controller: _amountText,
          label: 'Correct opening amount',
          enabled: !busy,
          errorText: gate.errorFor(errors, VaultFields.amount),
          onChanged: (Money? m) => setState(() {
            _amount = m;
            gate.touch(VaultFields.amount);
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('vault_correct_reason'),
          controller: _reason,
          enabled: !busy,
          maxLength: maxVaultNote,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (String _) =>
              setState(() => gate.touch(VaultFields.reason)),
          decoration: InputDecoration(
            labelText: 'Reason',
            hintText: 'e.g. Typed the wrong amount',
            errorText: gate.errorFor(errors, VaultFields.reason),
            counterText: '',
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'The old amount stays in the history as a reversal, and the new '
          'amount becomes the opening capital.',
          style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.md),
        LedgerBanner(
          key: const ValueKey<String>('vault_correct_start_note'),
          text: vaultCorrectionStartNote(start),
          kind: StatusKind.info,
          icon: Icons.info_outline,
        ),
        for (final (String key, String? message) in <(String, String?)>[
          ('vault_correct_error', general),
          ('vault_correct_date_error', dateError),
        ])
          if (message != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Text(
              message,
              key: ValueKey<String>(key),
              style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
            ),
          ],
        ...failureBanner('vault_correct_failure'),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const ValueKey<String>('vault_correct_save'),
          onPressed: busy
              ? null
              : () => unawaited(
                  runVaultSave(
                    errors: errors,
                    freeze: v,
                    done: 'Opening capital corrected',
                    write: () => ref
                        .read(vaultActionsProvider)
                        .correctOpening(
                          original: opening,
                          newAmount: _amount ?? Money.zero,
                          reason: _reason.text,
                        ),
                  ),
                ),
          child: busy
              ? VaultFormSave.savingIndicator
              : const Text('Save correction'),
        ),
      ],
    );
  }
}
