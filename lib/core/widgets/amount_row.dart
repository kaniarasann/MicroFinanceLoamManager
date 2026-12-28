import 'package:flutter/widgets.dart';

import '../theme/app_theme.dart';

/// A row of a flexible [title], an [amount] at its natural width, and an
/// optional fixed [trailing] widget.
///
/// The amount may take at most [AppSizes.rowAmountMaxFraction] of the row.
/// Past that it scales down instead of overflowing (a ₹1 crore balance at
/// 360dp × 1.3). Ordinary amounts keep their size and the title gets the rest.
class AmountRow extends StatelessWidget {
  const AmountRow({
    required this.title,
    required this.amount,
    this.trailing,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    super.key,
  });

  final Widget title;
  final Widget amount;
  final Widget? trailing;
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) => Row(
        crossAxisAlignment: crossAxisAlignment,
        children: <Widget>[
          Expanded(child: title),
          const SizedBox(width: AppSpacing.sm),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: box.maxWidth * AppSizes.rowAmountMaxFraction,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: amount,
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: AppSpacing.sm),
            trailing!,
          ],
        ],
      ),
    );
  }
}
