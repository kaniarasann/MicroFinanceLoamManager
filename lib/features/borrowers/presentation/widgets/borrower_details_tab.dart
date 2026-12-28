import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/money.dart';
import '../../../../core/phone/indian_phone.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../application/reliability_providers.dart';
import '../reliability_visuals.dart';
import 'borrower_location_row.dart';
import 'reliability_explainer.dart';

/// The profile's Details tab: the Location card (Directions, Set / Update
/// location for every member), the contact rows (main number, the extra
/// numbers, locality, notes), the lifetime figures (Lifetime lent and
/// Collected) and "How is this calculated?" for the reliability score.
class BorrowerDetailsTab extends ConsumerWidget {
  const BorrowerDetailsTab({
    required this.borrower,
    required this.summary,
    super.key,
  });

  final Borrower borrower;

  /// Null while the loan figures load (the figures card is then hidden).
  final BorrowerSummary? summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final others = borrower.otherPhones ?? const <BorrowerPhone>[];
    final locality = borrower.locality?.trim() ?? '';
    final notes = borrower.notes?.trim() ?? '';
    final reliability = ref
        .watch(borrowerReliabilityProvider(borrower.id))
        .value;
    final summary = this.summary;
    return Column(
      key: const ValueKey<String>('borrower_details_tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        BorrowerLocationRow(borrower: borrower),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          key: const ValueKey<String>('borrower_contact_card'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Text('Contact', style: AppTextStyles.titleMd),
              _DetailRow(
                label: 'Main number',
                value: IndianPhone.format(borrower.phoneE164),
              ),
              for (final (i, p) in others.indexed)
                _DetailRow(
                  valueKey: ValueKey<String>('profile_other_phone_$i'),
                  label: 'Other number',
                  value: otherPhoneLine(p),
                ),
              if (locality.isNotEmpty)
                _DetailRow(
                  valueKey: const ValueKey<String>('profile_locality'),
                  label: 'Area',
                  value: locality,
                  tabular: false,
                ),
              if (notes.isNotEmpty)
                _DetailRow(
                  valueKey: const ValueKey<String>('profile_notes'),
                  label: 'Notes',
                  value: notes,
                  tabular: false,
                ),
            ],
          ),
        ),
        if (summary != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            key: const ValueKey<String>('borrower_figures_card'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text('All loans', style: AppTextStyles.titleMd),
                _FigureRow(
                  key: const ValueKey<String>('tile_lent'),
                  label: 'Lifetime lent',
                  value: summary.lifetimeLent,
                ),
                _FigureRow(
                  key: const ValueKey<String>('tile_collected'),
                  label: 'Collected',
                  value: summary.collected,
                  kind: StatusKind.collected,
                ),
              ],
            ),
          ),
        ],
        if (reliability != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey<String>('details_reliability_how'),
              onPressed: () => unawaited(
                showReliabilityExplainer(
                  context,
                  reliability: reliability,
                  borrowerName: borrower.name,
                ),
              ),
              icon: const Icon(Icons.help_outline),
              label: const Text(
                '${ReliabilityCopy.title}: ${ReliabilityCopy.howCalculated}',
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// A label over a value: wraps rather than overflowing at 1.3x text.
class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.tabular = true,
    this.valueKey,
  });

  final String label;
  final String value;
  final bool tabular;

  /// Key of the value text (tests find a number by it).
  final Key? valueKey;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: AppInsets.listRow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label,
            style: AppTextStyles.labelMd.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          Text(
            value,
            key: valueKey,
            style: tabular ? AppTextStyles.bodyLgTabular : AppTextStyles.bodyLg,
          ),
        ],
      ),
    ),
  );
}

/// Label on the left, amount on the right; the amount scales down rather
/// than pushing past the card padding.
class _FigureRow extends StatelessWidget {
  const _FigureRow({
    required this.label,
    required this.value,
    this.kind,
    super.key,
  });

  final String label;
  final Money value;

  /// Colours the amount; the label still says what it is.
  final StatusKind? kind;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: AppInsets.listRow,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: AppTextStyles.bodyMd.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: MoneyText(value, color: kind?.foreground),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A profile line for an extra number: `+91 98450 12890 · Shop` (just the
/// number when it has no label).
String otherPhoneLine(BorrowerPhone phone) {
  final number = IndianPhone.format(phone.e164);
  final label = phone.label?.trim() ?? '';
  return label.isEmpty ? number : '$number · $label';
}
