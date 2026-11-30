import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/code_point_limit_formatter.dart';
import '../../../contracts/application/contract_providers.dart';
import '../../../contracts/application/loan_label.dart';
import '../../application/payment_providers.dart';
import '../../data/payment_repository.dart';

/// Owner only: confirms "Cancel loan" (a standard loan entered by mistake)
/// with a required reason. Resolves to true when the cancellation was
/// written.
Future<bool?> showCancelLoanDialog(
  BuildContext context, {
  required ContractView view,
}) => showDialog<bool>(
  context: context,
  builder: (BuildContext _) => CancelLoanDialog(view: view),
);

/// "Cancel this loan?": the loan becomes Cancelled and drops out of the
/// dashboard, calendar, overdue tracker and reminders. Nothing is deleted.
/// While payments are recorded it only explains what to do first.
class CancelLoanDialog extends ConsumerStatefulWidget {
  const CancelLoanDialog({required this.view, super.key});

  final ContractView view;

  @override
  ConsumerState<CancelLoanDialog> createState() => _CancelLoanDialogState();
}

class _CancelLoanDialogState extends ConsumerState<CancelLoanDialog> {
  final TextEditingController _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _cancel() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final r = await ref
          .read(paymentActionsProvider)
          .cancelLoan(view: widget.view, reason: _reason.text);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            r.outcome == WriteOutcome.queued
                ? 'Saved · will sync'
                : 'Loan cancelled',
          ),
        ),
      );
      if (mounted) navigator.pop(true);
    } on AppFailure catch (f) {
      if (mounted) setState(() => _error = f.userMessage);
    } on Object {
      if (mounted) {
        setState(() => _error = const UnknownFailure(null).userMessage);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.view.contract;
    final blocked = cancelLoanBlocker(widget.view.snapshot);
    final trimmed = _reason.text.trim();
    // Code points, as the rules count them (see CodePointLimitFormatter).
    final hasReason =
        trimmed.isNotEmpty && trimmed.runes.length <= maxCancelReasonCodePoints;
    return AlertDialog(
      key: const ValueKey<String>('cancel_loan_dialog'),
      title: Text(
        blocked == null ? 'Cancel ${loanLabel(c.loanNo)}?' : "Can't cancel",
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              blocked ??
                  'Use this for a loan entered by mistake. '
                      '${formatInr(c.sanctioned)} to ${c.borrowerName} is '
                      'marked Cancelled and leaves the dashboard, calendar, '
                      'overdue tracker and reminders. Nothing is deleted: it '
                      "stays in the borrower's Cancelled tab.",
              key: const ValueKey<String>('cancel_loan_text'),
              style: AppTextStyles.bodyMdTabular.copyWith(
                color: blocked == null ? null : AppColors.overdue,
              ),
            ),
            if (blocked == null) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              TextField(
                key: const ValueKey<String>('cancel_loan_reason'),
                controller: _reason,
                autofocus: true,
                inputFormatters: const <TextInputFormatter>[
                  CodePointLimitFormatter(maxCancelReasonCodePoints),
                ],
                textCapitalization: TextCapitalization.sentences,
                onChanged: (String _) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Reason (required)',
                  hintText: 'e.g. Entered by mistake',
                  counterText: '',
                ),
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _error!,
                key: const ValueKey<String>('cancel_loan_error'),
                style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('cancel_loan_keep'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: Text(blocked == null ? 'Keep loan' : 'OK'),
        ),
        if (blocked == null)
          FilledButton(
            key: const ValueKey<String>('cancel_loan_confirm'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.overdue),
            onPressed: _busy || !hasReason ? null : () => unawaited(_cancel()),
            child: const Text('Cancel loan'),
          ),
      ],
    );
  }
}
