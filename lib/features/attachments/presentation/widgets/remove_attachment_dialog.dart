import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/models/models.dart';
import '../../application/attachment_providers.dart';
import '../attachment_copy.dart';

/// Owner only: confirms removing [attachment] with an optional reason.
/// Resolves to true once the removal was written. Pass [contract] for a
/// payment or loan attachment, [borrower] for a borrower's.
Future<bool?> showRemoveAttachmentDialog(
  BuildContext context, {
  required Attachment attachment,
  Contract? contract,
  Borrower? borrower,
}) => showDialog<bool>(
  context: context,
  builder: (BuildContext _) => RemoveAttachmentDialog(
    attachment: attachment,
    contract: contract,
    borrower: borrower,
  ),
);

/// "Remove attachment?": the file name, what removing does (a soft-hide
/// for everyone, audited), an optional reason (≤ 200) and a terracotta
/// Remove button.
class RemoveAttachmentDialog extends ConsumerStatefulWidget {
  const RemoveAttachmentDialog({
    required this.attachment,
    this.contract,
    this.borrower,
    super.key,
  });

  final Attachment attachment;
  final Contract? contract;
  final Borrower? borrower;

  @override
  ConsumerState<RemoveAttachmentDialog> createState() =>
      _RemoveAttachmentDialogState();
}

class _RemoveAttachmentDialogState
    extends ConsumerState<RemoveAttachmentDialog> {
  final TextEditingController _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final reason = _reason.text.trim();
      final outcome = await ref
          .read(attachmentActionsProvider)
          .remove(
            attachment: widget.attachment,
            contract: widget.contract,
            borrower: widget.borrower,
            reason: reason.isEmpty ? null : reason,
          );
      messenger?.showSnackBar(
        SnackBar(
          content: Text(AttachmentCopy.saved(outcome, AttachmentCopy.removed)),
        ),
      );
      if (mounted) navigator.pop(true);
    } on AppFailure catch (f) {
      if (mounted) setState(() => _error = f.userMessage);
    } on Object {
      if (mounted) setState(() => _error = AttachmentCopy.removeFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const ValueKey<String>('remove_attachment_dialog'),
    title: const Text(AttachmentCopy.removeTitle),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            AttachmentCopy.removeBody(widget.attachment),
            style: AppTextStyles.bodyMd,
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const ValueKey<String>('remove_attachment_reason'),
            controller: _reason,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: AttachmentCopy.reasonLabel,
              hintText: AttachmentCopy.reasonHint,
            ),
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              _error!,
              key: const ValueKey<String>('remove_attachment_error'),
              style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
            ),
          ],
        ],
      ),
    ),
    actions: <Widget>[
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        child: const Text(AttachmentCopy.cancel),
      ),
      FilledButton(
        key: const ValueKey<String>('remove_attachment_confirm'),
        style: FilledButton.styleFrom(backgroundColor: AppColors.overdue),
        onPressed: _busy ? null : () => unawaited(_remove()),
        child: const Text(AttachmentCopy.remove),
      ),
    ],
  );
}
