import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/firebase/write_outcome.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/models/models.dart';
import '../../application/contract_providers.dart';
import '../../application/interest_labels.dart';

/// Owner only: undo [event] with a required reason (a new reversal record;
/// the original stays). Resolves to true when written.
Future<bool?> showUndoInterestEventDialog(
  BuildContext context, {
  required ContractView view,
  required ContractEvent event,
}) => showDialog<bool>(
  context: context,
  builder: (BuildContext _) =>
      UndoInterestEventDialog(view: view, event: event),
);

/// "Undo this action?" with a required reason.
class UndoInterestEventDialog extends ConsumerStatefulWidget {
  const UndoInterestEventDialog({
    required this.view,
    required this.event,
    super.key,
  });

  final ContractView view;
  final ContractEvent event;

  @override
  ConsumerState<UndoInterestEventDialog> createState() =>
      _UndoInterestEventDialogState();
}

class _UndoInterestEventDialogState
    extends ConsumerState<UndoInterestEventDialog> {
  final TextEditingController _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _undo() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final r = await ref
          .read(contractEventActionsProvider)
          .reverseEvent(
            view: widget.view,
            eventId: widget.event.id,
            reason: _reason.text.trim(),
          );
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            r.outcome == WriteOutcome.queued
                ? 'Saved · will sync'
                : 'Action undone',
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
    final hasReason = _reason.text.trim().isNotEmpty;
    return AlertDialog(
      key: const ValueKey<String>('undo_event_dialog'),
      title: const Text('Undo this action?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '${contractEventLabel(widget.event)} will be undone and the '
              'loan recalculated. The original entry stays in the history.',
              style: AppTextStyles.bodyMdTabular,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              key: const ValueKey<String>('undo_event_reason'),
              controller: _reason,
              autofocus: true,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (String _) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Reason (required)',
                hintText: 'e.g. Recorded on the wrong period',
                counterText: '',
              ),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _error!,
                key: const ValueKey<String>('undo_event_error'),
                style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('undo_event_confirm'),
          style: FilledButton.styleFrom(backgroundColor: AppColors.overdue),
          onPressed: _busy || !hasReason ? null : () => unawaited(_undo()),
          child: const Text('Undo'),
        ),
      ],
    );
  }
}
