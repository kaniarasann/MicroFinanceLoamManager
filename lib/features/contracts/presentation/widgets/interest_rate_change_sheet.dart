import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/firebase/write_outcome.dart';
import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../application/contract_providers.dart';
import '../../application/interest_labels.dart';
import '../../application/loan_label.dart';

/// Owner only (Stitch 11e): change an interest loan's rate from the next
/// period onwards (never the running one). A bottom sheet on phones, a
/// dialog (max 560) on wider windows. Resolves to true when recorded.
Future<bool?> showInterestRateChangeSheet(
  BuildContext context, {
  required ContractView view,
}) => showAdaptiveSheet<bool>(
  context,
  (BuildContext _) => InterestRateChangeSheet(view: view),
);

class InterestRateChangeSheet extends ConsumerStatefulWidget {
  const InterestRateChangeSheet({required this.view, super.key});

  final ContractView view;

  @override
  ConsumerState<InterestRateChangeSheet> createState() =>
      _InterestRateChangeSheetState();
}

/// FormGate field id of the new rate.
const String _rateField = 'rate';

class _InterestRateChangeSheetState
    extends ConsumerState<InterestRateChangeSheet> {
  final TextEditingController _rate = TextEditingController();
  final TextEditingController _note = TextEditingController();
  CivilDate? _from;
  String? _error;

  /// One error source for the new rate and Confirm. While saving it freezes
  /// "today" (the effective-from choices and the baseline rate read it).
  final FormGate _gate = FormGate();

  List<FieldError> _errors(int? bps, int currentBps) => <FieldError>[
    if (rateChangeError(bps, currentBps: currentBps) case final String e)
      FieldError(_rateField, e),
  ];

  @override
  void dispose() {
    _rate.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _confirm(
    CivilDate from,
    int bps,
    CivilDate today,
    List<FieldError> errors,
  ) async {
    final ok = _gate.trySubmit(errors, freeze: today, revealIn: context);
    setState(() {
      if (ok) _error = null;
    });
    if (!ok) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final note = _note.text.trim();
    try {
      final r = await ref
          .read(contractEventActionsProvider)
          .changeRate(
            view: widget.view,
            effectiveFrom: from,
            newRateBps: bps,
            note: note.isEmpty ? null : note,
          );
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            r.outcome == WriteOutcome.queued
                ? 'Saved · will sync'
                : 'Rate changed',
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
    final today = _gate.frozenOr(ref.watch(todayProvider));
    final view = widget.view;
    final c = view.contract;
    final ip = view.interest;
    final per = ratePeriodNoun(c);
    final choices = interestRateChangeDates(c, today);
    final from = _from ?? choices.first;
    // The rate that would otherwise apply on the chosen date (the preview's
    // "instead of" baseline).
    final current = ip?.rateBpsFor(from) ?? c.interestRateBps ?? 0;
    // The header shows the running period's rate, plus the next scheduled
    // change when one is recorded.
    final running = ip == null
        ? c.interestRateBps ?? 0
        : ip.rateBpsFor(ip.currentPeriodDue);
    final upcoming = ip?.upcomingRateChange;
    final header =
        'Current ${ratePercentFixed(running)} per $per'
        '${upcoming == null ? '' : ' · ${ratePercentFixed(upcoming.$2)} '
                  'from ${formatCivilDateDayMonth(upcoming.$1)}'}';
    final bps = parseRateBps(_rate.text);
    final errors = _errors(bps, current);
    final principal = ip?.principalOutstanding ?? c.sanctioned;
    final canSubmit = _gate.canSave(errors) && ip != null;
    final busy = _gate.saving;
    return Column(
      key: const ValueKey<String>('rate_change_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Text('Change interest rate', style: AppTextStyles.headlineSm),
        Text(
          '${c.borrowerName} · ${loanLabel(c.loanNo)}',
          style: AppTextStyles.bodyMdTabular.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.primarySubtle,
            borderRadius: AppRadii.baseAll,
          ),
          child: Padding(
            padding: AppInsets.banner,
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.percent,
                  size: AppSizes.iconMd,
                  color: AppColors.primary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    header,
                    key: const ValueKey<String>('rate_current'),
                    style: AppTextStyles.bodyMdTabular,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('rate_new'),
          controller: _rate,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: AppTextStyles.bodyLgTabular,
          onChanged: (String _) => setState(() => _gate.touch(_rateField)),
          decoration: InputDecoration(
            labelText: 'New rate per $per',
            hintText: '1.50',
            suffixText: '%',
            errorText: _gate.errorFor(errors, _rateField),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Effective from',
          style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final (i, d) in choices.indexed)
              ChoiceChip(
                key: ValueKey<String>('rate_from_$i'),
                label: Text(
                  '${formatCivilDateWithWeekday(d)}'
                  '${i == 0 ? ' · next period' : ''}',
                  style: AppTextStyles.labelMdTabular,
                ),
                selected: d == from,
                onSelected: busy ? null : (bool _) => setState(() => _from = d),
              ),
          ],
        ),
        if (bps != null && errors.isEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _Preview(
            from: from,
            next: Money(interestForPeriodPaise(bps, principal.paise)),
            before: Money(interestForPeriodPaise(current, principal.paise)),
            principal: principal,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('rate_note'),
          controller: _note,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Note (optional)',
            hintText: 'Reason for the change',
            counterText: '',
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        const Row(
          children: <Widget>[
            Icon(
              Icons.info_outline,
              size: AppSizes.iconSm,
              color: AppColors.textSecondary,
            ),
            SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                'Past periods keep their rate',
                style: AppTextStyles.bodySm,
              ),
            ),
          ],
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            _error!,
            key: const ValueKey<String>('rate_error'),
            style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          key: const ValueKey<String>('rate_confirm'),
          onPressed: canSubmit
              ? () => unawaited(_confirm(from, bps!, today, errors))
              : null,
          child: busy
              ? const SizedBox.square(
                  dimension: AppSizes.iconSm,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.onPrimary,
                  ),
                )
              : const Text('Confirm new rate'),
        ),
      ],
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.from,
    required this.next,
    required this.before,
    required this.principal,
  });

  final CivilDate from;
  final Money next;
  final Money before;
  final Money principal;

  @override
  Widget build(BuildContext context) {
    final down = next <= before;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.mdAll,
        border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
      ),
      child: Padding(
        padding: AppInsets.cardCompact,
        child: Row(
          children: <Widget>[
            Icon(
              down ? Icons.trending_down : Icons.trending_up,
              size: AppSizes.iconMd,
              color: down ? AppColors.collected : AppColors.upcoming,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Interest from ${formatCivilDateDayMonth(from)} '
                    '${formatInr(next)} instead of '
                    '${formatInr(before)}',
                    key: const ValueKey<String>('rate_preview'),
                    style: AppTextStyles.titleMdTabular,
                  ),
                  Text(
                    'Based on principal ${formatInr(principal)}',
                    style: AppTextStyles.bodySmTabular,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
