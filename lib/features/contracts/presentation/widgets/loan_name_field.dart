import 'package:flutter/material.dart';

import '../../../../domain/ledger/loan_name.dart';

/// "Loan name (optional)": free text, at most [maxLoanNameLength]
/// characters. Left empty, the loan shows [defaultName] (its number and
/// sanctioned total, "Loan #05 · ₹1,50,000").
class LoanNameField extends StatelessWidget {
  const LoanNameField({
    required this.controller,
    this.defaultName,
    this.enabled = true,
    this.autofocus = false,
    this.onChanged,
    super.key,
  });

  final TextEditingController controller;

  /// What an empty name shows as; null = described in words.
  final String? defaultName;
  final bool enabled;
  final bool autofocus;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    key: const ValueKey<String>('loan_name_field'),
    controller: controller,
    enabled: enabled,
    autofocus: autofocus,
    textCapitalization: TextCapitalization.sentences,
    maxLength: maxLoanNameLength,
    onChanged: onChanged,
    decoration: InputDecoration(
      labelText: 'Loan name (optional)',
      hintText: 'e.g. Shop stock, Diwali loan',
      helperText: defaultName == null
          ? 'Leave empty to use the loan number and amount'
          : 'Leave empty to use "$defaultName"',
      helperMaxLines: 2,
      errorText: loanNameError(controller.text),
    ),
  );
}
