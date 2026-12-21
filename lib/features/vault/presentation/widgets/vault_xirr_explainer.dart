import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/vault_xirr.dart';
import '../../application/vault_xirr_providers.dart';
import '../vault_form_support.dart' show VaultSheetHeader;
import 'vault_amount_text.dart';

/// Opens "How is this calculated?" (Stitch V10): a bottom sheet on phones,
/// a dialog (max 560) on wider windows.
Future<void> showVaultXirrExplainer(
  BuildContext context,
  VaultXirrFigures figures,
) => showAdaptiveSheet<void>(
  context,
  (BuildContext _) => VaultXirrExplainer(figures: figures),
);

/// "How is this calculated?" (G-5): what each view counts, what is left
/// out, every flow used (loan money, then lender money), and the loans
/// valued at ₹0 as 90+ days overdue, listed separately.
class VaultXirrExplainer extends StatelessWidget {
  const VaultXirrExplainer({required this.figures, super.key});

  final VaultXirrFigures figures;

  @override
  Widget build(BuildContext context) {
    final f = figures;
    final w = f.window;
    final rows = f.xirr.inputs.explainerRows;
    final loanRows = <XirrExplainerRow>[
      for (final r in rows)
        if (r.kind.isLending) r,
    ];
    final lenderRows = <XirrExplainerRow>[
      for (final r in rows)
        if (!r.kind.isLending) r,
    ];
    final period = w.isEmpty
        ? null
        : '${formatCivilDate(w.from)} to ${formatCivilDate(w.to)}';
    return Column(
      key: const ValueKey<String>('vault_xirr_explainer'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(
          title: 'How is this calculated?',
          subtitle: period,
          busy: false,
        ),
        const SizedBox(height: AppSpacing.md),
        const _Block(
          title: 'Return on lending',
          body:
              'Each loan paid out is money out on the day it was paid, and '
              'each collection is money in on the day it came. A loan open '
              'at the start counts as money out at its unpaid principal, '
              'and a loan still open at the end counts as money in at its '
              'unpaid principal. The yearly rate (XIRR, actual/365) is the '
              'one that makes all of these add up to ₹0.',
        ),
        const SizedBox(height: AppSpacing.md),
        const _Block(
          title: 'Return after funding costs',
          body:
              'Same as above, plus money received from lenders as money in, '
              'and what you repaid them, principal and interest, as money '
              'out. What you still owe a lender at the end, principal and '
              'interest due, counts as money out.',
        ),
        const SizedBox(height: AppSpacing.md),
        const _Block(
          title: 'Left out',
          bullets: <String>[
            'Loans 90 or more days overdue (valued at ₹0)',
            'Cancelled loans',
            'Capital added, expenses and owner withdrawals',
            'Transfers between your own accounts',
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        _FlowGroup(
          key: const ValueKey<String>('vault_xirr_loan_flows'),
          title: 'Loan money used',
          rows: loanRows,
        ),
        const SizedBox(height: AppSpacing.lg),
        _FlowGroup(
          key: const ValueKey<String>('vault_xirr_lender_flows'),
          title: 'Lender money used',
          rows: lenderRows,
        ),
        const SizedBox(height: AppSpacing.lg),
        _ExcludedGroup(loans: f.excluded),
        if (!f.complete || f.skippedLoans > 0) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            <String>[
              if (!f.complete)
                "Worked out from this phone's saved data while offline, so "
                    'it may be incomplete.',
              if (f.skippedLoans > 0)
                '${f.skippedLoans} '
                    '${f.skippedLoans == 1 ? 'loan was' : 'loans were'} '
                    'left out because some of its records have not '
                    'reached this phone.',
            ].join(' '),
            key: const ValueKey<String>('vault_xirr_incomplete'),
            style: AppTextStyles.bodyMdTabular.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const ValueKey<String>('vault_xirr_got_it'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Got it'),
        ),
      ],
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.title, this.body, this.bullets});

  final String title;
  final String? body;
  final List<String>? bullets;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: AppRadii.lgAll,
      border: Border.all(color: AppColors.border),
    ),
    child: Padding(
      padding: AppInsets.cardCompact,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            title,
            style: AppTextStyles.titleMd.copyWith(color: AppColors.primary),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (body != null)
            Text(
              body!,
              style: AppTextStyles.bodyMd.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          for (final b in bullets ?? const <String>[])
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(
                    Icons.remove,
                    size: AppSizes.iconSm,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      b,
                      style: AppTextStyles.bodyMd.copyWith(
                        color: AppColors.textSecondary,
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

/// The flows of one view group, oldest first: date, what it is and the
/// signed amount (+ money in, − money out).
class _FlowGroup extends StatelessWidget {
  const _FlowGroup({required this.title, required this.rows, super.key});

  final String title;
  final List<XirrExplainerRow> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Semantics(
        header: true,
        child: Text(
          '$title (${rows.length})',
          style: AppTextStyles.titleMdTabular,
        ),
      ),
      const SizedBox(height: AppSpacing.xs),
      if (rows.isEmpty)
        Text(
          'None in this period.',
          style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
        ),
      for (final r in rows)
        Padding(
          padding: AppInsets.listRow,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(xirrFlowLabel(r), style: AppTextStyles.bodyMd),
                    Text(
                      formatCivilDate(r.date),
                      style: AppTextStyles.bodySmTabular.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              VaultAmountText(
                amount: r.signed,
                signed: r.signed,
                style: AppTextStyles.bodyMd,
              ),
            ],
          ),
        ),
    ],
  );
}

/// The loans valued at ₹0 as 90+ days overdue (G-5, listed separately and
/// never as flows).
class _ExcludedGroup extends StatelessWidget {
  const _ExcludedGroup({required this.loans});

  final List<ExcludedOverdueLoan> loans;

  @override
  Widget build(BuildContext context) {
    // A loan overdue at both edges has one entry per edge: show it once,
    // with a pill per edge, so the count matches the panel's note.
    final byLoan = <String, List<ExcludedOverdueLoan>>{};
    for (final l in loans) {
      (byLoan[l.contractId] ??= <ExcludedOverdueLoan>[]).add(l);
    }
    return Column(
      key: const ValueKey<String>('vault_xirr_excluded'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            'Loans left out, 90+ days overdue (${byLoan.length})',
            style: AppTextStyles.titleMdTabular,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        if (byLoan.isEmpty)
          Text(
            'None.',
            style: AppTextStyles.bodyMd.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        for (final edges in byLoan.values)
          Padding(
            padding: AppInsets.listRow,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '#${edges.first.loanNo} ${edges.first.borrowerName}',
                        style: AppTextStyles.bodyMdTabular,
                      ),
                      for (final l in edges) ...<Widget>[
                        const SizedBox(height: AppSpacing.xs),
                        StatusPill(
                          label:
                              '${l.daysOverdue} days overdue on '
                              '${formatCivilDate(l.on)}'
                              '${l.edge == XirrEdge.start ? ' (start)' : ''}',
                          kind: StatusKind.overdue,
                          icon: Icons.warning_amber_rounded,
                          maxLines: 2,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                // The latest valuation is the one that matters now.
                MoneyText(
                  edges.last.outstanding,
                  style: AppTextStyles.bodyMd,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
