import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../domain/models/models.dart';
import '../../../attachments/application/attachment_providers.dart'
    show AttachmentActions, PreparedAttachment, attachmentActionsProvider;
import '../../../attachments/presentation/widgets/pending_attachments_field.dart';
import '../../../borrowers/application/borrower_providers.dart';
import '../../../borrowers/presentation/widgets/reliability_summary_card.dart';
import '../../../company/application/company_providers.dart';
import '../../application/contract_draft.dart';
import '../../application/contract_providers.dart';
import '../../application/interest_loan_draft.dart';
import '../../application/loan_number.dart';
import '../../data/contract_repository.dart';
import '../../../vault/presentation/widgets/account_picker_field.dart';
import '../widgets/borrower_card.dart';
import '../widgets/contract_kind_toggle.dart';
import '../widgets/interest_schedule_fields.dart';
import '../widgets/interest_terms_fields.dart';
import '../widgets/loan_amount_fields.dart';
import '../widgets/loan_kind_toggle.dart';
import '../../../../domain/ledger/loan_name.dart';
import '../widgets/loan_name_field.dart';
import '../widgets/loan_schedule_fields.dart';
import '../widgets/loan_summary_card.dart';
import '../widgets/loan_terms_controller.dart';

/// FormGate field id of the borrower picker.
const String _borrowerField = 'borrower';

/// Purpose tags offered on the form.
const List<String> loanPurposes = <String>[
  'Business',
  'Shop stock',
  'Agriculture',
  'Education',
  'Medical',
  'Personal',
];

/// Helper under "Add attachment" on the New / Existing loan forms.
const String loanAttachmentsHelper =
    'Signed agreement, promissory note or cash handover photo. They upload '
    'when you are online.';

/// `/contracts/new?borrowerId=`: create and disburse a loan (Stitch
/// "4. Create New Loan Contract", and "11a. New loan — Interest per
/// period" for interest loans). Owner only; collectors are sent away.
class CreateContractScreen extends ConsumerStatefulWidget {
  const CreateContractScreen({this.borrowerId, super.key});

  final String? borrowerId;

  @override
  ConsumerState<CreateContractScreen> createState() =>
      _CreateContractScreenState();
}

class _CreateContractScreenState extends ConsumerState<CreateContractScreen> {
  late String? _borrowerId = widget.borrowerId;
  final LoanTermsController _terms = LoanTermsController();
  final TextEditingController _guarantor = TextEditingController();
  final TextEditingController _notes = TextEditingController();
  final TextEditingController _name = TextEditingController();

  String? _purpose;
  ContractKind _kind = ContractKind.upfront;
  bool _leaving = false;

  /// One error source for the borrower / terms and Save (see [_errors]).
  final FormGate _gate = FormGate();
  String? _error;

  /// The owner's Vault pick for the payout (null = untouched: Cash).
  String? _accountId;

  /// Agreement photos / PDFs picked before saving (written in the
  /// contract's batch; discarded if the form is abandoned).
  List<PreparedAttachment> _files = const <PreparedAttachment>[];
  late final AttachmentActions _attachments;

  @override
  void initState() {
    super.initState();
    _attachments = ref.read(attachmentActionsProvider);
    _terms.addListener(_changed);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    if (_files.isNotEmpty) unawaited(_attachments.discardPrepared(_files));
    _terms
      ..removeListener(_changed)
      ..dispose();
    _guarantor.dispose();
    _notes.dispose();
    _name.dispose();
    super.dispose();
  }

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
        context.go(AppRoutes.home);
      }
    });
  }

  Future<LedgerWriteResult> _createInterest(
    Borrower borrower,
    InterestLoanDraft d,
  ) {
    final anchors = d.anchors;
    return ref
        .read(contractActionsProvider)
        .createInterestLoan(
          borrower: borrower,
          sanctioned: d.sanctioned!,
          interestRateBps: d.interestRateBps!,
          repaymentStyle: d.repaymentStyle,
          frequency: d.frequency,
          firstDueDate: d.firstDueDate,
          disbursedOn: d.disbursedOn,
          feeMode: d.feeMode,
          feeInput: d.feeInput ?? 0,
          principalPerPeriod: d.isFixed ? d.principalPerPeriod : null,
          preferredWeekday: anchors.weekday,
          preferredMonthDay: anchors.monthDay,
          scheduleMonthDays: anchors.monthDays,
          everyNWeeks: anchors.everyNWeeks,
          guarantor: _guarantor.text,
          notes: _notes.text,
          purpose: _purpose,
          name: _name.text,
          accountId: _accountId,
          attachments: _files,
        );
  }

  /// The single error list: the borrower, then the loan terms of the
  /// selected kind. The fields paint from the same drafts; Save is gated on
  /// this list.
  List<FieldError> _errors(
    ContractDraft draft,
    InterestLoanDraft interest,
    Borrower? borrower,
  ) => <FieldError>[
    if (borrower == null)
      const FieldError(_borrowerField, 'Choose a borrower.'),
    ...(_kind == ContractKind.interest ? interest.errors : draft.errors),
  ];

  void _failed(String message) {
    if (!mounted) return;
    setState(() {
      _gate.failed();
      _error = message;
    });
  }

  Future<void> _submit(
    ContractDraft draft,
    InterestLoanDraft interest,
    Borrower? borrower,
  ) async {
    final ok = _gate.trySubmit(
      _errors(draft, interest, borrower),
      freeze: borrower,
      revealIn: context,
    );
    setState(() => _error = null);
    if (!ok || borrower == null) return;
    final isInterest = _kind == ContractKind.interest;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final router = GoRouter.of(context);
    final net = isInterest ? interest.netDisbursed : draft.netDisbursed;
    try {
      final r = isInterest
          ? await _createInterest(borrower, interest)
          : await ref
                .read(contractActionsProvider)
                .create(
                  borrower: borrower,
                  draft: draft,
                  guarantor: _guarantor.text,
                  notes: _notes.text,
                  purpose: _purpose,
                  name: _name.text,
                  accountId: _accountId,
                  attachments: _files,
                );
      // Saved with the contract: nothing left to discard.
      _files = const <PreparedAttachment>[];
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            r.outcome == WriteOutcome.queued
                ? 'Saved · will sync'
                : 'Loan created · ${formatInr(net)} disbursed',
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
    final role = ref.watch(currentRoleProvider);
    if (role == Role.collector) {
      _leave('Only owners can create loans.');
      return const Scaffold(body: SizedBox.shrink());
    }
    // Keeps the company doc and the cached contracts (the loan number
    // inputs) loaded for the submit.
    final nextLoanNo = ref.watch(nextLoanNoPreviewBaseProvider) + 1;
    final today = ref.watch(todayProvider);
    final draft = _terms.draft(today);
    final interest = _terms.interestDraft(today);
    final isInterest = _kind == ContractKind.interest;
    final id = _borrowerId;
    final borrower = _gate.frozenOr<Borrower?>(
      id == null ? null : ref.watch(borrowerProvider(id)).value,
    );
    final errors = _errors(draft, interest, borrower);
    final margin = WindowSize.of(context).margin;

    return Scaffold(
      appBar: AppBar(title: const Text('New loan contract')),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSizes.formMaxWidth),
            child: ListView(
              key: const ValueKey<String>('create_contract_form'),
              padding: EdgeInsets.fromLTRB(
                margin,
                AppSpacing.md,
                margin,
                AppSpacing.xl,
              ),
              children: <Widget>[
                LoanKindToggle(
                  selected: LoanKind.newLoan,
                  onChanged: (LoanKind _) => context.pushReplacement(
                    AppRoutes.onboardContract(borrowerId: _borrowerId),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                ContractKindToggle(
                  selected: _kind,
                  onChanged: (ContractKind k) => setState(() => _kind = k),
                ),
                const SizedBox(height: AppSpacing.md),
                KeyedSubtree(
                  key: _gate.anchor(_borrowerField),
                  child: BorrowerCard(
                    borrower: borrower,
                    loading: id != null && borrower == null,
                    errorText: _gate.errorFor(errors, _borrowerField),
                    onPicked: (String picked) =>
                        setState(() => _borrowerId = picked),
                  ),
                ),
                // Advisory only (D-4): never part of the form's errors.
                if (borrower != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  ReliabilitySummaryCard(
                    key: ValueKey<String>('reliability_${borrower.id}'),
                    borrowerId: borrower.id,
                    borrowerName: borrower.name,
                    onViewDetails: () => unawaited(
                      context.push<void>(AppRoutes.borrower(borrower.id)),
                    ),
                  ),
                ],
                if (isInterest) ...<Widget>[
                  _step('Step 1', 'Principal & interest'),
                  InterestTermsFields(
                    terms: _terms,
                    draft: interest,
                    showAllErrors: _gate.submitted,
                  ),
                  // Owners with a Vault only (E-1); defaults to Cash.
                  AccountPickerField(
                    type: TxType.disbursement,
                    picked: _accountId,
                    enabled: !_gate.saving,
                    onPicked: (String id) => setState(() => _accountId = id),
                    outflow: interest.netDisbursed,
                    outflowOn: interest.disbursedOn,
                  ),
                  _step('Step 2', 'Repayment schedule'),
                  InterestScheduleFields(
                    terms: _terms,
                    draft: interest,
                    today: today,
                  ),
                ] else ...<Widget>[
                  _step('Step 1', 'Sanctioned principal'),
                  LoanAmountFields(
                    terms: _terms,
                    draft: draft,
                    showAllErrors: _gate.submitted,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  LoanSummaryCard(
                    sanctioned: draft.sanctioned ?? Money.zero,
                    upfront: draft.upfront,
                    net: draft.netDisbursed,
                  ),
                  // Owners with a Vault only (E-1); defaults to Cash.
                  AccountPickerField(
                    type: TxType.disbursement,
                    picked: _accountId,
                    enabled: !_gate.saving,
                    onPicked: (String id) => setState(() => _accountId = id),
                    outflow: draft.netDisbursed,
                    outflowOn: draft.disbursedOn,
                  ),
                  _step('Step 2', 'Recovery schedule'),
                  LoanScheduleFields(
                    terms: _terms,
                    draft: draft,
                    today: today,
                    showAllErrors: _gate.submitted,
                    showTenureField: true,
                  ),
                ],
                _step('Optional', 'Agreement & security'),
                LoanNameField(
                  controller: _name,
                  defaultName: defaultLoanName(
                    nextLoanNo,
                    (isInterest ? interest.sanctioned : draft.sanctioned) ??
                        Money.zero,
                  ),
                  enabled: !_gate.saving,
                  onChanged: (String _) => setState(() {}),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  key: const ValueKey<String>('guarantor_field'),
                  controller: _guarantor,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 80,
                  decoration: const InputDecoration(
                    labelText: 'Guarantor (optional)',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text('Purpose', style: _label),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: <Widget>[
                    for (final p in loanPurposes)
                      ChoiceChip(
                        key: ValueKey<String>('purpose_$p'),
                        label: Text(p),
                        selected: _purpose == p,
                        onSelected: (bool on) =>
                            setState(() => _purpose = on ? p : null),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  key: const ValueKey<String>('notes_field'),
                  controller: _notes,
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                PendingAttachmentsField(
                  files: _files,
                  enabled: !_gate.saving,
                  parentKind: AttachmentParentKind.contract,
                  helperText: loanAttachmentsHelper,
                  onChanged: (List<PreparedAttachment> f) =>
                      setState(() => _files = f),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: _footer(draft, interest, borrower),
    );
  }

  static final TextStyle _label = AppTextStyles.labelMd.copyWith(
    color: AppColors.textSecondary,
  );

  Widget _step(String step, String title) => Padding(
    padding: AppInsets.sectionHeader,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(step, style: _label),
        Text(title, style: AppTextStyles.headlineSm),
      ],
    ),
  );

  Widget _footer(
    ContractDraft draft,
    InterestLoanDraft interest,
    Borrower? borrower,
  ) {
    final String outflow;
    if (_kind == ContractKind.interest) {
      final first = interest.isValid ? interest.preview(count: 1) : null;
      outflow =
          'Outflow ${formatInr(interest.netDisbursed)}'
          '${first == null || first.isEmpty ? '' : ' · first due ${formatInr(first.first.total)}'}';
    } else {
      final cycles = draft.cycles;
      final inst = draft.installmentAmount;
      final schedule = draft.schedule;
      final String rows;
      if (schedule != null && scheduleBreakdown(schedule) != null) {
        // A last row that differs: "6 × ₹20,000 + last ₹30,000" (tenure) or
        // "7 × ₹20,000 + last ₹10,000" (blank, smaller remainder).
        rows =
            ' · ${schedule.length - 1} × ${formatInr(schedule.first.amount)}'
            ' + last ${formatInr(schedule.last.amount)}';
      } else if (cycles != null && inst != null) {
        rows = ' · $cycles × ${formatInr(inst)}';
      } else {
        rows = '';
      }
      outflow = 'Outflow ${formatInr(draft.netDisbursed)}$rows';
    }
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: AppInsets.cardCompact,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                outflow,
                key: const ValueKey<String>('outflow_line'),
                style: AppTextStyles.labelLgTabular,
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  _error!,
                  key: const ValueKey<String>('create_contract_error'),
                  style: AppTextStyles.bodyMd.copyWith(
                    color: AppColors.overdue,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              FilledButton(
                key: const ValueKey<String>('create_contract_submit'),
                onPressed: _gate.saving
                    ? null
                    : () => unawaited(_submit(draft, interest, borrower)),
                child: _gate.saving
                    ? const SizedBox.square(
                        dimension: AppSizes.iconSm,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onPrimary,
                        ),
                      )
                    : const Text('Create & disburse loan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
