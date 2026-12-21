import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../../../domain/ledger/xirr.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/vault_xirr_providers.dart';
import 'vault_xirr_explainer.dart';
import 'vault_xirr_rate.dart';

/// The Vault home's return panel for [fy] (Stitch V9): "Return on
/// lending" and "Return after funding costs" (both XIRR, or "Not enough
/// data"), the "How is this calculated?" link, and a note when loans 90+
/// days overdue were left out. Owner only (the Vault home is).
class VaultXirrPanel extends ConsumerWidget {
  const VaultXirrPanel({required this.fy, super.key});

  final FinancialYear fy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(vaultXirrProvider(fy));
    final figures = async.value;
    if (figures == null) {
      if (async.hasError) {
        return const LedgerBanner(
          key: ValueKey<String>('vault_xirr_error'),
          kind: StatusKind.neutral,
          icon: Icons.cloud_off_outlined,
          text:
              "Couldn't work out the return. It will try again when the "
              'Vault changes.',
        );
      }
      if (!async.isLoading) return const SizedBox.shrink();
      return const _Loading();
    }
    final excluded = figures.excludedLoanCount;
    return Column(
      key: const ValueKey<String>('vault_xirr_panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: _Tile(
                  key: const ValueKey<String>('vault_xirr_lending'),
                  label: 'Return on lending',
                  caption: 'XIRR on loan money',
                  result: figures.lending,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _Tile(
                  key: const ValueKey<String>('vault_xirr_net'),
                  label: 'Return after funding costs',
                  caption: 'After lender interest',
                  result: figures.netOfFunding,
                ),
              ),
            ],
          ),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey<String>('vault_xirr_how'),
            onPressed: () =>
                unawaited(showVaultXirrExplainer(context, figures)),
            icon: const Icon(Icons.help_outline),
            label: const Text('How is this calculated?'),
          ),
        ),
        if (excluded > 0)
          LedgerBanner(
            key: const ValueKey<String>('vault_xirr_not_counted'),
            kind: StatusKind.info,
            icon: Icons.info_outline,
            text:
                'Not counted: $excluded '
                '${excluded == 1 ? 'loan' : 'loans'} 90 or more days '
                'overdue ${excluded == 1 ? 'is' : 'are'} left out of the '
                'return.',
          ),
        if (!figures.complete) ...<Widget>[
          if (excluded > 0) const SizedBox(height: AppSpacing.sm),
          const LedgerBanner(
            key: ValueKey<String>('vault_xirr_offline'),
            kind: StatusKind.neutral,
            icon: Icons.cloud_off_outlined,
            text:
                "From this phone's saved data while offline. It may be "
                'incomplete.',
          ),
        ],
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.caption,
    required this.result,
    super.key,
  });

  final String label;
  final String caption;
  final XirrResult result;

  @override
  Widget build(BuildContext context) {
    final rate = formatXirrRate(result) ?? 'Not enough data';
    return Semantics(
      container: true,
      label: '$label: $rate. $caption',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadii.lgAll,
          border: Border.all(color: AppColors.border),
        ),
        child: Padding(
          padding: AppInsets.cardCompact,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                label,
                style: AppTextStyles.bodyMd.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              VaultXirrRate(result: result),
              const SizedBox(height: AppSpacing.xs),
              Text(
                caption,
                style: AppTextStyles.bodySm.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Working out the return',
    child: const Padding(
      key: ValueKey<String>('vault_xirr_loading'),
      padding: AppInsets.cardCompact,
      child: Row(
        children: <Widget>[
          SizedBox.square(
            dimension: AppSizes.iconMd,
            child: CircularProgressIndicator(),
          ),
          SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text('Working out the return…', style: AppTextStyles.bodyMd),
          ),
        ],
      ),
    ),
  );
}
