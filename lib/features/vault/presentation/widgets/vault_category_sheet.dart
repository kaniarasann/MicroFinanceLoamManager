import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../domain/ledger/vault_validation.dart';
import '../../application/vault_actions.dart';
import '../vault_form_support.dart';

/// Opens Add expense category: a bottom sheet on phones, a dialog (max
/// 560) on wider windows.
Future<bool?> showVaultCategorySheet(BuildContext context) =>
    showAdaptiveSheet<bool>(
      context,
      (BuildContext _) => const VaultCategorySheet(),
    );

/// Add a custom expense category (C-2): 1–30 characters, unique ignoring
/// case among the presets and the company's own. `validateVaultCategoryName`
/// is the error list.
class VaultCategorySheet extends ConsumerStatefulWidget {
  const VaultCategorySheet({super.key});

  @override
  ConsumerState<VaultCategorySheet> createState() => _VaultCategorySheetState();
}

class _VaultCategorySheetState extends ConsumerState<VaultCategorySheet>
    with VaultFormSave<VaultCategorySheet> {
  final TextEditingController _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = watchVaultFormView(ref);
    if (live == null) return const VaultSheetLoading();
    final v = gate.frozenOr<VaultFormView>(live);
    final errors = validateVaultCategoryName(_name.text, v.vault.categories);
    final busy = gate.saving;

    return Column(
      key: const ValueKey<String>('vault_category_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(title: 'Add expense category', busy: busy),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('vault_category_name'),
          controller: _name,
          enabled: !busy,
          autofocus: true,
          maxLength: maxVaultCategoryName,
          maxLengthEnforcement: MaxLengthEnforcement.none,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (String _) => setState(() => gate.touch(VaultFields.name)),
          decoration: InputDecoration(
            labelText: 'Category name',
            hintText: 'e.g. Vehicle repair',
            errorText: gate.errorFor(errors, VaultFields.name),
            counterText: '',
          ),
        ),
        ...failureBanner('vault_category_failure'),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const ValueKey<String>('vault_category_save'),
          onPressed: busy
              ? null
              : () => unawaited(
                  runVaultSave(
                    errors: errors,
                    freeze: v,
                    done: 'Category added',
                    write: () => ref
                        .read(vaultActionsProvider)
                        .addCategory(name: _name.text),
                  ),
                ),
          child: busy
              ? VaultFormSave.savingIndicator
              : const Text('Add category'),
        ),
      ],
    );
  }
}
