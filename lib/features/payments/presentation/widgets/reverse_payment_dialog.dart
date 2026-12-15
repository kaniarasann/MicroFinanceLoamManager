import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../domain/models/models.dart';
import '../../../attachments/application/attachment_providers.dart'
    show AttachmentActions, PreparedAttachment, attachmentActionsProvider;
import '../../../attachments/presentation/widgets/pending_attachments_field.dart';
import '../../../company/application/company_providers.dart';
import '../../../contracts/application/contract_providers.dart';
import '../../application/payment_providers.dart';
import '../../data/payment_repository.dart';

/// Owner only: confirms reversing [tx] with a required reason. Resolves to
/// true when the reversal was written.
Future<bool?> showReversePaymentDialog(
  BuildContext context, {
  required ContractView view,
  required LedgerTransaction tx,
}) => showDialog<bool>(
  context: context,
  builder: (BuildContext _) => ReversePaymentDialog(view: view, tx: tx),
);

/// "Reverse payment?" with the payment's amount and date, a required
/// reason, and a terracotta Reverse button. A reversal is a new ledger
/// entry; the original payment stays in the history, struck through.
class ReversePaymentDialog extends ConsumerStatefulWidget {
  const ReversePaymentDialog({required this.view, required this.tx, super.key});

  final ContractView view;
  final LedgerTransaction tx;

  @override
  ConsumerState<ReversePaymentDialog> createState() =>
      _ReversePaymentDialogState();
}

class _ReversePaymentDialogState extends ConsumerState<ReversePaymentDialog> {
  final TextEditingController _reason = TextEditingController();
  String? _error;

  /// The required reason gates Reverse (the button stays disabled while it
  /// is missing, next to the "Reason (required)" label).
  final FormGate _gate = FormGate.immediate();

  List<FieldError> get _errors => <FieldError>[
    if (_reason.text.trim().isEmpty)
      const FieldError('reason', 'Enter a reason.'),
  ];

  /// The reversal's own files (a reversal can carry attachments).
  List<PreparedAttachment> _files = const <PreparedAttachment>[];
  late final AttachmentActions _attachments;

  @override
  void initState() {
    super.initState();
    _attachments = ref.read(attachmentActionsProvider);
  }

  @override
  void dispose() {
    if (_files.isNotEmpty) unawaited(_attachments.discardPrepared(_files));
    _reason.dispose();
    super.dispose();
  }

  Future<void> _reverse() async {
    final ok = _gate.trySubmit(_errors, revealIn: context);
    setState(() {
      if (ok) _error = null;
    });
    if (!ok) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final r = await ref
          .read(paymentActionsProvider)
          .reverse(
            view: widget.view,
            transactionId: widget.tx.id,
            reason: _reason.text,
            attachments: _files,
          );
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            r.outcome == WriteOutcome.queued
                ? 'Saved · will sync'
                : widget.tx.type == TxType.waiver
                ? 'Waiver reversed'
                : 'Payment reversed',
          ),
        ),
      );
      _files = const <PreparedAttachment>[];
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

  /// The write failed: unfreeze and keep the form, showing [message].
  void _failed(String message) {
    if (!mounted) return;
    setState(() {
      _gate.failed();
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final errors = _errors;
    final busy = _gate.saving;
    final tx = widget.tx;
    final waiver = tx.type == TxType.waiver;
    return AlertDialog(
      key: const ValueKey<String>('reverse_dialog'),
      title: Text(waiver ? 'Reverse waiver?' : 'Reverse payment?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              !isOwner
                  ? 'Only owners can reverse payments.'
                  : waiver
                  ? '${formatInr(tx.amount)} waived ${formatCivilDate(tx.paidOn)} '
                        'will be reversed and the loan reopens. The original '
                        'entry stays in the history.'
                  : '${formatInr(tx.amount)} received ${formatCivilDate(tx.paidOn)} '
                        'will be reversed. The original entry stays in the '
                        'history.',
              style: AppTextStyles.bodyMdTabular,
            ),
            if (isOwner) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              TextField(
                key: const ValueKey<String>('reverse_reason'),
                controller: _reason,
                autofocus: true,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (String _) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Reason (required)',
                  hintText: 'e.g. Duplicate entry',
                  counterText: '',
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              PendingAttachmentsField(
                files: _files,
                enabled: !busy,
                onChanged: (List<PreparedAttachment> f) =>
                    setState(() => _files = f),
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _error!,
                key: const ValueKey<String>('reverse_error'),
                style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        if (isOwner)
          FilledButton(
            key: const ValueKey<String>('reverse_confirm'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.overdue),
            onPressed: !_gate.canSave(errors)
                ? null
                : () => unawaited(_reverse()),
            child: const Text('Reverse'),
          ),
      ],
    );
  }
}
