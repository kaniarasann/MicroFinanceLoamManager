import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../domain/ledger/loan_name.dart';
import '../../../../domain/models/models.dart';
import '../../application/contract_providers.dart';
import '../../data/contract_repository.dart' show WriteOutcome, loanNameField;
import 'loan_name_field.dart';

/// Owner only: names or renames [contract]. Resolves to true when a new
/// name was saved.
Future<bool?> showRenameLoanDialog(
  BuildContext context, {
  required Contract contract,
}) => showDialog<bool>(
  context: context,
  builder: (BuildContext _) => RenameLoanDialog(contract: contract),
);

/// "Rename loan": one optional field. Cleared, the loan goes back to its
/// default name ("Loan #04 · ₹1,50,000"). The rename is written with one
/// activity entry and shows in the loan timeline.
class RenameLoanDialog extends ConsumerStatefulWidget {
  const RenameLoanDialog({required this.contract, super.key});

  final Contract contract;

  @override
  ConsumerState<RenameLoanDialog> createState() => _RenameLoanDialogState();
}

class _RenameLoanDialogState extends ConsumerState<RenameLoanDialog> {
  late final TextEditingController _name = TextEditingController(
    text: normalizedLoanName(widget.contract.name) ?? '',
  );
  final FormGate _gate = FormGate.immediate();
  String? _error;

  List<FieldError> get _errors => <FieldError>[
    if (loanNameError(_name.text) case final String e)
      FieldError(loanNameField, e),
  ];

  bool get _unchanged =>
      normalizedLoanName(_name.text) ==
      normalizedLoanName(widget.contract.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ok = _gate.trySubmit(_errors, revealIn: context);
    setState(() {
      if (ok) _error = null;
    });
    if (!ok) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final r = await ref
          .read(contractActionsProvider)
          .rename(contract: widget.contract, name: _name.text);
      if (r != null) {
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              r.outcome == WriteOutcome.queued
                  ? 'Saved · will sync'
                  : 'Loan renamed',
            ),
          ),
        );
      }
      if (mounted) {
        setState(_gate.succeeded);
        navigator.pop(r != null);
      }
    } on AppFailure catch (f) {
      _failed(f.userMessage);
    } on Object {
      _failed(const UnknownFailure(null).userMessage);
    }
  }

  void _failed(String message) {
    if (!mounted) return;
    setState(() {
      _gate.failed();
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contract;
    final busy = _gate.saving;
    return AlertDialog(
      key: const ValueKey<String>('rename_loan_dialog'),
      title: const Text('Rename loan'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            LoanNameField(
              controller: _name,
              defaultName: defaultLoanName(c.loanNo, c.sanctioned),
              enabled: !busy,
              autofocus: true,
              onChanged: (String _) => setState(() {}),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _error!,
                key: const ValueKey<String>('rename_loan_error'),
                style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('rename_loan_cancel'),
          onPressed: busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('rename_loan_save'),
          onPressed: _unchanged || !_gate.canSave(_errors)
              ? null
              : () => unawaited(_save()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
