import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/step_flow.dart';
import '../../../../core/time/civil_date.dart';
import '../../../contracts/application/loan_label.dart' show frequencyLabel;
import '../../../contracts/presentation/widgets/loan_review_card.dart';
import '../../../../domain/activity/activity_builder.dart'
    show vaultAccountLabel;
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../../contracts/application/contract_draft.dart';
import '../../../contracts/application/contract_providers.dart';
import '../../../contracts/application/loan_number.dart';
import '../../../contracts/presentation/widgets/loan_amount_fields.dart';
import '../../../contracts/presentation/widgets/loan_schedule_fields.dart';
import '../../../contracts/presentation/widgets/loan_terms_controller.dart';
import '../../../vault/presentation/widgets/account_picker_field.dart';
import '../../application/rollover_providers.dart';
import '../../data/rollover_repository.dart';
import '../widgets/closing_contract_card.dart';
import '../widgets/rollover_settlement_card.dart';

/// `/contracts/{id}/rollover` (Stitch "6b. Rollover Breakdown"), owner
/// only: the closing contract, the new contract's terms, the settlement
/// (net cash handover) and the new schedule. On wider windows the form is
/// limited to the dialog width (560).
class RolloverScreen extends ConsumerStatefulWidget {
  const RolloverScreen({required this.contractId, super.key});

  final String contractId;

  @override
  ConsumerState<RolloverScreen> createState() => _RolloverScreenState();
}

/// FormGate field id of the settlement (net cash) check.
const String _netField = 'netCash';

class _RolloverScreenState extends ConsumerState<RolloverScreen> {
  LoanTermsController? _terms;
  bool _leaving = false;

  /// One error source for the new terms / settlement and Confirm. While
  /// saving it freezes the [ContractView] (the old loan turns rolled over
  /// in the local cache before the server ack).
  final FormGate _gate = FormGate();
  String? _error;

  /// The owner's Vault pick for the net cash payout (null = Cash).
  String? _accountId;

  @override
  void dispose() {
    _terms
      ?..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  /// Prefilled from the old contract's terms (sanctioned, installment,
  /// frequency, collection day(s), every N weeks); the upfront starts empty.
  LoanTermsController _termsFor(Contract c) => _terms ??= LoanTermsController(
    sanctioned: c.sanctioned,
    installment: c.installmentAmount,
    frequency: c.frequency,
    weekday: c.preferredWeekday,
    monthDay: c.preferredMonthDay,
    monthDays: c.scheduleMonthDays,
    everyNWeeks: c.everyNWeeks,
  )..addListener(_changed);

  void _leave(String message) {
    if (_leaving) return;
    _leaving = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(message)));
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.contract(widget.contractId));
      }
    });
  }

  /// The single error list: the new terms, then the settlement.
  List<FieldError> _errors(ContractDraft draft, RolloverQuote quote) =>
      <FieldError>[
        ...draft.errors,
        if (!quote.isValid) FieldError(_netField, quote.error ?? ''),
      ];

  void _failed(String message) {
    if (!mounted) return;
    setState(() {
      _gate.failed();
      _error = message;
    });
  }

  Future<void> _confirm(
    ContractView view,
    ContractDraft draft,
    RolloverQuote quote,
  ) async {
    final ok = _gate.trySubmit(
      _errors(draft, quote),
      freeze: view,
      revealIn: context,
    );
    setState(() => _error = null);
    if (!ok) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final router = GoRouter.of(context);
    try {
      final r = await ref
          .read(rolloverActionsProvider)
          .rollover(view: view, draft: draft, accountId: _accountId);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            r.outcome == WriteOutcome.queued
                ? 'Saved · will sync'
                : 'Rolled over · ${formatInr(quote.netCash)} handed over',
          ),
        ),
      );
      if (mounted) {
        setState(_gate.succeeded);
        unawaited(router.pushReplacement(AppRoutes.contract(r.id)));
      }
    } on AppFailure catch (f) {
      _failed(f.userMessage);
    } on Object {
      _failed(const UnknownFailure(null).userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(currentRoleProvider) == Role.collector) {
      _leave('Only owners can roll over loans.');
      return const Scaffold(body: SizedBox.shrink());
    }
    // Keeps the company doc and the cached contracts (the loan number
    // inputs) loaded for the submit.
    ref.watch(nextLoanNoPreviewBaseProvider);
    final async = ref.watch(contractViewProvider(widget.contractId));
    // Frozen while saving: never re-validate against our own pending write.
    final view = _gate.frozenOr<ContractView?>(async.value);
    if (view == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Rollover')),
        body: async.isLoading
            ? const Center(child: CircularProgressIndicator())
            : const EmptyState(
                title: 'Loan not found',
                message:
                    'It may have been removed or you no longer have '
                    'access.',
                icon: Icons.search_off,
              ),
      );
    }
    if (!view.contract.isActive) {
      return Scaffold(
        appBar: AppBar(title: const Text('Rollover')),
        body: const EmptyState(
          key: ValueKey<String>('rollover_not_active'),
          title: 'This loan is not active',
          message: 'Only an active loan can be rolled over.',
          icon: Icons.lock_outline,
        ),
      );
    }
    return _page(view);
  }

  final GlobalKey<StepFlowState> _flow = GlobalKey<StepFlowState>();

  void _edit(String page) =>
      _flow.currentState?.goTo(page, returnToReview: true);

  Widget _page(ContractView view) {
    final today = ref.watch(todayProvider);
    final c = view.contract;
    final terms = _termsFor(c);
    final draft = terms.draft(today);
    final quote = computeRollover(
      oldProjection: view.projection,
      newSanctioned: draft.sanctioned ?? Money.zero,
      upfrontMode: draft.upfrontMode,
      upfrontInput: draft.upfrontInput ?? 0,
    );
    final errors = _errors(draft, quote);
    // A negative handover shows at once; any other settlement error once
    // Next or Save revealed it.
    String? netError(bool show) => quote.netCash.isNegative
        ? quote.error
        : (show ? _netErrorOf(errors) : null);
    final firstName = c.borrowerName.split(' ').first;
    final outflow = _outflowLine(draft, quote);
    return StepFlow(
      key: _flow,
      flowKey: 'rollover',
      appBarTitle: 'Roll over ${loanName(c)}',
      maxWidth: AppSizes.dialogMaxWidth,
      gate: _gate,
      errors: errors,
      submitLabel: 'Confirm rollover',
      submitKey: const ValueKey<String>('rollover_confirm'),
      submitError: _error,
      onSubmit: () => unawaited(_confirm(view, draft, quote)),
      pages: <StepFlowPage>[
        StepFlowPage(
          id: 'old',
          title: '${loanName(c)} closes',
          builder: (BuildContext ctx, bool _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ClosingContractCard(projection: view.projection),
              const SizedBox(height: AppSpacing.md),
              DecoratedBox(
                key: const ValueKey<String>('rollover_old_note'),
                decoration: const BoxDecoration(
                  color: AppColors.primarySubtle,
                  borderRadius: AppRadii.mdAll,
                ),
                child: Padding(
                  padding: AppInsets.cardCompact,
                  child: Text(
                    'The ${formatInr(view.projection.outstanding)} still '
                    'owed is settled from the new loan.',
                    style: AppTextStyles.bodyMdTabular,
                  ),
                ),
              ),
            ],
          ),
        ),
        StepFlowPage(
          id: 'terms',
          title: 'New loan amount',
          catchAll: true,
          fields: const <String>{
            LedgerFields.sanctioned,
            LedgerFields.upfrontInput,
            _netField,
          },
          footerLine: outflow,
          builder: (BuildContext ctx, bool show) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              LoanAmountFields(
                terms: terms,
                draft: draft,
                showAllErrors: show,
                sanctionedLabel: 'New sanctioned amount',
              ),
              const SizedBox(height: AppSpacing.md),
              RolloverSettlementCard(
                newSanctioned: draft.sanctioned ?? Money.zero,
                upfront: quote.newUpfront,
                oldOutstanding: quote.settledOldOutstanding,
                oldLoanNo: c.loanNo,
                error: netError(show),
              ),
              // Owners with a Vault, only when cash is handed over (E-1).
              if (quote.netCash.isPositive)
                AccountPickerField(
                  type: TxType.disbursement,
                  picked: _accountId,
                  enabled: !_gate.saving,
                  onPicked: (String id) => setState(() => _accountId = id),
                  outflow: quote.netCash,
                  outflowOn: draft.disbursedOn,
                ),
            ],
          ),
        ),
        StepFlowPage(
          id: 'schedule',
          title: 'When will $firstName pay?',
          fields: const <String>{
            LedgerFields.installmentAmount,
            LedgerFields.installmentCount,
            LedgerFields.preferredWeekday,
            LedgerFields.preferredMonthDay,
            LedgerFields.scheduleMonthDays,
            LedgerFields.everyNWeeks,
            LedgerFields.firstDueDate,
          },
          footerLine: outflow,
          builder: (BuildContext ctx, bool show) => LoanScheduleFields(
            terms: terms,
            draft: draft,
            today: today,
            showAllErrors: show,
          ),
        ),
        StepFlowPage(
          id: 'review',
          title: 'Check and roll over',
          footerLine: outflow,
          builder: (BuildContext ctx, bool _) => _review(view, draft, quote),
        ),
      ],
    );
  }

  /// The settlement error once revealed (a FormGate field that is not a
  /// text input, so it is read straight from the list).
  String? _netErrorOf(List<FieldError> errors) {
    for (final e in errors) {
      if (e.field == _netField) return e.message;
    }
    return null;
  }

  Widget _review(ContractView view, ContractDraft draft, RolloverQuote quote) {
    final c = view.contract;
    final edit = _gate.saving ? null : _edit;
    final rows = draft.schedule;
    // The picker shows only when cash is handed over; so does this row.
    final account = quote.netCash.isPositive
        ? shownPickerAccount(ref, type: TxType.disbursement, picked: _accountId)
        : null;
    final label = AppTextStyles.labelMd.copyWith(
      color: AppColors.textSecondary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Handed over today', style: label),
        Text(
          formatInr(quote.netCash.isNegative ? Money.zero : quote.netCash),
          key: const ValueKey<String>('review_net'),
          style: AppTextStyles.currencyDisplayTabular,
        ),
        const SizedBox(height: AppSpacing.md),
        LoanReviewCard(
          title: 'Old loan closes',
          rows: <(String, String?)>[
            ('Loan', loanName(c)),
            ('Settled', formatInr(quote.settledOldOutstanding)),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        LoanReviewCard(
          title: 'New loan',
          rows: <(String, String?)>[
            ('Sanctioned', formatInr(draft.sanctioned ?? Money.zero)),
            ('Upfront interest', formatInr(quote.newUpfront)),
            ('Settles old loan', formatInr(quote.settledOldOutstanding)),
            ('Handed over', formatInr(quote.netCash)),
            if (account != null) ('Paid out from', vaultAccountLabel(account)),
          ],
          onEdit: edit == null ? null : () => _edit('terms'),
        ),
        const SizedBox(height: AppSpacing.md),
        LoanReviewCard(
          title: 'Schedule',
          rows: <(String, String?)>[
            ('Frequency', frequencyLabel(draft.frequency)),
            (
              'Installment',
              draft.installmentAmount == null
                  ? null
                  : formatInr(draft.installmentAmount!),
            ),
            ('Installments', rows == null ? null : '${rows.length}'),
            (
              'First due',
              rows == null || rows.isEmpty
                  ? null
                  : formatCivilDate(rows.first.dueDate),
            ),
          ],
          onEdit: edit == null ? null : () => _edit('schedule'),
        ),
      ],
    );
  }

  /// The running outflow line (key `rollover_outflow`).
  Widget _outflowLine(ContractDraft draft, RolloverQuote quote) {
    final cycles = draft.cycles;
    final inst = draft.installmentAmount;
    final net = quote.netCash.isNegative ? Money.zero : quote.netCash;
    return Text(
      'Outflow ${formatInr(net)}'
      '${cycles != null && inst != null ? ' · $cycles × ${formatInr(inst)}' : ''}',
      key: const ValueKey<String>('rollover_outflow'),
      style: AppTextStyles.labelLgTabular,
    );
  }
}
