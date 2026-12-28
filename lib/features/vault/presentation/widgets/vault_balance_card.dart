import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import 'vault_amount_text.dart';

/// The Vault home's one balance card (v2 compact, Sprint 7 owner layout):
///
/// - the top line: [cashLabel] ("Cash in hand") with the Cash account's
///   figure on the left, and [totalLabel] ("Total across accounts") with
///   every account's total on the right. The two wrap onto two lines when
///   they do not fit side by side (360dp at 1.3x text);
/// - [caption] ("Across 2 accounts · as of 17 Dec 2026");
/// - a divider, then [accounts] (the slim account rows, inset from the
///   border) under an "Accounts" / [closingLabel] heading;
/// - a small [scopeCaption] ("Showing: All accounts" / "Showing: Cash").
///
/// A figure below ₹0 is terracotta and says "Below ₹0" (colour is never
/// the only signal).
class VaultBalanceCard extends StatelessWidget {
  const VaultBalanceCard({
    required this.cashLabel,
    required this.cash,
    required this.totalLabel,
    required this.total,
    required this.caption,
    required this.closingLabel,
    required this.accounts,
    required this.scopeCaption,
    super.key,
  });

  /// "Cash in hand" (current FY) or "Cash at close" (a past FY).
  final String cashLabel;
  final Money cash;

  /// "Total across accounts" or "Closing balance".
  final String totalLabel;
  final Money total;
  final String caption;

  /// "Today" or "Closing": what the account figures are.
  final String closingLabel;
  final Widget accounts;
  final String scopeCaption;

  static const String belowZeroLabel = 'Below ₹0';

  @override
  Widget build(BuildContext context) {
    final label = AppTextStyles.labelMd.copyWith(
      color: AppColors.textSecondary,
    );
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.lgAll,
      ),
      foregroundDecoration: AppDecorations.cardOutline,
      child: ClipRRect(
        borderRadius: AppRadii.lgAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: AppInsets.cardCompact,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Wrap(
                    key: const ValueKey<String>('vault_balance_top'),
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.sm,
                    children: <Widget>[
                      _Figure(
                        figureKey: const ValueKey<String>('vault_cash_in_hand'),
                        label: cashLabel,
                        amount: cash,
                        style: AppTextStyles.currencyDisplay,
                      ),
                      _Figure(
                        figureKey: const ValueKey<String>('vault_cash_total'),
                        label: totalLabel,
                        amount: total,
                        style: AppTextStyles.headlineLgTabular,
                        end: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    caption,
                    key: const ValueKey<String>('vault_cash_caption'),
                    style: AppTextStyles.bodySmTabular.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: AppSizes.borderWidth),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                0,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(child: Text('Accounts', style: label)),
                  const SizedBox(width: AppSpacing.sm),
                  Text(closingLabel, style: label),
                  // Over the balances, clear of the check slot.
                  const SizedBox(width: AppSpacing.sm + AppSizes.iconMd),
                ],
              ),
            ),
            accounts,
            const Divider(height: AppSizes.borderWidth),
            Padding(
              padding: AppInsets.settingsRow,
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.filter_alt_outlined,
                    size: AppSizes.iconSm,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      scopeCaption,
                      key: const ValueKey<String>('vault_scope_caption'),
                      style: label,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A labelled figure of the top line; a very large amount scales down.
class _Figure extends StatelessWidget {
  const _Figure({
    required this.figureKey,
    required this.label,
    required this.amount,
    required this.style,
    this.end = false,
  });

  final Key figureKey;
  final String label;
  final Money amount;
  final TextStyle style;

  /// Right-aligned (the total, when it fits beside the cash figure).
  final bool end;

  @override
  Widget build(BuildContext context) {
    final below = amount.isNegative;
    return Semantics(
      container: true,
      label: '$label ${formatInr(amount)}${below ? ', below ₹0' : ''}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: end
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: AppTextStyles.labelMd.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: VaultAmountText(
              key: figureKey,
              amount: amount,
              signed: amount,
              showPlus: false,
              negativeIsWarning: true,
              style: style,
            ),
          ),
          if (below)
            Text(
              VaultBalanceCard.belowZeroLabel,
              style: AppTextStyles.bodySm.copyWith(color: AppColors.overdue),
            ),
        ],
      ),
    );
  }
}
