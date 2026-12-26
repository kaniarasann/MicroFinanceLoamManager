import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../application/loan_label.dart';

/// Loan detail › Overview "Key terms": one label / value row per term
/// (tabular). Upfront loans show the figures of the old header card
/// (sanctioned, disbursed, upfront fee, disbursed on, maturity); interest
/// loans the principal and schedule.
class LoanKeyTerms extends StatelessWidget {
  const LoanKeyTerms({required this.projection, super.key});

  final ContractProjection projection;

  @override
  Widget build(BuildContext context) {
    final p = projection;
    final c = p.contract;
    final purpose = c.purpose;
    final rows = <(String, String, String)>[
      if (hasLoanName(c)) ('term_name', 'Name', loanName(c)),
      if (c.isInterest)
        ('term_principal', 'Principal', formatInr(c.sanctioned))
      else ...<(String, String, String)>[
        ('term_sanctioned', 'Sanctioned', formatInr(c.sanctioned)),
        ('term_disbursed', 'Disbursed', formatInr(c.netDisbursed)),
        ('term_upfront', 'Upfront fee', formatInr(c.upfront)),
      ],
      ('term_frequency', 'Frequency', frequencyLabel(c.frequency)),
      if (!c.isInterest)
        (
          'term_tenure',
          'Tenure',
          '${c.baseInstallmentCount} '
              '${c.baseInstallmentCount == 1 ? 'installment' : 'installments'}',
        ),
      ('term_disbursed_on', 'Disbursed on', formatCivilDate(c.disbursedOn)),
      if (!c.isInterest)
        ('term_maturity', 'Maturity', formatCivilDate(p.maturityDate)),
      if (purpose != null && purpose.isNotEmpty)
        ('term_purpose', 'Purpose', purpose),
    ];
    return AppCard(
      key: const ValueKey<String>('loan_key_terms'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Semantics(
            header: true,
            child: const Text('Key terms', style: AppTextStyles.headlineSm),
          ),
          for (var i = 0; i < rows.length; i++) ...<Widget>[
            if (i > 0) const Divider(height: AppSpacing.md),
            _TermRow(key: ValueKey<String>(rows[i].$1), row: rows[i]),
          ],
        ],
      ),
    );
  }
}

class _TermRow extends StatelessWidget {
  const _TermRow({required this.row, super.key});

  final (String, String, String) row;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.xxs,
        children: <Widget>[
          Text(
            row.$2,
            style: AppTextStyles.bodyMd.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          Text(row.$3, style: AppTextStyles.bodyMdTabular),
        ],
      ),
    ),
  );
}
