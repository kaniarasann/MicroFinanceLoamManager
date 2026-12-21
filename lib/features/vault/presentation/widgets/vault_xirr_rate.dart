import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/ledger/xirr.dart';
import '../../application/vault_xirr_providers.dart';

/// One XIRR figure: "14.1%" (one decimal, tabular figures) or, with no
/// rate (no outflow or no inflow, or no convergence), "Not enough data"
/// with an info icon. Never 0% and never an error (G-5).
class VaultXirrRate extends StatelessWidget {
  const VaultXirrRate({required this.result, this.style, super.key});

  final XirrResult result;

  /// The rate's style (tabular). Defaults to `headlineLgTabular`.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = formatXirrRate(result);
    if (text == null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(
            Icons.info_outline,
            size: AppSizes.iconSm,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              'Not enough data',
              style: AppTextStyles.bodyMd.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      );
    }
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        text,
        maxLines: 1,
        style: (style ?? AppTextStyles.headlineLgTabular).copyWith(
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}
