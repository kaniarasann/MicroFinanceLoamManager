import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/charts/score_gauge.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../application/reliability_providers.dart';
import '../reliability_visuals.dart';
import 'reliability_explainer.dart';

/// Create-loan reliability summary (D-3, D-4, G-2; Stitch P4d): the
/// compact gauge, the band, the counts, "How is this calculated?" and
/// "View details" ([onViewDetails], the borrower profile's card).
///
/// Advisory only: it never blocks or validates the form. While loading it
/// shows a thin progress line; when unavailable, a neutral note.
class ReliabilitySummaryCard extends ConsumerWidget {
  const ReliabilitySummaryCard({
    required this.borrowerId,
    required this.onViewDetails,
    this.borrowerName,
    super.key,
  });

  final String borrowerId;
  final String? borrowerName;
  final VoidCallback onViewDetails;

  /// Narrower than this (a phone), the gauge sits centred above the
  /// details; wider, beside them.
  static const double _sideBySideMinWidth =
      AppSizes.gaugeDiameterCompact + AppSpacing.md + AppSizes.dialogMinWidth;

  /// A text link flush with the card's text: no side padding, still a
  /// 48 dp tap target (the theme's minimum size).
  static final ButtonStyle _inlineLink = TextButton.styleFrom(
    padding: EdgeInsets.zero,
    alignment: AlignmentDirectional.centerStart,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(borrowerReliabilityProvider(borrowerId)).value;
    final s = r?.score;
    final viewDetails = TextButton(
      key: const ValueKey<String>('reliability_view_details'),
      style: _inlineLink,
      onPressed: onViewDetails,
      child: const Text('${ReliabilityCopy.viewDetails} →'),
    );
    final Widget body;
    if (r == null) {
      body = const LinearProgressIndicator(
        key: ValueKey<String>('reliability_summary_loading'),
      );
    } else if (s == null) {
      body = Column(
        key: const ValueKey<String>('reliability_unavailable'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const StatusPill(
            label: ReliabilityCopy.unavailable,
            kind: StatusKind.neutral,
            icon: Icons.help_outline,
          ),
          Align(alignment: Alignment.centerLeft, child: viewDetails),
        ],
      );
    } else {
      final gauge = ScoreGauge(
        percent: s.percent,
        label: ReliabilityCopy.bandLabel(s.band),
        icon: ReliabilityCopy.bandIcon(s.band),
        kind: ReliabilityCopy.bandKind(s.band),
        semanticsLabel: ReliabilityCopy.semantics(s),
        compact: true,
      );
      final details = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          StatusPill(
            label: ReliabilityCopy.bandLabel(s.band),
            kind: ReliabilityCopy.bandKind(s.band),
            icon: ReliabilityCopy.bandIcon(s.band),
            maxLines: 2,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            ReliabilityCopy.countsLine(s, sep: ' · '),
            key: const ValueKey<String>('reliability_summary_counts'),
            style: AppTextStyles.bodyMdTabular,
          ),
          Text(
            s.percent == null
                ? ReliabilityCopy.needsDues
                : 'Last 12 months · this company',
            style: AppTextStyles.bodySm,
          ),
          // Both links on one line; they wrap only when it is too narrow
          // (a small phone at 1.3x text).
          Wrap(
            spacing: AppSpacing.lg,
            children: <Widget>[
              TextButton(
                key: const ValueKey<String>('reliability_how'),
                style: _inlineLink,
                onPressed: () => unawaited(
                  showReliabilityExplainer(
                    context,
                    reliability: r,
                    borrowerName: borrowerName,
                  ),
                ),
                child: const Text(ReliabilityCopy.howCalculated),
              ),
              viewDetails,
            ],
          ),
        ],
      );
      // Beside the details when there is room, else centred above them;
      // the details always get the full remaining width.
      body = LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          if (box.maxWidth >= _sideBySideMinWidth) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                gauge,
                const SizedBox(width: AppSpacing.md),
                Expanded(child: details),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(child: gauge),
              const SizedBox(height: AppSpacing.sm),
              details,
            ],
          );
        },
      );
    }
    return AppCard(
      key: const ValueKey<String>('reliability_summary_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(ReliabilityCopy.title, style: AppTextStyles.titleMd),
          const SizedBox(height: AppSpacing.sm),
          body,
          const Divider(),
          const Row(
            children: <Widget>[
              Icon(
                Icons.info_outline,
                size: AppSizes.iconSm,
                color: AppColors.textSecondary,
              ),
              SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Advisory only. It never blocks a loan.',
                  style: AppTextStyles.bodySm,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
