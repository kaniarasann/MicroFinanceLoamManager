import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/currency_field.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../../../domain/ledger/vault_accounts.dart';
import '../../../../domain/ledger/vault_ledger.dart';
import '../../../../domain/ledger/vault_validation.dart';
import '../../../../domain/models/models.dart';
import '../../../contracts/presentation/widgets/date_field.dart';
import '../../application/vault_actions.dart';
import '../../application/vault_home_view.dart' show vaultAccountName;
import '../vault_form_support.dart';
import 'vault_account_field.dart';
import 'vault_negative_warning.dart';

/// Opens Add entry (Stitch V3): a bottom sheet on phones, a dialog (max
/// 560) on wider windows. Resolves to true when an entry was recorded.
Future<bool?> showVaultEntrySheet(BuildContext context) =>
    showAdaptiveSheet<bool>(
      context,
      (BuildContext _) => const VaultEntrySheet(),
    );

/// The entry types this sheet records (C-1). The lender types are recorded
/// from the lender screens (Task 11); opening capital only at set-up or via
/// "Correct opening capital"; transfers and reversals have their own sheets.
const List<VaultEntryType> vaultEntrySheetTypes = <VaultEntryType>[
  VaultEntryType.expense,
  VaultEntryType.capitalAdded,
  VaultEntryType.withdrawal,
];

String _typeLabel(VaultEntryType t) => switch (t) {
  VaultEntryType.expense => 'Expense',
  VaultEntryType.capitalAdded => 'Capital added',
  VaultEntryType.withdrawal => 'Owner withdrawal',
  _ => t.name,
};

/// Add entry: type, amount, account (unarchived only), category for an
/// expense ("Other" requires a note), date (Vault start ≤ date ≤ today)
/// and an optional note. `validateVaultEntry` (the repository's own
/// validator) is the single error list behind both the errors shown and
/// the Save gate. An outflow that would take the account below ₹0 shows a
/// warning (B-3) but never blocks.
class VaultEntrySheet extends ConsumerStatefulWidget {
  const VaultEntrySheet({super.key});

  @override
  ConsumerState<VaultEntrySheet> createState() => _VaultEntrySheetState();
}

class _VaultEntrySheetState extends ConsumerState<VaultEntrySheet>
    with VaultFormSave<VaultEntrySheet> {
  final TextEditingController _amountText = TextEditingController();
  final TextEditingController _note = TextEditingController();
  VaultEntryType _type = VaultEntryType.expense;
  Money? _amount;
  String _accountId = cashAccountId;
  String? _categoryId;
  CivilDate? _on;

  @override
  void dispose() {
    _amountText.dispose();
    _note.dispose();
    super.dispose();
  }

  List<FieldError> _errors(VaultFormView v, CivilDate on) => validateVaultEntry(
    type: _type,
    amount: _amount ?? Money.zero,
    on: on,
    accountId: _accountId,
    accounts: v.vault.accounts,
    startOn: v.settings.startOn,
    today: v.today,
    categoryId: _type == VaultEntryType.expense ? _categoryId : null,
    categories: v.vault.categories,
    note: _note.text,
  );

  @override
  Widget build(BuildContext context) {
    final live = watchVaultFormView(ref);
    if (live == null) return const VaultSheetLoading();
    final v = gate.frozenOr<VaultFormView>(live);
    final on = _on ?? v.today;
    final errors = _errors(v, on);
    final busy = gate.saving;
    final accounts = vaultPickableAccounts(v.vault.accounts);
    final isExpense = _type == VaultEntryType.expense;
    final amount = _amount ?? Money.zero;
    final warning = _type == VaultEntryType.capitalAdded || !amount.isPositive
        ? null
        : negativeBalanceWarning(v.flows, _accountId, on, amount);
    final balances = vaultBalancesOn(v.flows, v.vault.accounts, on);
    final needsNote = isExpense && _categoryId == otherCategoryId;

    return Column(
      key: const ValueKey<String>('vault_entry_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(title: 'Add entry', busy: busy),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Type',
          style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final t in vaultEntrySheetTypes)
              ChoiceChip(
                key: ValueKey<String>('vault_entry_type_${t.name}'),
                label: Text(_typeLabel(t)),
                selected: t == _type,
                onSelected: busy ? null : (bool _) => setState(() => _type = t),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        CurrencyField(
          key: const ValueKey<String>('vault_entry_amount'),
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
        VaultAccountField(
          fieldKey: const ValueKey<String>('vault_entry_account'),
          label: 'Account',
          accounts: accounts,
          value: _accountId,
          enabled: !busy,
          balanceOf: balances.of,
          errorText: gate.errorFor(errors, VaultFields.accountId),
          onChanged: (String id) => setState(() {
            _accountId = id;
            gate.touch(VaultFields.accountId);
          }),
        ),
        if (isExpense) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _categoryField(v, errors, busy),
        ],
        const SizedBox(height: AppSpacing.md),
        DateField(
          fieldKey: const ValueKey<String>('vault_entry_date'),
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
          key: const ValueKey<String>('vault_entry_note'),
          controller: _note,
          enabled: !busy,
          maxLength: maxVaultNote,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (String _) => setState(() => gate.touch(VaultFields.note)),
          decoration: InputDecoration(
            labelText: needsNote ? 'Note' : 'Note (optional)',
            helperText: needsNote ? 'Required for "Other"' : null,
            errorText: gate.errorFor(errors, VaultFields.note),
            counterText: '',
          ),
        ),
        if (warning != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          VaultNegativeWarning(
            key: const ValueKey<String>('vault_entry_warning'),
            warning: warning,
            accountName: vaultAccountName(_accountId, v.vault.accounts),
            on: on,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Text(
          'Saved to the Vault for ${FinancialYear.of(on).label}.',
          key: const ValueKey<String>('vault_entry_fy'),
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyMdTabular.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        ...failureBanner('vault_entry_failure'),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          key: const ValueKey<String>('vault_entry_save'),
          onPressed: busy
              ? null
              : () => unawaited(
                  runVaultSave(
                    errors: errors,
                    freeze: v,
                    done: 'Entry saved',
                    write: () => ref
                        .read(vaultActionsProvider)
                        .recordEntry(
                          type: _type,
                          amount: amount,
                          on: on,
                          accountId: _accountId,
                          categoryId: isExpense ? _categoryId : null,
                          note: _note.text,
                        ),
                  ),
                ),
          child: busy
              ? VaultFormSave.savingIndicator
              : const Text('Save entry'),
        ),
      ],
    );
  }

  Widget _categoryField(VaultFormView v, List<FieldError> errors, bool busy) {
    final custom = <VaultCategory>[...v.vault.categories]
      ..sort(
        (VaultCategory a, VaultCategory b) =>
            a.nameLower.compareTo(b.nameLower),
      );
    final items = <(String, String)>[
      for (final p in presetExpenseCategories)
        if (p.id != otherCategoryId) (p.id, p.name),
      for (final c in custom) (c.id, c.name),
      (otherCategoryId, presetExpenseCategory(otherCategoryId)!.name),
    ];
    return KeyedSubtree(
      key: gate.anchor(VaultFields.categoryId),
      child: KeyedSubtree(
        key: const ValueKey<String>('vault_entry_category'),
        child: DropdownButtonFormField<String>(
          initialValue: _categoryId,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Category',
            errorText: gate.errorFor(errors, VaultFields.categoryId),
            constraints: const BoxConstraints(minHeight: AppSizes.inputHeight),
          ),
          items: <DropdownMenuItem<String>>[
            for (final (id, name) in items)
              DropdownMenuItem<String>(
                value: id,
                child: Text(
                  name,
                  style: AppTextStyles.bodyLg,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: busy
              ? null
              : (String? id) => setState(() {
                  _categoryId = id;
                  gate.touch(VaultFields.categoryId);
                }),
        ),
      ),
    );
  }
}
