import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../../../domain/ledger/lender_interest.dart';
import '../../application/lender_view.dart';
import '../vault_entry_points.dart';
import 'lender_form_sheet.dart';
import 'lender_status_pill.dart';
import 'lender_summary_card.dart';

/// The Vault home's Lenders tab (D-2): the "Owed to lenders" summary with
/// the link to every lender (`/vault/lenders`), each lender inline as a
/// slim row (outstanding principal and the status pill, from
/// `lenderStatesProvider` / `replayLender`), and "Add lender".
///
/// [states] null = still loading.
class VaultLendersTab extends StatelessWidget {
  const VaultLendersTab({
    required this.states,
    required this.fy,
    required this.isCurrent,
    super.key,
  });

  final List<LenderState>? states;
  final FinancialYear fy;

  /// The FY shown is the current one ("this year" wording).
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final list = states;
    if (list == null) {
      return const Padding(
        padding: AppInsets.cardSpacious,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final totals = lenderTotals(list, fy);
    return Column(
      key: const ValueKey<String>('vault_lenders_tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        LenderSummaryCard(
          key: const ValueKey<String>('vault_lender_summary'),
          totals: totals,
          paidLabel: isCurrent
              ? 'Interest paid this year'
              : 'Interest paid in ${fy.label}',
          // "All lenders": the full list, detail and history.
          onView: list.isEmpty
              ? null
              : () => unawaited(VaultEntryPoints.lenders(context)),
        ),
        if (list.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Container(
            key: const ValueKey<String>('vault_lender_rows'),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadii.lgAll,
            ),
            foregroundDecoration: AppDecorations.cardOutline,
            child: ClipRRect(
              borderRadius: AppRadii.lgAll,
              child: Material(
                color: AppColors.surface,
                child: Column(
                  children: <Widget>[
                    for (var i = 0; i < list.length; i++) ...<Widget>[
                      if (i > 0) const Divider(height: AppSizes.borderWidth),
                      _LenderRow(state: list[i]),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: const ValueKey<String>('vault_add_lender'),
            onPressed: () => unawaited(showLenderFormSheet(context)),
            icon: const Icon(Icons.add),
            label: const Text('Add lender'),
          ),
        ),
      ],
    );
  }
}

/// A slim lender row: name and outstanding, then the status pill. Opens
/// the lender (`/vault/lenders/:id`).
class _LenderRow extends StatelessWidget {
  const _LenderRow({required this.state});

  final LenderState state;

  @override
  Widget build(BuildContext context) {
    final l = state.lender;
    return Semantics(
      button: true,
      label:
          '${l.name}. Owed ${formatInr(state.outstandingPrincipal)}. '
          '${lenderBadge(state).label}',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey<String>('vault_lender_row_${l.id}'),
        onTap: () => unawaited(context.push<void>(AppRoutes.vaultLender(l.id))),
        highlightColor: AppColors.pressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.slimRow),
          child: Padding(
            padding: AppInsets.settingsRow,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        l.name,
                        style: AppTextStyles.bodyLg,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    MoneyText(
                      state.outstandingPrincipal,
                      key: ValueKey<String>('vault_lender_owed_${l.id}'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                LenderStatusPill(state: state),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
