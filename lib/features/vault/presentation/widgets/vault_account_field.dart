import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/activity/activity_builder.dart'
    show vaultAccountLabel;
import '../../../../domain/models/models.dart';

/// A Vault account picker (56dp dropdown). [accounts] are the pickable
/// ones (unarchived; see `vaultPickableAccounts`). The chosen account's
/// [balanceOf] shows under the field when given.
class VaultAccountField extends StatelessWidget {
  const VaultAccountField({
    required this.fieldKey,
    required this.label,
    required this.accounts,
    required this.value,
    required this.onChanged,
    this.balanceOf,
    this.errorText,
    this.enabled = true,
    super.key,
  });

  final Key fieldKey;
  final String label;
  final List<VaultAccount> accounts;
  final String? value;
  final ValueChanged<String> onChanged;
  final Money Function(String accountId)? balanceOf;
  final String? errorText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final selected = accounts.any((VaultAccount a) => a.id == value)
        ? value
        : null;
    final balance = selected == null ? null : balanceOf?.call(selected);
    return KeyedSubtree(
      key: fieldKey,
      child: DropdownButtonFormField<String>(
        // A new initial value (e.g. after a swap) rebuilds the field.
        key: ValueKey<String?>(selected),
        initialValue: selected,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          errorText: errorText,
          helperText: balance == null ? null : 'Balance ${formatInr(balance)}',
          helperStyle: AppTextStyles.bodySmTabular.copyWith(
            color: balance != null && balance.isNegative
                ? AppColors.overdue
                : AppColors.textSecondary,
          ),
          constraints: const BoxConstraints(minHeight: AppSizes.inputHeight),
        ),
        items: <DropdownMenuItem<String>>[
          for (final a in accounts)
            DropdownMenuItem<String>(
              value: a.id,
              child: Text(
                vaultAccountLabel(a),
                style: AppTextStyles.bodyLgTabular,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: enabled
            ? (String? id) {
                if (id != null) onChanged(id);
              }
            : null,
      ),
    );
  }
}
