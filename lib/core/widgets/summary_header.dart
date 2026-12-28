import 'package:flutter/material.dart';

import '../money/money.dart';
import '../theme/app_theme.dart';
import 'app_card.dart';
import 'money_text.dart';
import 'status_pill.dart';

/// One labelled figure of a [SummaryHeader]: an amount ([money]) or a
/// pre-formatted value ([text], e.g. a count, date or rate), always
/// rendered with tabular figures.
class SummaryStat {
  const SummaryStat({required this.label, this.money, this.text, this.kind})
    : assert(
        (money == null) != (text == null),
        'Give exactly one of money or text',
      );

  final String label;
  final Money? money;
  final String? text;

  /// Colours the value (e.g. overdue). Null = textPrimary. Pair it with a
  /// label that says the status: colour is never the only signal.
  final StatusKind? kind;
}

/// Detail-screen header card (padding 24): title, subtitle, an optional
/// hero amount in `currencyDisplay`, up to three labelled [stats] and an
/// optional row of [pills]. Every row wraps, so it fits a 360dp phone at
/// 1.3x text without overflow.
class SummaryHeader extends StatelessWidget {
  const SummaryHeader({
    required this.title,
    this.subtitle,
    this.heroAmount,
    this.heroLabel,
    this.heroKind,
    this.stats = const <SummaryStat>[],
    this.pills = const <StatusPill>[],
    this.footer = const <Widget>[],
    super.key,
  });

  /// Extra rows under the pills (e.g. a progress bar or a status line),
  /// stacked full width. Callers keep them tabular and wrapping.
  final List<Widget> footer;

  final String title;

  /// Metadata line (may hold a phone or date, so it is tabular).
  final String? subtitle;

  final Money? heroAmount;

  /// Caption above the hero amount (e.g. "Outstanding").
  final String? heroLabel;

  /// Colours the hero amount. Null = textPrimary.
  final StatusKind? heroKind;

  final List<SummaryStat> stats;
  final List<StatusPill> pills;

  @override
  Widget build(BuildContext context) {
    assert(stats.length <= 3, 'At most 3 stats');
    return AppCard(
      padding: AppCardPadding.spacious,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(title, style: AppTextStyles.headlineSm),
          ),
          if (subtitle != null) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            Text(
              subtitle!,
              style: AppTextStyles.bodyMdTabular.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (heroAmount != null) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            if (heroLabel != null)
              Text(
                heroLabel!,
                style: AppTextStyles.labelMd.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            // Scale a very large amount down rather than cut it.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: MoneyText(
                heroAmount!,
                style: AppTextStyles.currencyDisplay,
                color: heroKind?.foreground,
              ),
            ),
          ],
          if (stats.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.lg,
              runSpacing: AppSpacing.sm,
              children: <Widget>[for (final s in stats) _Stat(stat: s)],
            ),
          ],
          if (pills.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: pills,
            ),
          ],
          if (footer.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            ...footer,
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.stat});

  final SummaryStat stat;

  @override
  Widget build(BuildContext context) {
    final color = stat.kind?.foreground;
    final value = stat.money != null
        ? MoneyText(stat.money!, color: color)
        : Text(
            stat.text!,
            style: color == null
                ? AppTextStyles.titleMdTabular
                : AppTextStyles.titleMdTabular.copyWith(color: color),
          );
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            stat.label,
            style: AppTextStyles.labelMd.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          value,
        ],
      ),
    );
  }
}
