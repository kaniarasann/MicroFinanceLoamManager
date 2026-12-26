import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/amount_row.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/activity/activity_builder.dart'
    show vaultAccountLabel;
import '../../../../domain/ledger/vault_ledger.dart';
import '../../../../domain/models/models.dart';
import 'vault_amount_text.dart';

/// The accounts of one FY as slim rows (v2 density, `AppSizes.slimRow`):
/// per account its icon, name, opening and its closing (or "today" for the
/// current year), with "Default" and "Archived" labels and a check on the
/// selected one. A balance below ₹0 is terracotta with a "Below ₹0" label
/// (B-3). Tapping an account filters the year figures and the list to it;
/// tapping it again shows every account.
///
/// Every row keeps the [AppInsets.settingsRow] inset, so icons, pills and
/// figures never touch the card border. [embedded] drops the card's own
/// border (rows inside the Vault balance card).
class VaultAccountsCard extends StatelessWidget {
  const VaultAccountsCard({
    required this.accounts,
    required this.summary,
    required this.defaultBankId,
    required this.closingLabel,
    required this.selectedAccountId,
    required this.onSelect,
    this.embedded = false,
    super.key,
  });

  /// Already ordered (`vaultAccountsShown`).
  final List<VaultAccount> accounts;
  final VaultYearSummary summary;
  final String? defaultBankId;

  /// "Today" (current FY) or "Closing".
  final String closingLabel;
  final String? selectedAccountId;
  final ValueChanged<String?> onSelect;

  /// Rows only, no border of its own (inside another card).
  final bool embedded;

  static const String belowZeroLabel = 'Below ₹0';

  @override
  Widget build(BuildContext context) {
    final rows = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[for (final a in accounts) _row(a)],
    );
    if (embedded) return rows;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.lgAll,
      ),
      foregroundDecoration: AppDecorations.cardOutline,
      child: ClipRRect(borderRadius: AppRadii.lgAll, child: rows),
    );
  }

  Widget _row(VaultAccount a) {
    final f = summary.byAccount[a.id];
    final opening = f?.opening ?? Money.zero;
    final closing = f?.closing ?? Money.zero;
    final selected = selectedAccountId == a.id;
    final below = closing.isNegative;
    final isDefault = !a.isCash && a.id == defaultBankId;
    final name = vaultAccountLabel(a);
    return Semantics(
      button: true,
      selected: selected,
      label:
          '$name${isDefault ? ', default bank' : ''}'
          '${a.archived ? ', archived' : ''}. '
          'Opening ${formatInr(opening)}. $closingLabel ${formatInr(closing)}'
          '${below ? ', $belowZeroLabel' : ''}'
          '${selected ? '. Showing this account' : ''}',
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.primarySubtle : AppColors.surface,
        child: InkWell(
          key: ValueKey<String>('vault_account_${a.id}'),
          onTap: () => onSelect(selected ? null : a.id),
          highlightColor: AppColors.pressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSizes.slimRow),
            child: Padding(
              key: ValueKey<String>('vault_account_row_${a.id}'),
              padding: AppInsets.settingsRow,
              // Line 1: icon, name, balance and the check. Line 2 (under the
              // name, full width): the opening and any pills, so a pill
              // never competes with the balance for room at 1.3x text.
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    a.isCash
                        ? Icons.payments_outlined
                        : Icons.account_balance_outlined,
                    size: AppSizes.iconMd,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        AmountRow(
                          title: Text(
                            name,
                            style: AppTextStyles.bodyLgTabular,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          amount: VaultAmountText(
                            key: ValueKey<String>(
                              'vault_account_closing_${a.id}',
                            ),
                            amount: closing,
                            signed: closing,
                            showPlus: false,
                            negativeIsWarning: true,
                          ),
                          // Always reserved, so the balances align.
                          trailing: SizedBox.square(
                            dimension: AppSizes.iconMd,
                            child: selected
                                ? Icon(
                                    Icons.check,
                                    key: ValueKey<String>(
                                      'vault_account_check_${a.id}',
                                    ),
                                    size: AppSizes.iconMd,
                                    color: AppColors.primary,
                                  )
                                : null,
                          ),
                        ),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            Text(
                              'Opening ${formatInr(opening)}',
                              key: ValueKey<String>(
                                'vault_account_opening_${a.id}',
                              ),
                              style: AppTextStyles.bodySmTabular.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            if (isDefault)
                              const StatusPill(
                                label: 'Default',
                                kind: StatusKind.info,
                                icon: Icons.star_outline,
                              ),
                            if (a.archived)
                              const StatusPill(
                                label: 'Archived',
                                kind: StatusKind.neutral,
                                icon: Icons.inventory_2_outlined,
                              ),
                            if (below)
                              StatusPill(
                                key: ValueKey<String>(
                                  'vault_account_below_${a.id}',
                                ),
                                label: belowZeroLabel,
                                kind: StatusKind.overdue,
                                icon: Icons.warning_amber_outlined,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
