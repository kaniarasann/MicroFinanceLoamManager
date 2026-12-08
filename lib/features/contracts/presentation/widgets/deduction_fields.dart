import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/currency_field.dart';
import '../../../../core/widgets/segmented_toggle.dart';
import '../../../../domain/ledger/ledger.dart' show LedgerFields;
import '../../../../domain/models/enums.dart';
import 'loan_terms_controller.dart';

/// The amount deducted at disbursal, as Flat ₹ or %: the upfront interest
/// of an upfront loan, or the processing fee of an interest loan. Edits
/// [terms]' upfront mode / flat / percent inputs.
class DeductionFields extends StatelessWidget {
  const DeductionFields({
    required this.terms,
    required this.errorFor,
    required this.showAllErrors,
    this.title = 'Deduction method',
    this.inputLabel = 'Upfront interest',
    this.helperText,
    super.key,
  });

  final LoanTermsController terms;

  /// The draft's first error for a validation field.
  final String? Function(String field) errorFor;
  final bool showAllErrors;

  /// Label above the Flat ₹ / % toggle.
  final String title;

  /// Label of the amount / percent input.
  final String inputLabel;
  final String? helperText;

  String? _error({required bool touched}) =>
      showAllErrors || touched ? errorFor(LedgerFields.upfrontInput) : null;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Text(
        title,
        style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.sm),
      SegmentedToggle<UpfrontMode>(
        key: const ValueKey<String>('upfront_mode'),
        expand: true,
        segments: const <ToggleSegment<UpfrontMode>>[
          ToggleSegment<UpfrontMode>(value: UpfrontMode.flat, label: 'Flat ₹'),
          ToggleSegment<UpfrontMode>(
            value: UpfrontMode.percent,
            label: 'Percentage %',
          ),
        ],
        selected: terms.mode,
        onChanged: terms.modeChanged,
      ),
      const SizedBox(height: AppSpacing.md),
      if (terms.mode == UpfrontMode.flat)
        CurrencyField(
          key: const ValueKey<String>('upfront_flat_field'),
          controller: terms.upfrontFlat,
          label: inputLabel,
          helperText: helperText,
          errorText: _error(touched: terms.flatValue != null),
          onChanged: terms.flatChanged,
        )
      else
        TextField(
          key: const ValueKey<String>('upfront_pct_field'),
          controller: terms.upfrontPct,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp(r'^\d{0,3}(\.\d{0,2})?')),
          ],
          style: AppTextStyles.titleMdTabular,
          onChanged: terms.pctChanged,
          decoration: InputDecoration(
            labelText: inputLabel,
            hintText: '0',
            suffixText: '%',
            helperText: helperText,
            errorText: _error(touched: terms.pctBps != null),
            constraints: const BoxConstraints(minHeight: AppSizes.inputHeight),
          ),
        ),
    ],
  );
}
