import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../application/reliability_providers.dart';
import '../reliability_visuals.dart';

/// Opens the "How is this calculated?" explainer (bottom sheet on
/// compact, dialog otherwise).
Future<void> showReliabilityExplainer(
  BuildContext context, {
  required BorrowerReliability reliability,
  String? borrowerName,
}) => showAdaptiveSheet<void>(
  context,
  (BuildContext c) => ReliabilityExplainer(
    reliability: reliability,
    borrowerName: borrowerName,
  ),
);

/// The score breakdown (D-3, Stitch P4b): the counts with their weights,
/// dues counted, the formula with the actual numbers, the broken-promise
/// penalty, the score and band, the band table, the window dates and the
/// advisory note.
class ReliabilityExplainer extends StatelessWidget {
  const ReliabilityExplainer({
    required this.reliability,
    this.borrowerName,
    super.key,
  });

  final BorrowerReliability reliability;
  final String? borrowerName;

  @override
  Widget build(BuildContext context) {
    final s = reliability.score;
    final window = ReliabilityCopy.window(
      reliability.windowStart,
      reliability.today,
    );
    final name = borrowerName;
    return Column(
      key: const ValueKey<String>('reliability_explainer'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Text(
          ReliabilityCopy.howCalculated,
          style: AppTextStyles.headlineLg,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${name == null ? '' : '$name · '}Last 12 months · this company only',
          style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
        ),
        Text(
          window,
          key: const ValueKey<String>('reliability_window'),
          style: AppTextStyles.bodyMdTabular.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (s == null)
          const _Box(
            children: <Widget>[
              Text(
                ReliabilityCopy.unavailableBody,
                style: AppTextStyles.bodyMd,
              ),
            ],
          )
        else
          _Breakdown(score: s),
        const SizedBox(height: AppSpacing.md),
        const _Box(
          children: <Widget>[
            _BandRow(band: ReliabilityBand.reliable, range: '≥ 90%'),
            _BandRow(band: ReliabilityBand.fair, range: '70–89%'),
            _BandRow(band: ReliabilityBand.risky, range: '< 70%'),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        const DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.primarySubtle,
            borderRadius: AppRadii.mdAll,
          ),
          child: Padding(
            padding: AppInsets.cardCompact,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  Icons.info_outline,
                  size: AppSizes.iconSm,
                  color: AppColors.primary,
                ),
                SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    '${ReliabilityCopy.rules} Fewer than '
                    '$reliabilityMinDues dues: shown as New borrower. '
                    '${ReliabilityCopy.advisory}',
                    key: ValueKey<String>('reliability_advisory'),
                    style: AppTextStyles.bodyMd,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        SizedBox(
          height: AppSizes.buttonHeight,
          child: FilledButton(
            key: const ValueKey<String>('reliability_explainer_close'),
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Got it'),
          ),
        ),
      ],
    );
  }
}

class _Breakdown extends StatelessWidget {
  const _Breakdown({required this.score});

  final ReliabilityScore score;

  @override
  Widget build(BuildContext context) {
    final s = score;
    final formula = ReliabilityCopy.formula(s);
    final penalty = reliabilityBrokenPenalty * s.brokenPromises;
    final percent = s.percent;
    return _Box(
      children: <Widget>[
        _CountRow(
          key: const ValueKey<String>('explainer_on_time'),
          icon: Icons.check_circle_outline,
          kind: StatusKind.collected,
          label: 'On time (paid in full by the due date)',
          value: '${s.onTime} × 1 = ${s.onTime}',
        ),
        _CountRow(
          key: const ValueKey<String>('explainer_late'),
          icon: Icons.schedule,
          kind: StatusKind.upcoming,
          label: 'Late 1–7 days',
          value: '${s.late} × 0.5 = ${ReliabilityCopy.halves(s.late)}',
        ),
        _CountRow(
          key: const ValueKey<String>('explainer_missed'),
          icon: Icons.cancel_outlined,
          kind: StatusKind.overdue,
          label: 'Missed or later than 7 days',
          value: '${s.missed} × 0 = 0',
        ),
        const Divider(),
        _CountRow(
          key: const ValueKey<String>('explainer_dues'),
          label: 'Dues counted',
          value: '${s.duesCounted}',
        ),
        _CountRow(
          key: const ValueKey<String>('explainer_broken'),
          icon: Icons.link_off,
          kind: StatusKind.overdue,
          label: 'Broken promises',
          value:
              '${s.brokenPromises} × −$reliabilityBrokenPenalty = '
              '${penalty == 0 ? '0' : '−$penalty'} points',
        ),
        const Divider(),
        if (formula != null)
          Padding(
            padding: AppInsets.listRow,
            child: Text(
              formula,
              key: const ValueKey<String>('explainer_formula'),
              style: AppTextStyles.bodyLgTabular,
            ),
          ),
        Padding(
          padding: AppInsets.listRow,
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              const Text('Score', style: AppTextStyles.titleMd),
              if (percent != null)
                Text(
                  '$percent%',
                  key: const ValueKey<String>('explainer_score'),
                  style: AppTextStyles.headlineSmTabular.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              StatusPill(
                label: ReliabilityCopy.bandLabel(s.band),
                kind: ReliabilityCopy.bandKind(s.band),
                icon: ReliabilityCopy.bandIcon(s.band),
                maxLines: 2,
              ),
            ],
          ),
        ),
        if (percent == null)
          Text(
            ReliabilityCopy.needsDues,
            style: AppTextStyles.bodyMd.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
      ],
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surface,
      border: Border.all(color: AppColors.border),
      borderRadius: AppRadii.lgAll,
    ),
    child: Padding(
      padding: AppInsets.cardCompact,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.label,
    required this.value,
    this.icon,
    this.kind,
    super.key,
  });

  final String label;
  final String value;
  final IconData? icon;
  final StatusKind? kind;

  @override
  Widget build(BuildContext context) {
    final glyph = icon;
    return Padding(
      padding: AppInsets.listRow,
      child: Row(
        children: <Widget>[
          if (glyph != null) ...<Widget>[
            Icon(glyph, size: AppSizes.iconSm, color: kind?.foreground),
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(flex: 3, child: Text(label, style: AppTextStyles.bodyMd)),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            flex: 2,
            child: Text(
              value,
              key: const ValueKey<String>('explainer_value'),
              textAlign: TextAlign.end,
              style: AppTextStyles.labelLgTabular,
            ),
          ),
        ],
      ),
    );
  }
}

class _BandRow extends StatelessWidget {
  const _BandRow({required this.band, required this.range});

  final ReliabilityBand band;
  final String range;

  @override
  Widget build(BuildContext context) => _CountRow(
    icon: ReliabilityCopy.bandIcon(band),
    kind: ReliabilityCopy.bandKind(band),
    label: ReliabilityCopy.bandLabel(band),
    value: range,
  );
}
