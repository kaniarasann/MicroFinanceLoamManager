import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/activity/activity_builder.dart'
    show vaultAccountLabel;
import '../../../../domain/ledger/vault_ledger.dart';
import '../../../../domain/models/models.dart';
import 'vault_amount_text.dart';

/// The accounts of one FY: per account its opening and its closing (or
/// "today" for the current year), with "Default" and "Archived" labels. A
/// balance below ₹0 is terracotta with a "Below ₹0" label (B-3). Tapping
/// an account filters the year figures and the list to it; tapping it
/// again shows every account.
class VaultAccountsCard extends StatelessWidget {
  const VaultAccountsCard({
    required this.accounts,
    required this.summary,
    required this.defaultBankId,
    required this.closingLabel,
    required this.selectedAccountId,
    required this.onSelect,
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

  static const String belowZeroLabel = 'Below ₹0';

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.lgAll,
        border: Border.all(color: AppColors.border),
      ),
      child: ClipRRect(
        borderRadius: AppRadii.lgAll,
        child: Column(
          children: <Widget>[
            for (var i = 0; i < accounts.length; i++) ...<Widget>[
              if (i > 0) const Divider(height: AppSizes.borderWidth),
              _row(accounts[i]),
            ],
          ],
        ),
      ),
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
          '${below ? ', $belowZeroLabel' : ''}',
      excludeSemantics: true,
      child: Material(
        color: selected ? AppColors.primarySubtle : AppColors.surface,
        child: InkWell(
          key: ValueKey<String>('vault_account_${a.id}'),
          onTap: () => onSelect(selected ? null : a.id),
          highlightColor: AppColors.pressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppSizes.minTouchTarget,
            ),
            child: Padding(
              padding: AppInsets.listRow,
              child: Row(
                children: <Widget>[
                  Container(
                    width: AppSizes.avatarMd,
                    height: AppSizes.avatarMd,
                    decoration: const BoxDecoration(
                      color: AppColors.primarySubtle,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      a.isCash
                          ? Icons.payments_outlined
                          : Icons.account_balance_outlined,
                      size: AppSizes.iconMd,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          name,
                          style: AppTextStyles.titleMdTabular,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Opening ${formatInr(opening)}',
                          key: ValueKey<String>(
                            'vault_account_opening_${a.id}',
                          ),
                          style: AppTextStyles.bodyMdTabular.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        if (isDefault || a.archived || below) ...<Widget>[
                          const SizedBox(height: AppSpacing.xs),
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.xs,
                            children: <Widget>[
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
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        closingLabel,
                        style: AppTextStyles.labelMd.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      VaultAmountText(
                        key: ValueKey<String>('vault_account_closing_${a.id}'),
                        amount: closing,
                        signed: closing,
                        showPlus: false,
                        negativeIsWarning: true,
                      ),
                    ],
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
