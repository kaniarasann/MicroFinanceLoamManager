import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/share_bar.dart';
import '../../../../domain/ledger/ledger.dart';
import 'due_today_promises_list.dart';

/// Dashboard "Promises" card (G-4, Stitch P5), for owners and collectors:
///
/// - "Due today · N promises · ₹X": a 48dp row. One promise opens its loan
///   ([onOpenLoan]); several open the "Promises due today" list
///   ([DueTodayPromisesList], a bottom sheet on compact, a dialog on
///   expanded), whose rows open their loan;
/// - "This month": Kept and Broken as two separately labelled rows, each
///   with its icon, count, % and its own track (never a stacked bar:
///   sage and terracotta stay apart and labelled);
/// - promised vs collected: a neutral `chartDue` bar for the amount
///   promised with the sage collected bar inside it, both direct-labelled
///   with tabular ₹ amounts;
/// - one semantics summary for the month figures, and "No promises this
///   month" when there is nothing to show.
class PromisesCard extends StatelessWidget {
  const PromisesCard({
    required this.stats,
    required this.onOpenLoan,
    super.key,
  });

  final PromiseDashboardStats stats;

  /// Opens a loan detail (contract id).
  final ValueChanged<String> onOpenLoan;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    return AppCard(
      key: const ValueKey<String>('promises_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: const Text('Promises', style: AppTextStyles.headlineSm),
          ),
          if (s.isEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Row(
              key: const ValueKey<String>('promises_empty'),
              children: <Widget>[
                const Icon(
                  Icons.handshake_outlined,
                  size: AppSizes.iconSm,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'No promises this month',
                    style: AppTextStyles.bodyMd.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ] else ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            _DueTodayRow(stats: s, onOpenLoan: onOpenLoan),
            const Divider(height: AppSpacing.md),
            Semantics(
              key: const ValueKey<String>('promises_month_semantics'),
              container: true,
              label: promisesMonthSummary(s),
              child: ExcludeSemantics(child: _MonthSection(stats: s)),
            ),
          ],
        ],
      ),
    );
  }
}

/// "1 promise" / "3 promises".
String promiseCount(int n) => n == 1 ? '1 promise' : '$n promises';

/// The screen-reader summary of the month figures (also the bar's
/// tooltip text for its last sentence).
String promisesMonthSummary(PromiseDashboardStats s) {
  if (!s.hasMonthActivity) return 'This month: no promises.';
  final parts = <String>[
    'This month: kept ${s.kept}'
        '${s.keptPercent == null ? '' : ', ${s.keptPercent}%'}',
    'broken ${s.broken}'
        '${s.brokenPercent == null ? '' : ', ${s.brokenPercent}%'}',
    if (s.withdrawn > 0) '${s.withdrawn} withdrawn',
  ];
  return '${parts.join('; ')}. ${promisedVsCollectedText(s)}.';
}

/// "Collected ₹31,500 of ₹42,000 promised".
String promisedVsCollectedText(PromiseDashboardStats s) =>
    'Collected ${formatInr(s.collectedThisMonth)} of '
    '${formatInr(s.promisedThisMonth)} promised';

class _DueTodayRow extends StatelessWidget {
  const _DueTodayRow({required this.stats, required this.onOpenLoan});

  final PromiseDashboardStats stats;
  final ValueChanged<String> onOpenLoan;

  @override
  Widget build(BuildContext context) {
    final n = stats.dueTodayCount;
    final has = n > 0;
    final detail = has
        ? '${promiseCount(n)} · ${formatInr(stats.dueTodayAmount)}'
        : 'None';
    void open() {
      final items = stats.dueToday;
      if (items.length == 1) {
        onOpenLoan(items.first.contractId);
        return;
      }
      unawaited(
        showAdaptiveSheet<void>(
          context,
          (BuildContext sheet) => DueTodayPromisesList(
            items: items,
            onOpen: (String id) {
              Navigator.of(sheet).pop();
              onOpenLoan(id);
            },
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      button: has,
      onTap: has ? open : null,
      label: has
          ? 'Due today: ${promiseCount(n)}, ${formatInr(stats.dueTodayAmount)}'
          : 'No promises due today',
      excludeSemantics: true,
      child: InkWell(
        key: const ValueKey<String>('promises_due_today'),
        onTap: has ? open : null,
        borderRadius: AppRadii.baseAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.handshake_outlined,
                size: AppSizes.iconSm,
                color: has ? AppColors.upcoming : AppColors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.sm),
              const Text('Due today', style: AppTextStyles.titleMd),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  detail,
                  key: const ValueKey<String>('promises_due_today_detail'),
                  style: AppTextStyles.bodyMdTabular.copyWith(
                    color: has
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (has) ...<Widget>[
                const SizedBox(width: AppSpacing.xs),
                const Icon(Icons.chevron_right, color: AppColors.textSecondary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MonthSection extends StatelessWidget {
  const _MonthSection({required this.stats});

  final PromiseDashboardStats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    const gap = SizedBox(height: AppSpacing.md);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Text('This month', style: AppTextStyles.titleMd),
        const SizedBox(height: AppSpacing.sm),
        if (!s.hasMonthActivity)
          Text(
            'No promises this month',
            key: const ValueKey<String>('promises_month_empty'),
            style: AppTextStyles.bodyMd.copyWith(
              color: AppColors.textSecondary,
            ),
          )
        else ...<Widget>[
          _OutcomeRow(
            key: const ValueKey<String>('promises_kept'),
            label: 'Kept',
            icon: Icons.check_circle_outline,
            color: AppColors.collected,
            count: s.kept,
            percent: s.keptPercent,
          ),
          gap,
          _OutcomeRow(
            key: const ValueKey<String>('promises_broken'),
            label: 'Broken',
            icon: Icons.link_off,
            color: AppColors.overdue,
            count: s.broken,
            percent: s.brokenPercent,
          ),
          if (s.withdrawn > 0) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${s.withdrawn} withdrawn, not counted in the %',
              key: const ValueKey<String>('promises_withdrawn'),
              style: AppTextStyles.bodySmTabular,
            ),
          ],
          gap,
          _PromisedVsCollected(stats: s),
        ],
      ],
    );
  }
}

class _OutcomeRow extends StatelessWidget {
  const _OutcomeRow({
    required this.label,
    required this.icon,
    required this.color,
    required this.count,
    required this.percent,
    super.key,
  });

  final String label;
  final IconData icon;
  final Color color;
  final int count;
  final int? percent;

  @override
  Widget build(BuildContext context) {
    final pct = percent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Icon(icon, size: AppSizes.iconSm, color: color),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(label, style: AppTextStyles.bodyMd)),
            const SizedBox(width: AppSpacing.sm),
            Text(
              pct == null ? '$count' : '$count · $pct%',
              style: AppTextStyles.labelMdStrongTabular,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs + AppSpacing.xxs),
        ShareBar(bps: (pct ?? 0) * 100, color: color),
      ],
    );
  }
}

class _PromisedVsCollected extends StatelessWidget {
  const _PromisedVsCollected({required this.stats});

  final PromiseDashboardStats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    return Column(
      key: const ValueKey<String>('promises_bar'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Text('Promised vs collected', style: AppTextStyles.bodyMd),
        const SizedBox(height: AppSpacing.xs),
        Tooltip(
          message: promisedVsCollectedText(s),
          triggerMode: TooltipTriggerMode.tap,
          child: ConstrainedBox(
            // A 48dp tap target around the thin bar.
            constraints: const BoxConstraints(
              minHeight: AppSizes.minTouchTarget,
            ),
            child: Center(child: _DueCollectedBar(bps: s.collectedBps)),
          ),
        ),
        Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          children: <Widget>[
            _Legend(
              key: const ValueKey<String>('promises_collected'),
              color: AppColors.collected,
              label: 'Collected',
              amount: s.collectedThisMonth,
            ),
            _Legend(
              key: const ValueKey<String>('promises_promised'),
              color: AppColors.chartDue,
              label: 'Promised',
              amount: s.promisedThisMonth,
            ),
          ],
        ),
      ],
    );
  }
}

/// The neutral promised bar with the sage collected bar inside it.
class _DueCollectedBar extends StatelessWidget {
  const _DueCollectedBar({required this.bps});

  final int bps;

  @override
  Widget build(BuildContext context) {
    final clamped = bps.clamp(0, 10000);
    return ClipRRect(
      borderRadius: AppRadii.fullAll,
      child: SizedBox(
        height: AppSizes.promiseBarHeight,
        child: DecoratedBox(
          decoration: const BoxDecoration(color: AppColors.chartDue),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              key: const ValueKey<String>('promises_collected_fill'),
              widthFactor: clamped / 10000,
              child: Container(
                height: AppSizes.promiseBarInnerHeight,
                decoration: const BoxDecoration(
                  color: AppColors.collected,
                  borderRadius: AppRadii.fullAll,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.color,
    required this.label,
    required this.amount,
    super.key,
  });

  final Color color;
  final String label;
  final Money amount;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: AppSizes.legendSwatch,
          height: AppSizes.legendSwatch,
          decoration: BoxDecoration(color: color, borderRadius: AppRadii.smAll),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text('$label ', style: AppTextStyles.bodySm),
        MoneyText(amount, style: AppTextStyles.labelMdStrongTabular),
      ],
    );
  }
}
