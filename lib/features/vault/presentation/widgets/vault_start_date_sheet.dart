import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/vault_validation.dart';
import '../../../contracts/presentation/widgets/date_field.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/vault_actions.dart';
import '../vault_form_support.dart';

/// Opens Change start date: a bottom sheet on phones, a dialog (max 560)
/// on wider windows.
Future<bool?> showVaultStartDateSheet(BuildContext context) =>
    showAdaptiveSheet<bool>(
      context,
      (BuildContext _) => const VaultStartDateSheet(),
    );

/// Change the Vault start (A-3). `validateVaultStartChange` (shared with
/// the repository) is the error list: the date must differ and not be in
/// the future, and while an entry is dated before the new start the
/// blocker names the earliest one. The error shows as soon as it applies
/// and Save stays disabled (`FormGate.immediate`).
class VaultStartDateSheet extends ConsumerStatefulWidget {
  const VaultStartDateSheet({super.key});

  @override
  ConsumerState<VaultStartDateSheet> createState() =>
      _VaultStartDateSheetState();
}

class _VaultStartDateSheetState extends ConsumerState<VaultStartDateSheet>
    with VaultFormSave<VaultStartDateSheet> {
  @override
  FormGate newGate() => FormGate.immediate();

  CivilDate? _newStart;

  @override
  Widget build(BuildContext context) {
    final live = watchVaultFormView(ref);
    if (live == null) return const VaultSheetLoading();
    final v = gate.frozenOr<VaultFormView>(live);
    final current = v.settings.startOn;
    final newStart = _newStart ?? current;
    final errors = validateVaultStartChange(
      current: current,
      newStart: newStart,
      today: v.today,
      entries: v.vault.entries,
    );
    final busy = gate.saving;
    final first = CivilDate(
      (current.isBefore(v.today) ? current : v.today).year - 10,
      4,
      1,
    );

    return Column(
      key: const ValueKey<String>('vault_start_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(
          title: 'Vault start date',
          subtitle: 'Now ${formatCivilDate(current)}',
          busy: busy,
        ),
        const SizedBox(height: AppSpacing.md),
        DateField(
          fieldKey: const ValueKey<String>('vault_start_date'),
          label: 'New start date',
          value: newStart,
          first: first,
          last: v.today,
          errorText: gate.errorFor(errors, VaultFields.startOn),
          onChanged: (CivilDate d) {
            if (busy) return;
            setState(() => _newStart = d);
          },
        ),
        const SizedBox(height: AppSpacing.md),
        const LedgerBanner(
          text:
              'Opening capital moves with the start date. Loans and '
              'collections count from the new date, and every figure is '
              "worked out again. It can't move later while entries exist "
              'before the new date.',
          kind: StatusKind.info,
          icon: Icons.info_outline,
        ),
        ...failureBanner('vault_start_failure'),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const ValueKey<String>('vault_start_save'),
          onPressed: gate.canSave(errors)
              ? () => unawaited(
                  runVaultSave(
                    errors: errors,
                    freeze: v,
                    done: 'Start date changed',
                    write: () => ref
                        .read(vaultActionsProvider)
                        .changeStartDate(newStart: newStart),
                  ),
                )
              : null,
          child: busy
              ? VaultFormSave.savingIndicator
              : const Text('Change start date'),
        ),
      ],
    );
  }
}
