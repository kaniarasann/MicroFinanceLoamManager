import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';

/// A Vault amount on one line (never wrapped), with tabular figures.
///
/// - [signed] > 0: "+₹2,00,000" in sage (money in);
/// - [signed] < 0: "−₹1,200" in `textPrimary` (money out is not an error,
///   so it is never terracotta);
/// - [signed] null: [amount] unsigned (a transfer between the owner's own
///   accounts).
///
/// [negativeIsWarning] paints a negative figure terracotta (an account
/// below ₹0, B-3); the caller pairs it with a label.
class VaultAmountText extends StatelessWidget {
  const VaultAmountText({
    required this.amount,
    this.signed,
    this.showPlus = true,
    this.negativeIsWarning = false,
    this.style,
    this.color,
    super.key,
  });

  /// The unsigned amount, shown when [signed] is null.
  final Money amount;
  final Money? signed;

  /// Prefix "+" on money in.
  final bool showPlus;
  final bool negativeIsWarning;

  /// Defaults to [AppTextStyles.currencyItem].
  final TextStyle? style;

  /// Overrides the sign colour.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final s = signed;
    final String text;
    final Color fg;
    if (s == null) {
      text = formatInr(amount);
      fg = AppColors.textPrimary;
    } else if (s.isPositive) {
      text = showPlus ? '+${formatInr(s)}' : formatInr(s);
      fg = showPlus ? AppColors.collected : AppColors.textPrimary;
    } else {
      text = formatInr(s);
      fg = s.isNegative && negativeIsWarning
          ? AppColors.overdue
          : AppColors.textPrimary;
    }
    return Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.visible,
      style: AppTextStyles.tabular(
        style ?? AppTextStyles.currencyItem,
      ).copyWith(color: color ?? fg),
    );
  }
}
