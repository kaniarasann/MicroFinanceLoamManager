import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../application/promise_providers.dart';
import '../../data/promise_repository.dart' show WriteOutcome;

/// Confirms withdrawing [promise] (owner, or the member who recorded it).
/// Resolves to true when the withdrawal was written.
Future<bool?> showWithdrawPromiseDialog(
  BuildContext context, {
  required Contract contract,
  required Promise promise,
  required PromiseOutcome outcome,
}) => showDialog<bool>(
  context: context,
  builder: (BuildContext _) => WithdrawPromiseDialog(
    contract: contract,
    promise: promise,
    outcome: outcome,
  ),
);

/// "Withdraw promise?" with an optional note (≤ 200, FormGate) and a
/// terracotta "Withdraw promise" action. The withdrawal is a new immutable
/// record; the promise itself stays in the history (B-2).
class WithdrawPromiseDialog extends ConsumerStatefulWidget {
  const WithdrawPromiseDialog({
    required this.contract,
    required this.promise,
    required this.outcome,
    super.key,
  });

  final Contract contract;
  final Promise promise;

  /// [promise]'s derived outcome when the dialog opened.
  final PromiseOutcome outcome;

  @override
  ConsumerState<WithdrawPromiseDialog> createState() =>
      _WithdrawPromiseDialogState();
}

class _WithdrawPromiseDialogState extends ConsumerState<WithdrawPromiseDialog> {
  final TextEditingController _note = TextEditingController();
  final FormGate _gate = FormGate();
  String? _failure;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  List<FieldError> get _errors => validatePromiseNote(_note.text);

  Future<void> _withdraw(List<FieldError> errors) async {
    final ok = _gate.trySubmit(errors, revealIn: context);
    setState(() {
      if (ok) _failure = null;
    });
    if (!ok) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final r = await ref
          .read(promiseActionsProvider)
          .withdraw(
            contract: widget.contract,
            promise: widget.promise,
            outcome: widget.outcome,
            note: _note.text,
          );
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            r.outcome == WriteOutcome.queued
                ? 'Saved · will sync'
                : 'Promise withdrawn',
          ),
        ),
      );
      if (mounted) {
        setState(_gate.succeeded);
        navigator.pop(true);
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
      _failure = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final errors = _errors;
    final busy = _gate.saving;
    final p = widget.promise;
    final amount = p.amount;
    final on = p.promisedOn;
    return AlertDialog(
      key: const ValueKey<String>('withdraw_promise_dialog'),
      title: const Text('Withdraw promise?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'The promise${amount == null ? '' : ' of ${formatInr(amount)}'}'
              '${on == null ? '' : ' for ${formatCivilDateDayMonth(on)}'} '
              'is withdrawn and its dues show as overdue again. The promise '
              'stays in the history.',
              style: AppTextStyles.bodyMdTabular,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              key: const ValueKey<String>('withdraw_promise_note'),
              controller: _note,
              enabled: !busy,
              maxLength: maxPromiseText,
              maxLengthEnforcement: MaxLengthEnforcement.none,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (String _) =>
                  setState(() => _gate.touch(LedgerFields.note)),
              decoration: InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Recorded on the wrong loan',
                errorText: _gate.errorFor(errors, LedgerFields.note),
              ),
            ),
            if (_failure != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _failure!,
                key: const ValueKey<String>('withdraw_promise_failure'),
                style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('withdraw_promise_cancel'),
          onPressed: busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Keep promise'),
        ),
        FilledButton(
          key: const ValueKey<String>('withdraw_promise_confirm'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.overdue),
          onPressed: busy ? null : () => unawaited(_withdraw(errors)),
          child: const Text('Withdraw promise'),
        ),
      ],
    );
  }
}
