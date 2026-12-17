import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/currency_field.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/activity/activity_builder.dart'
    show promiseReasonLabel;
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../contracts/application/contract_providers.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/promise_providers.dart';
import '../../data/promise_repository.dart' show WriteOutcome;

/// Opens the promise form for [contractId] (Stitch P1 / P1x): a bottom
/// sheet on compact windows, a dialog (max 560) on wider ones. Resolves to
/// true when a promise was saved. Owners and collectors.
Future<bool?> showPromiseSheet(BuildContext context, String contractId) =>
    showAdaptiveSheet<bool>(
      context,
      (BuildContext _) => PromiseSheet(contractId: contractId),
    );

/// What the form validates against; frozen while a save is in flight (the
/// promise lands in the local cache first, and the live loan would then
/// already have an open promise).
final class _Ctx {
  _Ctx(this.view, this.promise, this.today);

  final ContractView view;
  final PromiseView? promise;
  final CivilDate today;
  final Map<CivilDate, Money> _caps = <CivilDate, Money>{};

  /// Overdue + due today (what is unpaid now).
  Money get due => promisableAmount(view.projection);

  /// The amount cap and default for [promisedOn]: everything unpaid by
  /// that date, so dues falling due before it are part of the promise.
  Money capFor(CivilDate promisedOn) =>
      _caps[promisedOn] ??= promisableThroughView(view, promisedOn);
}

/// "Promise to pay" (B-1): promised date (today..today + 7, default
/// tomorrow), amount (default and cap = overdue + due today), a required
/// reason (quick picks, free text required for Other) and "Save promise".
/// One error list from `validatePromise` (the repository's own source)
/// drives the field errors and the save gate (A-2).
class PromiseSheet extends ConsumerStatefulWidget {
  const PromiseSheet({required this.contractId, super.key});

  final String contractId;

  @override
  ConsumerState<PromiseSheet> createState() => _PromiseSheetState();
}

class _PromiseSheetState extends ConsumerState<PromiseSheet> {
  final TextEditingController _amountText = TextEditingController();
  final TextEditingController _reasonText = TextEditingController();
  final FormGate _gate = FormGate();
  Money? _amount;
  bool _prefilled = false;

  /// True once the amount is typed by hand; until then it follows the
  /// chosen date's total (`_Ctx.capFor`).
  bool _amountEdited = false;

  void _setAmount(Money m) {
    _amount = m;
    _amountText.text = formatInrPlain(m);
  }

  /// "Up to ₹X (…)": the date's cap, split into what is unpaid now and the
  /// dues falling due by [promisedOn].
  static String _capHelper(_Ctx ctx, CivilDate promisedOn) {
    final cap = ctx.capFor(promisedOn);
    final upcoming = cap - ctx.due;
    if (!upcoming.isPositive) {
      return 'Up to ${formatInr(cap)} (overdue + due today)';
    }
    return 'Up to ${formatInr(cap)} (overdue + due today '
        '${formatInr(ctx.due)}, + due by '
        '${formatCivilDateDayMonth(promisedOn)} ${formatInr(upcoming)})';
  }

  /// Days after today (0..7); null = tomorrow.
  int? _dayOffset;
  PromiseReason? _reason;
  String? _failure;

  @override
  void dispose() {
    _amountText.dispose();
    _reasonText.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  /// The single error source (shared with `PromiseRepository.record`).
  List<FieldError> _errors(_Ctx ctx, CivilDate promisedOn) => validatePromise(
    promisedOn: promisedOn,
    amount: _amount ?? Money.zero,
    due: ctx.capFor(promisedOn),
    reasonCode: _reason,
    reasonText: _reasonText.text,
    today: ctx.today,
  );

  /// Why no promise can be recorded on this loan now (null = it can).
  static String? _blocker(_Ctx ctx) {
    if (!ctx.view.contract.isActive) {
      return 'This loan is not active. A promise can only be recorded on '
          'an active loan.';
    }
    if (ctx.promise?.open != null) {
      return 'A promise is already open for this loan. It can be withdrawn '
          'from the loan page.';
    }
    if (!ctx.due.isPositive) {
      return 'Nothing is overdue or due today on this loan.';
    }
    return null;
  }

  Future<void> _save(
    _Ctx ctx,
    CivilDate promisedOn,
    List<FieldError> errors,
  ) async {
    final ok = _gate.trySubmit(errors, freeze: ctx, revealIn: context);
    setState(() {
      if (ok) _failure = null;
    });
    if (!ok) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final r = await ref
          .read(promiseActionsProvider)
          .record(
            view: ctx.view,
            openPromise: ctx.promise?.open,
            promisedOn: promisedOn,
            amount: _amount!,
            reasonCode: _reason!,
            reasonText: _reasonText.text,
          );
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            r.outcome == WriteOutcome.queued
                ? 'Saved · will sync'
                : 'Promise saved',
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
    final async = ref.watch(contractViewProvider(widget.contractId));
    final liveView = async.value;
    final live = liveView == null
        ? null
        : _Ctx(
            liveView,
            ref.watch(contractPromiseViewProvider(widget.contractId)),
            ref.watch(todayProvider),
          );
    final ctx = _gate.frozenOr<_Ctx?>(live);
    if (ctx == null) {
      return SizedBox(
        key: const ValueKey<String>('promise_sheet_loading'),
        height: AppSizes.emptyStateBadge * 2,
        child: Center(
          child: async.hasError
              ? const Text(
                  "Couldn't load this loan.",
                  style: AppTextStyles.bodyMd,
                )
              : const CircularProgressIndicator(),
        ),
      );
    }
    if (!_prefilled) {
      _prefilled = true;
      if (ctx.due.isPositive) {
        _setAmount(ctx.capFor(ctx.today.addDays(_dayOffset ?? 1)));
      }
    }
    final blocker = _blocker(ctx);
    return Column(
      key: const ValueKey<String>('promise_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _header(ctx),
        const SizedBox(height: AppSpacing.md),
        if (blocker != null) ...<Widget>[
          LedgerBanner(
            key: const ValueKey<String>('promise_blocked_note'),
            text: blocker,
            kind: StatusKind.neutral,
            icon: Icons.info_outline,
          ),
          const SizedBox(height: AppSpacing.lg),
          OutlinedButton(
            key: const ValueKey<String>('promise_blocked_close'),
            onPressed: _close,
            child: const Text('Close'),
          ),
        ] else
          ..._form(ctx),
      ],
    );
  }

  Widget _header(_Ctx ctx) {
    final c = ctx.view.contract;
    final overdue = ctx.view.projection.overdueAmount;
    final today = ctx.due - overdue;
    final parts = <String>[
      if (overdue.isPositive) 'Overdue ${formatInr(overdue)}',
      if (today.isPositive) 'due today ${formatInr(today)}',
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text('Promise to pay', style: AppTextStyles.headlineSm),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '${c.borrowerName} · ${loanName(c)}',
                style: AppTextStyles.bodyMdTabular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Due now ${formatInr(ctx.due)}',
                key: const ValueKey<String>('promise_due_now'),
                style: AppTextStyles.titleMdTabular,
              ),
              if (parts.length > 1)
                Text(parts.join(' + '), style: AppTextStyles.bodySmTabular),
            ],
          ),
        ),
        IconButton(
          key: const ValueKey<String>('promise_sheet_close'),
          tooltip: 'Close',
          onPressed: _gate.saving ? null : _close,
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }

  List<Widget> _form(_Ctx ctx) {
    final offset = _dayOffset ?? 1;
    final promisedOn = ctx.today.addDays(offset);
    final errors = _errors(ctx, promisedOn);
    final busy = _gate.saving;
    final dateError = _gate.errorFor(errors, LedgerFields.promisedOn);
    final reasonError = _gate.errorFor(errors, LedgerFields.reasonText);
    final other = _reason == PromiseReason.other;
    return <Widget>[
      Text(
        'Promised date',
        style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.sm),
      KeyedSubtree(
        key: _gate.anchor(LedgerFields.promisedOn),
        child: Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (var i = 0; i <= maxPromiseDays; i++)
              ChoiceChip(
                key: ValueKey<String>('promise_date_$i'),
                label: Text(
                  _dayLabel(ctx.today, i),
                  style: AppTextStyles.labelMdTabular,
                ),
                selected: offset == i,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: busy
                    ? null
                    : (bool _) => setState(() {
                        _dayOffset = i;
                        _gate.touch(LedgerFields.promisedOn);
                        // Follow the new date's total unless typed by hand.
                        if (!_amountEdited) {
                          _setAmount(ctx.capFor(ctx.today.addDays(i)));
                        }
                      }),
              ),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.xs),
      if (dateError != null)
        Text(
          dateError,
          key: const ValueKey<String>('promise_date_error'),
          style: AppTextStyles.bodySm.copyWith(color: AppColors.overdue),
        )
      else
        const Text(
          'Up to $maxPromiseDays days from today',
          style: AppTextStyles.bodySm,
        ),
      const SizedBox(height: AppSpacing.lg),
      CurrencyField(
        key: const ValueKey<String>('promise_amount'),
        controller: _amountText,
        label: 'Amount promised',
        enabled: !busy,
        helperText: _capHelper(ctx, promisedOn),
        errorText: _gate.errorFor(errors, LedgerFields.amount),
        onChanged: (Money? m) => setState(() {
          _amount = m;
          _amountEdited = true;
          _gate.touch(LedgerFields.amount);
        }),
      ),
      const SizedBox(height: AppSpacing.lg),
      Text(
        'Reason',
        style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.sm),
      KeyedSubtree(
        key: _gate.anchor(LedgerFields.reasonText),
        child: Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final r in PromiseReason.values)
              ChoiceChip(
                key: ValueKey<String>('promise_reason_${r.name}'),
                label: Text(promiseReasonLabel(r)),
                selected: _reason == r,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: busy
                    ? null
                    : (bool _) => setState(() {
                        _reason = r;
                        _gate.touch(LedgerFields.reasonText);
                      }),
              ),
          ],
        ),
      ),
      if (reasonError != null && _reason == null) ...<Widget>[
        const SizedBox(height: AppSpacing.xs),
        Text(
          reasonError,
          key: const ValueKey<String>('promise_reason_error'),
          style: AppTextStyles.bodySm.copyWith(color: AppColors.overdue),
        ),
      ],
      const SizedBox(height: AppSpacing.md),
      TextField(
        key: const ValueKey<String>('promise_reason_text'),
        controller: _reasonText,
        enabled: !busy,
        maxLength: maxPromiseText,
        maxLengthEnforcement: MaxLengthEnforcement.none,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (String _) =>
            setState(() => _gate.touch(LedgerFields.reasonText)),
        decoration: InputDecoration(
          labelText: other ? 'Reason (required)' : 'Details (optional)',
          hintText: other ? 'e.g. Shop closed this week' : null,
          errorText: _reason == null ? null : reasonError,
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        "You'll get a reminder on ${formatCivilDateDayMonth(promisedOn)} on "
        'this phone. No message is sent to the borrower.',
        key: const ValueKey<String>('promise_reminder_note'),
        style: AppTextStyles.bodySmTabular,
      ),
      if (_failure != null) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        LedgerBanner(
          key: const ValueKey<String>('promise_failure'),
          text: _failure!,
          kind: StatusKind.overdue,
          icon: Icons.error_outline,
        ),
      ],
      const SizedBox(height: AppSpacing.lg),
      FilledButton(
        key: const ValueKey<String>('promise_save'),
        onPressed: busy
            ? null
            : () => unawaited(_save(ctx, promisedOn, errors)),
        child: Text(busy ? 'Saving…' : 'Save promise'),
      ),
    ];
  }

  /// "Today", "Tomorrow", then "Wed 6 Dec".
  static String _dayLabel(CivilDate today, int offset) => switch (offset) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => () {
      final d = today.addDays(offset);
      return '${civilWeekdayShortName(d.weekday)} '
          '${formatCivilDateDayMonth(d)}';
    }(),
  };
}
