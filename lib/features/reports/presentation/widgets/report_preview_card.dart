import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/reports/report_model.dart';
import '../../../contracts/application/loan_label.dart';
import '../../data/report_format.dart';

/// "Preview": the report's headline figures before export, from the same
/// [ReportModel] (and the same [reportHeadlines]) as the PDF and Excel
/// files. Collections by mode are labelled rows, never a stacked bar; each
/// cancelled loan is its own row with its reason.
class ReportPreviewCard extends StatelessWidget {
  const ReportPreviewCard({required this.model, super.key});

  final ReportModel model;

  @override
  Widget build(BuildContext context) {
    final h = reportHeadlines(model);
    final interest = interestSplitLines(model);
    return AppCard(
      key: const ValueKey<String>('report_preview'),
      padding: AppCardPadding.spacious,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              'Preview',
              style: AppTextStyles.headlineSm.copyWith(
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: StatusPill(label: model.range.label, kind: StatusKind.info),
          ),
          const SizedBox(height: AppSpacing.md),
          _Tile(index: 0, headline: h[0]),
          _Tile(index: 1, headline: h[1]),
          _Tile(
            index: 2,
            headline: h[2],
            extra: _ModeRows(model: model),
          ),
          if (interest.isNotEmpty) _InterestRows(lines: interest),
          _Tile(index: 3, headline: h[3]),
          _Tile(index: 4, headline: h[4]),
          _Tile(index: 5, headline: h[5]),
          for (final c in model.cancelled) _CancelledRow(row: c),
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.sync_alt,
                size: AppSizes.iconSm,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Reversed payments are subtracted from collections. '
                  'Cancelled loans are left out of every total.',
                  style: AppTextStyles.bodySm.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.index, required this.headline, this.extra});

  final int index;
  final ReportHeadline headline;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final color = switch (headline.tone) {
      HeadlineTone.neutral => AppColors.primary,
      HeadlineTone.collected => AppColors.collected,
      HeadlineTone.cancelled => AppColors.overdue,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.primarySubtle,
          borderRadius: AppRadii.lgAll,
        ),
        child: Padding(
          padding: AppInsets.cardCompact,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                headline.label,
                style: AppTextStyles.labelMd.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  headline.value,
                  key: ValueKey<String>('report_headline_$index'),
                  style: AppTextStyles.headlineLgTabular.copyWith(color: color),
                ),
              ),
              Text(
                headline.caption,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodySmTabular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              if (extra != null) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                extra!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Collections by mode as labelled rows (never a stacked bar).
class _ModeRows extends StatelessWidget {
  const _ModeRows({required this.model});

  final ReportModel model;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.mdAll,
      ),
      child: Padding(
        padding: AppInsets.cardCompact,
        child: Column(
          children: <Widget>[
            for (final t in model.collectionsByMode)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
                child: Row(
                  key: ValueKey<String>('report_mode_${t.label}'),
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '${t.label} · ${t.paymentCount}',
                        style: AppTextStyles.bodyMdTabular,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    // Never cut an amount: shrink it on narrow phones at
                    // large text scales instead.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: MoneyText(
                          t.net,
                          style: AppTextStyles.currencyItem,
                        ),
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

/// Interest loans only (Sprint 11d): the replay's split as labelled rows.
class _InterestRows extends StatelessWidget {
  const _InterestRows({required this.lines});

  final List<InterestSplitLine> lines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: DecoratedBox(
        key: const ValueKey<String>('report_interest_split'),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.border),
          borderRadius: AppRadii.lgAll,
        ),
        child: Padding(
          padding: AppInsets.cardCompact,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Interest loans',
                style: AppTextStyles.labelMd.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
                  child: Row(
                    key: ValueKey<String>('report_interest_${l.label}'),
                    children: <Widget>[
                      Expanded(
                        child: Text(l.label, style: AppTextStyles.bodyMd),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: MoneyText(
                            l.amount,
                            style: AppTextStyles.currencyItem,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CancelledRow extends StatelessWidget {
  const _CancelledRow({required this.row});

  final CancelledRow row;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.overdueTint,
          border: Border.all(color: AppColors.overdueBorder),
          borderRadius: AppRadii.lgAll,
        ),
        child: Padding(
          padding: AppInsets.cardCompact,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.cancel_outlined,
                color: AppColors.overdue,
                size: AppSizes.iconMd,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Cancelled · ${loanLabel(row.loanNo)} · '
                      '${row.borrowerName}',
                      style: AppTextStyles.titleMdTabular,
                    ),
                    Text(
                      row.reason,
                      style: AppTextStyles.bodyMd.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      'By ${row.cancelledBy} · ${formatCivilDate(row.date)}'
                      '${row.onboarded ? ' · Onboarded loan' : ''}',
                      style: AppTextStyles.bodySmTabular.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
