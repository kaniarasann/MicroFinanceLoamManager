import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/firebase/write_outcome.dart';
import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../application/contract_providers.dart';
import '../../application/loan_label.dart';

/// What the owner does with one overdue period's unpaid interest.
enum InterestOwnerAction { keep, waive, capitalise, defer }

/// Owner only (Stitch 11d): Keep overdue / Waive / Add to principal /
/// Defer to closing for [period]. A bottom sheet on phones, a dialog
/// (max 560) on wider windows. Resolves to true when an action was
/// recorded.
Future<bool?> showInterestOwnerActionSheet(
  BuildContext context, {
  required ContractView view,
  required InterestPeriod period,
}) => showAdaptiveSheet<bool>(
  context,
  (BuildContext _) => InterestOwnerActionSheet(view: view, period: period),
);

class InterestOwnerActionSheet extends ConsumerStatefulWidget {
  const InterestOwnerActionSheet({
    required this.view,
    required this.period,
    super.key,
  });

  final ContractView view;
  final InterestPeriod period;

  @override
  ConsumerState<InterestOwnerActionSheet> createState() =>
      _InterestOwnerActionSheetState();
}

/// FormGate field id of the reason / note.
const String _noteField = 'note';

class _InterestOwnerActionSheetState
    extends ConsumerState<InterestOwnerActionSheet> {
  final TextEditingController _note = TextEditingController();
  InterestOwnerAction _action = InterestOwnerAction.keep;
  String? _error;

  /// One error source for the reason and Confirm.
  final FormGate _gate = FormGate();

  List<FieldError> get _errors => <FieldError>[
    if (_action == InterestOwnerAction.waive && _note.text.trim().isEmpty)
      const FieldError(_noteField, 'Enter a reason for the waiver.'),
  ];

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final navigator = Navigator.of(context);
    if (_action == InterestOwnerAction.keep) {
      navigator.pop(false);
      return;
    }
    final ok = _gate.trySubmit(_errors, revealIn: context);
    setState(() {
      if (ok) _error = null;
    });
    if (!ok) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final actions = ref.read(contractEventActionsProvider);
    final view = widget.view;
    final due = widget.period.dueDate;
    final text = _note.text.trim();
    final note = text.isEmpty ? null : text;
    try {
      final r = await switch (_action) {
        InterestOwnerAction.waive => actions.waiveInterest(
          view: view,
          periodDueDate: due,
          reason: text,
        ),
        InterestOwnerAction.capitalise => actions.capitaliseInterest(
          view: view,
          periodDueDate: due,
          note: note,
        ),
        _ => actions.deferInterest(view: view, periodDueDate: due, note: note),
      };
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            r.outcome == WriteOutcome.queued
                ? 'Saved · will sync'
                : switch (_action) {
                    InterestOwnerAction.waive => 'Interest waived',
                    InterestOwnerAction.capitalise => 'Added to principal',
                    _ => 'Deferred to closing',
                  },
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
    final p = widget.period;
    final c = widget.view.contract;
    final unpaid = p.unpaidInterest;
    final principal =
        widget.view.interest?.principalOutstanding ?? c.sanctioned;
    final waive = _action == InterestOwnerAction.waive;
    final errors = _errors;
    final busy = _gate.saving;
    return Column(
      key: const ValueKey<String>('owner_action_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'Overdue interest · ${formatCivilDateWithWeekday(p.dueDate)}',
          style: AppTextStyles.headlineSmTabular,
        ),
        const SizedBox(height: AppSpacing.sm),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: StatusPill(
            key: const ValueKey<String>('owner_action_unpaid'),
            label: '${formatInr(unpaid)} interest unpaid',
            kind: StatusKind.overdue,
            icon: Icons.error_outline,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          '${c.borrowerName} · ${loanLabel(c.loanNo)}',
          style: AppTextStyles.bodyMdTabular.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadii.mdAll,
            border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
          ),
          child: ClipRRect(
            borderRadius: AppRadii.mdAll,
            child: Column(
              children: <Widget>[
                _option(
                  InterestOwnerAction.keep,
                  Icons.schedule,
                  'Keep as overdue',
                  'Default. Stays due and shows in the overdue tracker.',
                ),
                _option(
                  InterestOwnerAction.waive,
                  Icons.remove_circle_outline,
                  'Waive',
                  'Forgive this ${formatInr(unpaid)}. A reason is required.',
                ),
                _option(
                  InterestOwnerAction.capitalise,
                  Icons.add_circle_outline,
                  'Add to principal',
                  'Future interest charged on '
                      '${formatInr(principal + unpaid)}',
                ),
                _option(
                  InterestOwnerAction.defer,
                  Icons.flag_outlined,
                  'Defer to closing',
                  'Collect ${formatInr(unpaid)} when the loan is closed. '
                      'No interest on it.',
                  last: true,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('owner_action_note'),
          controller: _note,
          maxLength: 200,
          minLines: 2,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (String _) => setState(() => _gate.touch(_noteField)),
          decoration: InputDecoration(
            labelText: waive ? 'Reason (required)' : 'Reason or note',
            hintText: 'Why are you taking this action?',
            counterText: '',
            errorText: _gate.errorFor(errors, _noteField),
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            _error!,
            key: const ValueKey<String>('owner_action_error'),
            style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          key: const ValueKey<String>('owner_action_confirm'),
          onPressed: !_gate.canSave(errors)
              ? null
              : () => unawaited(_confirm()),
          child: busy
              ? const SizedBox.square(
                  dimension: AppSizes.iconSm,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.onPrimary,
                  ),
                )
              : const Text('Confirm'),
        ),
        const SizedBox(height: AppSpacing.sm),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              Icons.lock_outline,
              size: AppSizes.iconSm,
              color: AppColors.textSecondary,
            ),
            SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                'Owner only · recorded in Recent activity',
                style: AppTextStyles.bodySm,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _option(
    InterestOwnerAction value,
    IconData icon,
    String title,
    String body, {
    bool last = false,
  }) {
    final selected = _action == value;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      child: Material(
        color: selected ? AppColors.primarySubtle : AppColors.surface,
        child: InkWell(
          key: ValueKey<String>('owner_action_${value.name}'),
          onTap: _gate.saving ? null : () => setState(() => _action = value),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppSizes.minTouchTarget,
            ),
            decoration: BoxDecoration(
              border: last
                  ? null
                  : const Border(bottom: BorderSide(color: AppColors.border)),
            ),
            padding: AppInsets.cardCompact,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(icon, size: AppSizes.iconMd, color: AppColors.primary),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(title, style: AppTextStyles.titleMd),
                      Text(
                        body,
                        style: AppTextStyles.bodyMdTabular.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: AppSizes.iconMd,
                  color: selected ? AppColors.primary : AppColors.textTertiary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
