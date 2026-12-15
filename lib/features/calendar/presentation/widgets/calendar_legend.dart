import 'package:flutter/material.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/ledger/ledger.dart';

/// Month legend: Collected / Pending / Overdue (and Promised when an open
/// promise covers overdue money this month), each a labelled tinted
/// chip with its dot colour and the month's total (full ₹ form).
class CalendarLegend extends StatelessWidget {
  const CalendarLegend({required this.totals, super.key});

  final CalendarTotals totals;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      key: const ValueKey<String>('calendar_legend'),
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: <Widget>[
        _Chip(
          key: const ValueKey<String>('legend_collected'),
          label: 'Collected',
          amount: totals.settled,
          color: AppColors.collected,
          tint: AppColors.collectedTint,
        ),
        _Chip(
          key: const ValueKey<String>('legend_pending'),
          label: 'Pending',
          amount: totals.pending,
          color: AppColors.upcoming,
          tint: AppColors.upcomingTint,
        ),
        _Chip(
          key: const ValueKey<String>('legend_overdue'),
          label: 'Overdue',
          amount: totals.overdue,
          color: AppColors.overdue,
          tint: AppColors.overdueTint,
        ),
        if (totals.promised.isPositive)
          _Chip(
            key: const ValueKey<String>('legend_promised'),
            label: 'Promised',
            amount: totals.promised,
            color: AppColors.upcoming,
            tint: AppColors.upcomingTint,
            ring: true,
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.amount,
    required this.color,
    required this.tint,
    this.ring = false,
    super.key,
  });

  final String label;
  final Money amount;
  final Color color;
  final Color tint;

  /// A ring instead of a filled dot (the month grid's promised marker).
  final bool ring;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.pillHeight),
      child: DecoratedBox(
        decoration: BoxDecoration(color: tint, borderRadius: AppRadii.fullAll),
        child: Padding(
          padding: AppInsets.pill,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: AppSizes.statusDot,
                height: AppSizes.statusDot,
                decoration: BoxDecoration(
                  color: ring ? null : color,
                  border: ring ? Border.all(color: color) : null,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: AppSpacing.xs + AppSpacing.xxs),
              Text(
                '$label ',
                style: AppTextStyles.labelMdStrong.copyWith(color: color),
              ),
              Flexible(
                child: MoneyText(
                  amount,
                  style: AppTextStyles.labelMdStrong,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
