import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/charts/monthly_outcome_rows.dart';
import '../../../../core/widgets/charts/score_gauge.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../application/reliability_providers.dart';
import '../reliability_visuals.dart';
import 'reliability_explainer.dart';
import 'reliability_pill.dart';

/// Borrower profile "Reliability" card (D-2, D-3, G-2; Stitch P4): the
/// gauge with band, the band scale and caption, "How is this calculated?",
/// and the month-by-month rows (broken promises, on time, late, missed).
/// Owners and collectors. Advisory only: nothing here is written (D-4).
///
/// Collapsed by default to save space: the header row shows the title, the
/// score pill and a chevron; tapping it shows the gauge and the rows.
class ReliabilityCard extends ConsumerStatefulWidget {
  const ReliabilityCard({
    required this.borrowerId,
    this.borrowerName,
    this.initiallyExpanded = false,
    this.embedded = false,
    super.key,
  });

  final String borrowerId;
  final String? borrowerName;
  final bool initiallyExpanded;

  /// True renders no card of its own: a slim full-width row (title, score
  /// pill, chevron) for the bottom of another card (the profile header),
  /// with the details inset by `AppInsets.settingsRow` below it.
  final bool embedded;

  @override
  ConsumerState<ReliabilityCard> createState() => _ReliabilityCardState();
}

class _ReliabilityCardState extends ConsumerState<ReliabilityCard> {
  late bool _expanded = widget.initiallyExpanded;

  Widget _header() {
    final embedded = widget.embedded;
    final row = Row(
      children: <Widget>[
        Expanded(
          child: Text(
            ReliabilityCopy.title,
            style: embedded ? AppTextStyles.titleMd : AppTextStyles.headlineSm,
          ),
        ),
        // Collapsed only: open, the gauge carries the score.
        if (!_expanded) ReliabilityPill(borrowerId: widget.borrowerId),
        const SizedBox(width: AppSpacing.sm),
        Icon(
          _expanded
              ? Icons.expand_less
              : (embedded ? Icons.chevron_right : Icons.expand_more),
          color: AppColors.textSecondary,
          semanticLabel: _expanded ? 'Hide details' : 'Show details',
        ),
      ],
    );
    return Semantics(
      button: true,
      expanded: _expanded,
      child: InkWell(
        key: const ValueKey<String>('reliability_toggle'),
        borderRadius: embedded ? null : BorderRadius.circular(AppRadii.base),
        onTap: () => setState(() => _expanded = !_expanded),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: embedded ? AppSizes.slimRow : AppSizes.minTouchTarget,
          ),
          child: embedded
              ? Padding(padding: AppInsets.settingsRow, child: row)
              : row,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final borrowerId = widget.borrowerId;
    final borrowerName = widget.borrowerName;
    final async = ref.watch(borrowerReliabilityProvider(borrowerId));
    final r = async.value;
    final s = r?.score;
    final children = <Widget>[_header()];
    if (!_expanded) {
      // Collapsed: the pill in the header carries the score.
    } else if (r == null) {
      children.add(const SizedBox(height: AppSpacing.md));
      children.add(
        const Padding(
          padding: AppInsets.cardCompact,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else if (s == null) {
      children.add(const SizedBox(height: AppSpacing.md));
      children.add(
        const Column(
          key: ValueKey<String>('reliability_unavailable'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            StatusPill(
              label: ReliabilityCopy.unavailable,
              kind: StatusKind.neutral,
              icon: Icons.help_outline,
            ),
            SizedBox(height: AppSpacing.sm),
            Text(ReliabilityCopy.unavailableBody, style: AppTextStyles.bodyMd),
          ],
        ),
      );
    } else {
      children.addAll(<Widget>[
        const SizedBox(height: AppSpacing.md),
        Center(
          child: ScoreGauge(
            percent: s.percent,
            label: ReliabilityCopy.bandLabel(s.band),
            icon: ReliabilityCopy.bandIcon(s.band),
            kind: ReliabilityCopy.bandKind(s.band),
            semanticsLabel: ReliabilityCopy.semantics(s),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (s.percent == null)
          Text(
            ReliabilityCopy.needsDues,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMd.copyWith(
              color: AppColors.textSecondary,
            ),
          )
        else
          Text(
            'Risky < 70 · Fair 70–89 · Reliable ≥ 90',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmTabular,
          ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          ReliabilityCopy.caption(s),
          key: const ValueKey<String>('reliability_caption'),
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyMdTabular.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        if (r.partial) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          const Text(
            ReliabilityCopy.partialNote,
            key: ValueKey<String>('reliability_partial'),
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySm,
          ),
        ],
        const SizedBox(height: AppSpacing.sm),
        const Divider(),
        Center(
          child: TextButton.icon(
            key: const ValueKey<String>('reliability_how'),
            onPressed: () => unawaited(
              showReliabilityExplainer(
                context,
                reliability: r,
                borrowerName: borrowerName,
              ),
            ),
            icon: const Icon(Icons.help_outline),
            label: const Text(ReliabilityCopy.howCalculated),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        const Text(ReliabilityCopy.monthByMonth, style: AppTextStyles.titleMd),
        const SizedBox(height: AppSpacing.sm),
        MonthlyOutcomeRows(
          key: const ValueKey<String>('reliability_months'),
          monthInitials: <String>[
            for (final m in s.monthly) ReliabilityCopy.monthInitial(m),
          ],
          markers: OutcomeSeries(
            label: ReliabilityCopy.brokenPromises,
            values: <int>[for (final m in s.monthly) m.brokenPromises],
            kind: StatusKind.overdue,
          ),
          series: <OutcomeSeries>[
            OutcomeSeries(
              label: ReliabilityCopy.onTime,
              values: <int>[for (final m in s.monthly) m.onTime],
              kind: StatusKind.collected,
            ),
            OutcomeSeries(
              label: ReliabilityCopy.late,
              values: <int>[for (final m in s.monthly) m.late],
              kind: StatusKind.upcoming,
            ),
            OutcomeSeries(
              label: ReliabilityCopy.missed,
              values: <int>[for (final m in s.monthly) m.missed],
              kind: StatusKind.overdue,
            ),
          ],
          detailFor: (int i) => ReliabilityCopy.monthDetail(s.monthly[i]),
          semanticsLabel:
              'Month by month, last 12 months: '
              '${ReliabilityCopy.countsLine(s)}.',
          emptyMessage: ReliabilityCopy.noDues,
        ),
      ]);
    }
    if (widget.embedded) {
      return Column(
        key: const ValueKey<String>('reliability_card'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          children.first,
          if (children.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: children.sublist(1),
              ),
            ),
        ],
      );
    }
    return AppCard(
      key: const ValueKey<String>('reliability_card'),
      padding: AppCardPadding.spacious,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}
