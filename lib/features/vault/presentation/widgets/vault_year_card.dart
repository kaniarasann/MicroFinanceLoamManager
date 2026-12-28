import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/ledger/vault_ledger.dart';
import '../../application/vault_home_view.dart';
import 'vault_amount_text.dart';

/// One FY's figures for the selected scope (every account, or one), as a
/// 2-column grid of label-over-value cells (v2 compact):
///
/// - Opening, closing ([closingLabel]: "Today" in the current year), money
///   in and money out;
/// - then "Money in by type" and "Money out by type", one labelled cell per
///   type that moved.
///
/// Every cell carries its own label (no stacked colours; colour is never
/// the only signal: money in also has a "+", money out a "−"). Every figure
/// comes from `vaultYearSummary`.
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
    final ins = <_Cell>[
      for (final k in VaultFlowKind.values)
        if (f.inByKind[k] case final Money m when !m.isZero)
          _Cell(
            valueKey: 'vault_year_in_${k.name}',
            label: vaultFlowKindLabel(k, inflow: true),
            amount: m,
            minor: true,
          ),
    ];
    final outs = <_Cell>[
      for (final k in VaultFlowKind.values)
        if (f.outByKind[k] case final Money m when !m.isZero)
          _Cell(
            valueKey: 'vault_year_out_${k.name}',
            label: vaultFlowKindLabel(k, inflow: false),
            amount: m,
            minor: true,
          ),
    ];
    final totals = <_Cell>[
      _Cell(
        valueKey: 'vault_year_opening',
        label: 'Opening',
        amount: f.opening,
        signed: f.opening,
      ),
      _Cell(
        valueKey: 'vault_year_closing',
        label: closingLabel,
        amount: f.closing,
        signed: f.closing,
        strong: true,
      ),
      _Cell(
        valueKey: 'vault_year_in',
        label: 'Money in',
        amount: f.totalIn,
        signed: f.totalIn,
        plus: true,
      ),
      _Cell(
        valueKey: 'vault_year_out',
        label: 'Money out',
        amount: f.totalOut,
        signed: f.totalOut.isZero ? Money.zero : -f.totalOut,
      ),
    ];
    final sub = AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary);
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
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ..._grid(totals),
            if (ins.isNotEmpty) ...<Widget>[
              const Divider(height: AppSpacing.lg),
              Text('Money in by type', style: sub),
              const SizedBox(height: AppSpacing.sm),
              ..._grid(ins),
            ],
            if (outs.isNotEmpty) ...<Widget>[
              const Divider(height: AppSpacing.lg),
              Text('Money out by type', style: sub),
              const SizedBox(height: AppSpacing.sm),
              ..._grid(outs),
            ],
          ],
        ),
      ),
    );
  }

  /// Two cells a row; an odd last cell keeps half the width.
  static List<Widget> _grid(List<_Cell> cells) => <Widget>[
    for (var i = 0; i < cells.length; i += 2) ...<Widget>[
      if (i > 0) const SizedBox(height: AppSpacing.md),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(child: cells[i]),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: i + 1 < cells.length
                ? cells[i + 1]
                : const SizedBox.shrink(),
          ),
        ],
      ),
    ],
  ];
}

/// A label over its value.
class _Cell extends StatelessWidget {
  const _Cell({
    required this.valueKey,
    required this.label,
    required this.amount,
    this.signed,
    this.plus = false,
    this.strong = false,
    this.minor = false,
  });

  final String valueKey;
  final String label;
  final Money amount;
  final Money? signed;
  final bool plus;

  /// The closing: titled, and terracotta below ₹0 (with its label).
  final bool strong;

  /// A by-type cell: smaller, secondary.
  final bool minor;

  @override
  Widget build(BuildContext context) {
    final s = signed;
    final below = strong && amount.isNegative;
    return Semantics(
      container: true,
      label:
          '$label '
          '${s == null ? formatInr(amount) : '${plus && s.isPositive ? '+' : ''}${formatInr(s)}'}'
          '${below ? ', below ₹0' : ''}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style:
                (strong ? AppTextStyles.labelMdStrong : AppTextStyles.labelMd)
                    .copyWith(
                      color: strong
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: minor
                ? VaultAmountText(
                    key: ValueKey<String>(valueKey),
                    amount: amount,
                    style: AppTextStyles.bodyMd,
                  )
                : VaultAmountText(
                    key: ValueKey<String>(valueKey),
                    amount: amount,
                    signed: s,
                    showPlus: plus && (s?.isPositive ?? false),
                    negativeIsWarning: strong,
                    style: strong ? AppTextStyles.titleMd : null,
                  ),
          ),
          if (below)
            Text(
              'Below ₹0',
              style: AppTextStyles.bodySm.copyWith(color: AppColors.overdue),
            ),
        ],
      ),
    );
  }
}
