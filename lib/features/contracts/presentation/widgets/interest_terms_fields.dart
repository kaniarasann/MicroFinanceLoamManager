import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/currency_field.dart';
import '../../../../core/widgets/segmented_toggle.dart';
import '../../../../domain/ledger/ledger.dart' show LedgerFields;
import '../../../../domain/models/enums.dart';
import '../../application/interest_loan_draft.dart';
import 'deduction_fields.dart';
import 'loan_terms_controller.dart';

/// The interest-per-period terms of a new loan (Stitch 11a): principal,
/// rate per period (+ "₹200 interest due every week"), repayment style,
/// principal per period (+ "10 periods · last due 8 Feb 2027") and the
/// optional processing fee as Flat ₹ / % (+ "Net cash handover ₹9,800").
class InterestTermsFields extends StatelessWidget {
  const InterestTermsFields({
    required this.terms,
    required this.draft,
    required this.showAllErrors,
    super.key,
  });

  final LoanTermsController terms;
  final InterestLoanDraft draft;
  final bool showAllErrors;

  String? _show(String field, {required bool touched}) =>
      showAllErrors || touched ? draft.errorFor(field) : null;

  String? _rateHelper() {
    final interest = draft.interestPerPeriod;
    if (interest == null ||
        draft.errorFor(LedgerFields.interestRateBps) != null) {
      return null;
    }
    final cadence = frequencyCadence(
      draft.frequency,
      everyNWeeks: draft.everyNWeeks,
    );
    return draft.isFixed
        ? '${formatInr(interest)} interest in the first period · less as '
              'principal is repaid'
        : '${formatInr(interest)} interest due $cadence · principal repaid '
              'any time';
  }

  String? _periodsHelper() {
    final n = draft.periodCount;
    final last = draft.lastDue;
    if (n == null || last == null) return null;
    return '$n ${n == 1 ? 'period' : 'periods'} · last due '
        '${formatCivilDate(last)}';
  }

  @override
  Widget build(BuildContext context) {
    final label = AppTextStyles.labelMd.copyWith(
      color: AppColors.textSecondary,
    );
    final helperStyle = AppTextStyles.bodySmTabular.copyWith(
      color: AppColors.textSecondary,
    );
    final rateHelper = _rateHelper();
    final periods = _periodsHelper();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        CurrencyField(
          key: const ValueKey<String>('sanctioned_field'),
          controller: terms.sanctioned,
          label: 'Principal',
          errorText: _show(
            LedgerFields.sanctioned,
            touched: terms.sanctionedValue != null,
          ),
          onChanged: terms.sanctionedChanged,
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('interest_rate_field'),
          controller: terms.rate,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp(r'^\d{0,2}(\.\d{0,2})?')),
          ],
          style: AppTextStyles.titleMdTabular,
          onChanged: terms.rateChanged,
          decoration: InputDecoration(
            labelText: 'Interest rate per period',
            hintText: '0.00',
            suffixText: '%',
            errorText: _show(
              LedgerFields.interestRateBps,
              touched: terms.rate.text.isNotEmpty,
            ),
            constraints: const BoxConstraints(minHeight: AppSizes.inputHeight),
          ),
        ),
        if (rateHelper != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(
            rateHelper,
            key: const ValueKey<String>('interest_helper'),
            style: helperStyle,
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Text('Repayment style', style: label),
        const SizedBox(height: AppSpacing.sm),
        SegmentedToggle<RepaymentStyle>(
          key: const ValueKey<String>('repayment_style'),
          expand: true,
          wrapLabels: true,
          segments: const <ToggleSegment<RepaymentStyle>>[
            ToggleSegment<RepaymentStyle>(
              value: RepaymentStyle.openEnded,
              label: 'Open-ended',
            ),
            ToggleSegment<RepaymentStyle>(
              value: RepaymentStyle.fixedPrincipal,
              label: 'Fixed principal + interest',
            ),
          ],
          selected: terms.repaymentStyle,
          onChanged: terms.repaymentStyleChanged,
        ),
        if (draft.isFixed) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          CurrencyField(
            key: const ValueKey<String>('principal_per_period_field'),
            controller: terms.principalPerPeriod,
            label: 'Principal per period',
            helperText: periods,
            errorText: _show(
              LedgerFields.principalPerPeriod,
              touched: terms.principalPerPeriodValue != null,
            ),
            onChanged: terms.principalPerPeriodChanged,
          ),
        ] else ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Each period is interest only; principal is repaid any time.',
            style: helperStyle,
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        DeductionFields(
          terms: terms,
          errorFor: draft.errorFor,
          showAllErrors: showAllErrors,
          title: 'Processing fee (optional)',
          inputLabel: 'Processing fee',
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Net cash handover ${formatInr(draft.netDisbursed)}',
          key: const ValueKey<String>('net_cash_line'),
          style: AppTextStyles.labelLgTabular.copyWith(
            color: AppColors.collected,
          ),
        ),
      ],
    );
  }
}
