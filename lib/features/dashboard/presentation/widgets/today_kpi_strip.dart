import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../application/dashboard_filters.dart';
import '../due_row_status.dart';
import 'due_today_promises_list.dart';
import 'promises_card.dart' show promiseCount;

/// Today's work as four tappable tiles (both roles): Due today, Collected
/// today, Overdue ([PortfolioMetrics.totalOverdue], which is
/// `PromiseView.effectiveOverdue`) and Promised today. [columns] is 2
/// (2×2: compact and large text) or 4 (one row).
///
/// The figures are the ones the old Today due card, Total overdue KPI and
/// Promises card showed, from the same [PortfolioMetrics] and
/// [PromiseDashboardStats].
class TodayKpiStrip extends StatelessWidget {
  const TodayKpiStrip({
    required this.metrics,
    required this.promises,
    required this.columns,
    required this.onDueToday,
    required this.onCollectedToday,
    required this.onOverdue,
    required this.onOpenLoan,
    super.key,
  });

  final PortfolioMetrics metrics;

  /// Null until the promises listener has delivered (the tile shows ₹0).
  final PromiseDashboardStats? promises;
  final int columns;

  /// Scrolls to the due list.
  final VoidCallback onDueToday;

  /// Shows the due list filtered to Collected.
  final VoidCallback onCollectedToday;

  /// Opens the Overdue tracker.
  final VoidCallback onOverdue;

  /// Opens a loan (contract id): one promise due today.
  final ValueChanged<String> onOpenLoan;

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    final t = m.todayDue;
    final dueLoans = t.items.map((TodayDueItem i) => i.contractId).toSet();
    final n = dueLoans.length;
    final collected = t.collectedCount;
    final overdueLoans = m.overdueLoanCount;
    final p = promises;
    final promisedCount = p?.dueTodayCount ?? 0;

    void openPromises() {
      final items = p?.dueToday ?? const <DueTodayPromise>[];
      if (items.isEmpty) return;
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

    final tiles = <Widget>[
      _TodayTile(
        key: const ValueKey<String>('kpi_due_today'),
        label: 'Due today',
        value: t.amountDue,
        caption: n == 0
            ? 'Nothing due today'
            : (n == 1 ? '1 loan due' : '$n loans due'),
        onTap: onDueToday,
      ),
      _TodayTile(
        key: const ValueKey<String>('kpi_collected_today'),
        label: 'Collected today',
        value: t.received,
        kind: StatusKind.collected,
        icon: Icons.check_circle_outline,
        caption: t.amountDue.isPositive
            ? '$collected collected · ${wholePercent(t.progressBps)} of due'
            // Nothing due today: the count of paid dues is always 0, so it
            // would contradict a non-zero amount received off-schedule.
            : (t.received.isPositive
                  ? 'Nothing was due today'
                  : 'Nothing collected yet'),
        captionKey: const ValueKey<String>('today_received'),
        onTap: onCollectedToday,
      ),
      _TodayTile(
        key: const ValueKey<String>('kpi_overdue'),
        label: 'Overdue',
        value: m.totalOverdue,
        kind: m.totalOverdue.isPositive ? StatusKind.overdue : null,
        icon: Icons.error_outline,
        tinted: m.totalOverdue.isPositive,
        caption: overdueLoans == 0
            ? 'Nothing overdue'
            : '${overdueLoans == 1 ? '1 loan' : '$overdueLoans loans'} · '
                  'highest ${daysLate(m.maxDaysOverdue)}',
        onTap: onOverdue,
      ),
      _TodayTile(
        key: const ValueKey<String>('kpi_promised_today'),
        label: 'Promised today',
        value: p?.dueTodayAmount ?? Money.zero,
        kind: promisedCount > 0 ? StatusKind.upcoming : null,
        icon: Icons.handshake_outlined,
        caption: promisedCount > 0 ? promiseCount(promisedCount) : 'None',
        onTap: promisedCount > 0 ? openPromises : null,
      ),
    ];
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += columns) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: AppSpacing.md));
      final cells = <Widget>[];
      for (var j = i; j < i + columns && j < tiles.length; j++) {
        if (cells.isNotEmpty) cells.add(const SizedBox(width: AppSpacing.md));
        cells.add(Expanded(child: tiles[j]));
      }
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: cells,
          ),
        ),
      );
    }
    return Column(
      key: const ValueKey<String>('today_kpi_strip'),
      mainAxisSize: MainAxisSize.min,
      children: rows,
    );
  }
}

/// One Today tile: a label (with the status icon or dot), the tabular
/// amount and a caption. Status colour always comes with the label and an
/// icon; the Overdue tile is terracotta-tinted while something is overdue.
class _TodayTile extends StatelessWidget {
  const _TodayTile({
    required this.label,
    required this.value,
    required this.caption,
    this.kind,
    this.icon,
    this.tinted = false,
    this.captionKey,
    this.onTap,
    super.key,
  });

  final String label;
  final Money value;
  final String caption;
  final StatusKind? kind;
  final IconData? icon;
  final bool tinted;
  final Key? captionKey;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = kind?.foreground ?? AppColors.textSecondary;
    final valueColor = kind?.foreground ?? AppColors.textPrimary;
    final content = Padding(
      padding: AppInsets.cardCompact,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (icon != null) ...<Widget>[
                Icon(icon, size: AppSizes.iconSm, color: fg),
                const SizedBox(width: AppSpacing.xs),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelMd.copyWith(
                    color: kind == null ? AppColors.textSecondary : fg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: MoneyText(
              value,
              style: AppTextStyles.headlineLgTabular,
              color: valueColor,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            caption,
            key: captionKey,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodySmTabular,
          ),
        ],
      ),
    );
    return Semantics(
      button: onTap != null,
      label: '$label ${formatInr(value)}, $caption',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
        child: Material(
          color: tinted ? AppColors.overdueTint : AppColors.surface,
          shape: RoundedRectangleBorder(
            side: BorderSide(
              color: tinted ? AppColors.overdueBorder : AppColors.border,
            ),
            borderRadius: AppRadii.lgAll,
          ),
          clipBehavior: Clip.antiAlias,
          child: onTap == null
              ? content
              : InkWell(
                  onTap: onTap,
                  highlightColor: AppColors.pressed,
                  splashColor: AppColors.track,
                  child: content,
                ),
        ),
      ),
    );
  }
}
