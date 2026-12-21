import 'package:flutter/material.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/ledger/vault_ledger.dart';
import '../../application/vault_home_view.dart';
import 'vault_amount_text.dart';

/// One FY's figures for the selected scope (every account, or one):
/// opening, money in by type, money out by type, and closing ("Today" in
/// the current year). Each type is its own labelled row (no stacked
/// colours). Every figure comes from `vaultYearSummary`.
class VaultYearCard extends StatelessWidget {
  const VaultYearCard({
    required this.figures,
    required this.closingLabel,
    super.key,
  });

  final VaultYearFigures figures;

  /// "Today" or "Closing 31 Mar 2027".
  final String closingLabel;

  @override
  Widget build(BuildContext context) {
    final f = figures;
    final ins = <(VaultFlowKind, Money)>[
      for (final k in VaultFlowKind.values)
        if (f.inByKind[k] case final Money m when !m.isZero) (k, m),
    ];
    final outs = <(VaultFlowKind, Money)>[
      for (final k in VaultFlowKind.values)
        if (f.outByKind[k] case final Money m when !m.isZero) (k, m),
    ];
    return DecoratedBox(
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
            _total(
              'vault_year_opening',
              Icons.flag_outlined,
              'Opening',
              f.opening,
              signed: f.opening,
            ),
            const Divider(height: AppSpacing.lg),
            _total(
              'vault_year_in',
              Icons.south,
              'Money in',
              f.totalIn,
              signed: f.totalIn,
              plus: true,
              tint: AppColors.collectedTint,
              fg: AppColors.collected,
            ),
            for (final (k, m) in ins)
              _part(
                'vault_year_in_${k.name}',
                vaultFlowKindLabel(k, inflow: true),
                m,
              ),
            const Divider(height: AppSpacing.lg),
            _total(
              'vault_year_out',
              Icons.north,
              'Money out',
              f.totalOut,
              signed: f.totalOut.isZero ? Money.zero : -f.totalOut,
            ),
            for (final (k, m) in outs)
              _part(
                'vault_year_out_${k.name}',
                vaultFlowKindLabel(k, inflow: false),
                m,
              ),
            const Divider(height: AppSpacing.lg),
            _total(
              'vault_year_closing',
              Icons.account_balance_wallet_outlined,
              closingLabel,
              f.closing,
              signed: f.closing,
              strong: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _total(
    String key,
    IconData icon,
    String label,
    Money amount, {
    required Money signed,
    bool plus = false,
    bool strong = false,
    Color tint = AppColors.primarySubtle,
    Color fg = AppColors.primary,
  }) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
    child: Row(
      children: <Widget>[
        Container(
          width: AppSizes.avatarMd,
          height: AppSizes.avatarMd,
          decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
          child: Icon(icon, size: AppSizes.iconMd, color: fg),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            label,
            style: strong ? AppTextStyles.titleMd : AppTextStyles.bodyLg,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        VaultAmountText(
          key: ValueKey<String>(key),
          amount: amount,
          signed: signed,
          showPlus: plus && signed.isPositive,
          negativeIsWarning: strong,
        ),
      ],
    ),
  );

  Widget _part(String key, String label, Money amount) => Padding(
    padding: const EdgeInsets.only(
      left: AppSizes.avatarMd + AppSpacing.md,
      top: AppSpacing.xs,
    ),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: AppTextStyles.bodyMd.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        VaultAmountText(
          key: ValueKey<String>(key),
          amount: amount,
          style: AppTextStyles.bodyMd,
          color: AppColors.textSecondary,
        ),
      ],
    ),
  );
}
