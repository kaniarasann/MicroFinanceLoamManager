import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/ledger/financial_year.dart';

/// The FY picker pill ("FY 2026-27 ▾"): every FY from the Vault start's to
/// today's (F-5, F-7). With a single year it is a plain label.
class VaultFySwitcher extends StatelessWidget {
  const VaultFySwitcher({
    required this.years,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<FinancialYear> years;
  final FinancialYear selected;
  final ValueChanged<FinancialYear> onChanged;

  @override
  Widget build(BuildContext context) {
    final many = years.length > 1;
    final pill = DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.primarySubtle,
        borderRadius: AppRadii.fullAll,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
        child: Padding(
          padding: AppInsets.pill,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                selected.label,
                key: const ValueKey<String>('vault_fy_label'),
                style: AppTextStyles.labelMdStrongTabular.copyWith(
                  color: AppColors.primary,
                ),
              ),
              if (many) ...<Widget>[
                const SizedBox(width: AppSpacing.xs),
                const Icon(
                  Icons.expand_more,
                  size: AppSizes.iconSm,
                  color: AppColors.primary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!many) {
      return Semantics(label: 'Financial year ${selected.label}', child: pill);
    }
    return PopupMenuButton<FinancialYear>(
      key: const ValueKey<String>('vault_fy_switcher'),
      tooltip: 'Financial year',
      initialValue: selected,
      onSelected: onChanged,
      itemBuilder: (BuildContext context) => <PopupMenuEntry<FinancialYear>>[
        for (final fy in years.reversed)
          PopupMenuItem<FinancialYear>(
            key: ValueKey<String>('vault_fy_${fy.startYear}'),
            value: fy,
            child: Text(fy.label, style: AppTextStyles.bodyLgTabular),
          ),
      ],
      child: pill,
    );
  }
}
