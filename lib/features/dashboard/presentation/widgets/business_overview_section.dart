import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/detail_section.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../vault/presentation/widgets/vault_card.dart';
import '../../application/dashboard_ui_state.dart';
import 'collections_chart.dart';
import 'interest_earned_card.dart';
import 'kpi_grid.dart';
import 'receivable_breakdown_card.dart';

/// The owner-only "Business overview" on Today (ia-redesign §7.1 / §9): the
/// Net disbursed · Sanctioned receivable · Total collected KPIs, the
/// collections chart, the receivable breakdown, Interest earned (interest
/// companies) and the Vault card, in a [DetailSection]. Closed by default
/// on compact and medium, open on expanded; the owner's choice is kept for
/// the session ([businessOverviewExpandedProvider]).
///
/// The caller builds it for owners only, so a collector never attaches the
/// chart or Vault providers.
class BusinessOverviewSection extends ConsumerWidget {
  const BusinessOverviewSection({
    required this.metrics,
    required this.onViewOverdue,
    super.key,
  });

  final PortfolioMetrics metrics;
  final VoidCallback onViewOverdue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final size = WindowSize.of(context);
    final m = metrics;
    final expanded =
        ref.watch(businessOverviewExpandedProvider) ?? size.isExpanded;
    const gap = SizedBox(height: AppSpacing.md);
    return DetailSection(
      key: const ValueKey<String>('business_overview'),
      title: 'Business overview',
      expanded: expanded,
      onExpandedChanged: ref
          .read(businessOverviewExpandedProvider.notifier)
          .set,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          KpiGrid(
            metrics: m,
            // A 4-of-12 side column on expanded: one tile per row.
            columns: switch (size) {
              WindowSize.compact => 2,
              WindowSize.medium => 3,
              WindowSize.expanded => 1,
            },
          ),
          gap,
          CollectionsChart(allowYear: !size.isCompact),
          gap,
          ReceivableBreakdownCard(
            receivable: m.sanctionedReceivable,
            breakdown: m.receivableBreakdown,
            onViewOverdue: onViewOverdue,
          ),
          // Only companies with an interest loan (or interest earned).
          if (m.showsInterestEarned) ...<Widget>[
            gap,
            InterestEarnedCard(
              key: const ValueKey<String>('interest_earned_card'),
              interestThisMonth: m.interestEarnedThisMonth,
              principalThisMonth: m.principalRecoveredThisMonth,
            ),
          ],
          gap,
          // Total across accounts, Cash vs bank and both XIRRs, or "Set up Vault".
          const VaultCard(key: ValueKey<String>('dashboard_vault')),
        ],
      ),
    );
  }
}
