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
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/step_flow.dart';
import '../../../../core/phone/indian_phone.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../domain/activity/activity_builder.dart'
    show vaultAccountLabel;
import '../../../../domain/ledger/onboarding.dart' show earliestNewLoanStart;
import '../../../../domain/ledger/validators.dart' show LedgerFields;
import '../../application/loan_label.dart' show frequencyLabel;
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
import '../widgets/contract_kind_choice.dart';
import '../widgets/date_field.dart';
import '../widgets/interest_schedule_fields.dart';
import '../widgets/interest_terms_fields.dart';
import '../widgets/loan_amount_fields.dart';
import '../widgets/loan_review_card.dart';
import '../widgets/loan_type_choice.dart';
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

  /// Something was typed or picked past page 1 (switching to Existing loan
  /// would lose it).
  bool get _typedAnything =>
      <TextEditingController>[
        _terms.sanctioned,
        _terms.upfrontFlat,
        _terms.upfrontPct,
        _terms.installment,
        _terms.rate,
        _terms.principalPerPeriod,
        _terms.tenure,
        _guarantor,
        _notes,
        _name,
      ].any((TextEditingController c) => c.text.trim().isNotEmpty) ||
      _purpose != null ||
      _files.isNotEmpty;

  bool get _detailsEmpty =>
      _name.text.trim().isEmpty &&
      _guarantor.text.trim().isEmpty &&
      _notes.text.trim().isEmpty &&
      _purpose == null &&
      _files.isEmpty;

  /// Page 1 "Existing loan": the onboarding flow, for the same borrower.
  Future<void> _switchToExisting() async {
    if (_typedAnything) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (BuildContext c) => AlertDialog(
          key: const ValueKey<String>('switch_loan_type_dialog'),
          title: const Text('Switch to Existing loan?'),
          content: const Text(
            'The amounts and dates you entered will be cleared.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              key: const ValueKey<String>('switch_loan_type_confirm'),
              onPressed: () => Navigator.of(c).pop(true),
              child: const Text('Switch'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (!mounted) return;
    context.pushReplacement(AppRoutes.onboardContract(borrowerId: _borrowerId));
  }

  final GlobalKey<StepFlowState> _flow = GlobalKey<StepFlowState>();

  /// The borrower page shows on its own after "Change".
  bool _pickBorrower = false;

  void _edit(String page) =>
      _flow.currentState?.goTo(page, returnToReview: true);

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
    final async = id == null ? null : ref.watch(borrowerProvider(id));
    final borrower = _gate.frozenOr<Borrower?>(async?.value);
    // A preset id that no longer resolves (deleted, other company).
    final missing = async != null && async.hasValue && async.value == null;
    final errors = _errors(draft, interest, borrower);
    final saving = _gate.saving;
    final firstName = borrower?.name.split(' ').first ?? 'the borrower';
    final outflow = _outflowLine(draft, interest);
    final net = isInterest ? interest.netDisbursed : draft.netDisbursed;

    return StepFlow(
      key: _flow,
      flowKey: 'new_loan',
      appBarTitle: 'Add loan',
      gate: _gate,
      errors: errors,
      submitLabel: 'Create & disburse ${formatInr(net)}',
      submitKey: const ValueKey<String>('create_contract_submit'),
      submitError: _error,
      onSubmit: () => unawaited(_submit(draft, interest, borrower)),
      pages: <StepFlowPage>[
        StepFlowPage(
          id: 'type',
          title: 'Is this a new loan or one you already gave?',
          builder: (BuildContext c, bool _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              LoanTypeChoice(
                selected: LoanKind.newLoan,
                borrower: borrower,
                enabled: !saving,
                onChangeBorrower: () {
                  setState(() => _pickBorrower = true);
                  _flow.currentState?.goTo('borrower');
                },
                onChanged: (LoanKind _) => unawaited(_switchToExisting()),
              ),
              // The borrower page is skipped from a profile, so the
              // advisory score shows here too.
              if (borrower != null && !_borrowerPageShown(missing))
                ..._reliability(borrower),
            ],
          ),
        ),
        StepFlowPage(
          id: 'borrower',
          title: 'Who is borrowing?',
          fields: const <String>{_borrowerField},
          visible: _borrowerPageShown(missing),
          builder: (BuildContext c, bool _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              KeyedSubtree(
                key: _gate.anchor(_borrowerField),
                child: BorrowerCard(
                  borrower: borrower,
                  loading: async != null && !async.hasValue,
                  errorText: _gate.errorFor(errors, _borrowerField),
                  onPicked: (String picked) =>
                      setState(() => _borrowerId = picked),
                ),
              ),
              if (borrower != null) ..._reliability(borrower),
            ],
          ),
        ),
        StepFlowPage(
          id: 'kind',
          title: 'How will interest be charged?',
          builder: (BuildContext c, bool _) => ContractKindChoice(
            selected: _kind,
            enabled: !saving,
            onChanged: (ContractKind k) => setState(() => _kind = k),
          ),
        ),
        StepFlowPage(
          id: 'amount',
          title: 'How much are you lending?',
          catchAll: true,
          fields: const <String>{
            LedgerFields.sanctioned,
            LedgerFields.upfrontInput,
            LedgerFields.interestRateBps,
            LedgerFields.principalPerPeriod,
          },
          footerLine: outflow,
          builder: (BuildContext c, bool show) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (isInterest)
                InterestTermsFields(
                  terms: _terms,
                  draft: interest,
                  showAllErrors: show,
                )
              else ...<Widget>[
                LoanAmountFields(
                  terms: _terms,
                  draft: draft,
                  showAllErrors: show,
                ),
                const SizedBox(height: AppSpacing.md),
                LoanSummaryCard(
                  sanctioned: draft.sanctioned ?? Money.zero,
                  upfront: draft.upfront,
                  net: draft.netDisbursed,
                ),
              ],
              // Owners with a Vault only (E-1); defaults to Cash.
              AccountPickerField(
                type: TxType.disbursement,
                picked: _accountId,
                enabled: !saving,
                onPicked: (String id) => setState(() => _accountId = id),
                outflow: net,
                outflowOn: isInterest
                    ? interest.disbursedOn
                    : draft.disbursedOn,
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
            LedgerFields.disbursedOn,
          },
          footerLine: outflow,
          builder: (BuildContext c, bool show) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Backdating: a loan handed over a few days ago and entered
              // late.
              DateField(
                fieldKey: const ValueKey<String>('disbursed_on_field'),
                label: 'Loan start date',
                value: draft.disbursedOn,
                first: earliestNewLoanStart(today),
                last: today,
                onChanged: _terms.disbursedOnChanged,
              ),
              const SizedBox(height: AppSpacing.md),
              if (isInterest)
                InterestScheduleFields(
                  terms: _terms,
                  draft: interest,
                  today: today,
                  firstDueMin: interest.disbursedOn,
                  firstDueMax: interest.disbursedOn.addDays(366),
                )
              else
                LoanScheduleFields(
                  terms: _terms,
                  draft: draft,
                  today: today,
                  showAllErrors: show,
                  showTenureField: true,
                  firstDueMin: draft.disbursedOn,
                  firstDueMax: draft.disbursedOn.addDays(366),
                ),
            ],
          ),
        ),
        StepFlowPage(
          id: 'details',
          title: 'Anything else to note?',
          subtitle: 'All optional.',
          optional: true,
          isEmpty: () => _detailsEmpty,
          builder: (BuildContext c, bool _) => _details(
            nextLoanNo,
            (isInterest ? interest.sanctioned : draft.sanctioned) ?? Money.zero,
          ),
        ),
        StepFlowPage(
          id: 'review',
          title: 'Check and create',
          footerLine: outflow,
          builder: (BuildContext c, bool _) =>
              _review(draft, interest, borrower, nextLoanNo),
        ),
      ],
    );
  }

  /// The borrower page shows without a preset borrower, after "Change",
  /// and when the preset one no longer resolves.
  bool _borrowerPageShown(bool missing) =>
      widget.borrowerId == null || _pickBorrower || missing;

  /// Advisory only (D-4): never part of the form's errors.
  List<Widget> _reliability(Borrower borrower) => <Widget>[
    const SizedBox(height: AppSpacing.md),
    ReliabilitySummaryCard(
      key: ValueKey<String>('reliability_${borrower.id}'),
      borrowerId: borrower.id,
      borrowerName: borrower.name,
      onViewDetails: () =>
          unawaited(context.push<void>(AppRoutes.borrower(borrower.id))),
    ),
  ];

  static final TextStyle _label = AppTextStyles.labelMd.copyWith(
    color: AppColors.textSecondary,
  );

  Widget _details(int nextLoanNo, Money sanctioned) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      LoanNameField(
        controller: _name,
        defaultName: defaultLoanName(nextLoanNo, sanctioned),
        enabled: !_gate.saving,
        onChanged: (String _) => setState(() {}),
      ),
      const SizedBox(height: AppSpacing.md),
      TextField(
        key: const ValueKey<String>('guarantor_field'),
        controller: _guarantor,
        textCapitalization: TextCapitalization.words,
        maxLength: 80,
        onChanged: (String _) => setState(() {}),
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
              onSelected: (bool on) => setState(() => _purpose = on ? p : null),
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
        onChanged: (String _) => setState(() {}),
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
        onChanged: (List<PreparedAttachment> f) => setState(() => _files = f),
      ),
    ],
  );

  Widget _review(
    ContractDraft draft,
    InterestLoanDraft interest,
    Borrower? borrower,
    int nextLoanNo,
  ) {
    final isInterest = _kind == ContractKind.interest;
    final edit = _gate.saving ? null : _edit;
    final sanctioned =
        (isInterest ? interest.sanctioned : draft.sanctioned) ?? Money.zero;
    final net = isInterest ? interest.netDisbursed : draft.netDisbursed;
    final frequency = isInterest ? interest.frequency : draft.frequency;
    final startedOn = isInterest ? interest.disbursedOn : draft.disbursedOn;
    final account = shownPickerAccount(
      ref,
      type: TxType.disbursement,
      picked: _accountId,
    );
    final String repays;
    final List<(String, String?)> schedule;
    if (isInterest) {
      final rate = interest.interestRateBps;
      final per = interest.interestPerPeriod;
      final last = interest.lastDue;
      repays = <String>[
        if (rate != null) '${formatBpsPercent(rate)} per period',
        if (per != null) '${formatInr(per)} interest',
      ].join(' · ');
      schedule = <(String, String?)>[
        ('Frequency', frequencyLabel(frequency)),
        ('First due', formatCivilDate(interest.firstDue)),
        if (interest.periodCount != null)
          ('Periods', '${interest.periodCount}'),
        if (last != null) ('Last due', formatCivilDate(last)),
      ];
    } else {
      final rows = draft.schedule;
      repays = rows == null || rows.isEmpty
          ? ''
          : 'Repays ${formatInr(sanctioned)} in ${rows.length} installments';
      schedule = <(String, String?)>[
        ('Frequency', frequencyLabel(frequency)),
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
        (
          'Maturity',
          rows == null || rows.isEmpty
              ? null
              : formatCivilDate(rows.last.dueDate),
        ),
      ];
    }
    final name = _name.text.trim().isEmpty
        ? defaultLoanName(nextLoanNo, sanctioned)
        : _name.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          startedOn == ref.watch(todayProvider)
              ? 'Paid out today'
              : 'Paid out on ${formatCivilDate(startedOn)}',
          style: _label,
        ),
        Text(
          formatInr(net),
          key: const ValueKey<String>('review_net'),
          style: AppTextStyles.currencyDisplayTabular,
        ),
        if (repays.isNotEmpty)
          Text(
            repays,
            style: AppTextStyles.bodyMdTabular.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        const SizedBox(height: AppSpacing.md),
        LoanReviewCard(
          title: 'Borrower',
          rows: <(String, String?)>[
            ('Name', borrower?.name),
            (
              'Phone',
              borrower == null ? null : IndianPhone.format(borrower.phoneE164),
            ),
          ],
          onEdit: edit == null
              ? null
              : () {
                  setState(() => _pickBorrower = true);
                  _edit('borrower');
                },
        ),
        const SizedBox(height: AppSpacing.md),
        LoanReviewCard(
          title: 'Loan',
          rows: <(String, String?)>[
            ('Type', isInterest ? 'Interest per period' : 'Upfront interest'),
            if (isInterest) ...<(String, String?)>[
              ('Principal', formatInr(sanctioned)),
              ('Processing fee', formatInr(interest.fee)),
              (
                'Repayment style',
                interest.isFixed ? 'Fixed principal + interest' : 'Open-ended',
              ),
              if (interest.isFixed)
                (
                  'Principal per period',
                  interest.principalPerPeriod == null
                      ? null
                      : formatInr(interest.principalPerPeriod!),
                ),
            ] else ...<(String, String?)>[
              ('Sanctioned', formatInr(sanctioned)),
              ('Upfront interest', formatInr(draft.upfront)),
            ],
            ('Paid out', formatInr(net)),
            if (account != null) ('Paid out from', vaultAccountLabel(account)),
            ('Loan start date', formatCivilDate(startedOn)),
          ],
          onEdit: edit == null ? null : () => _edit('amount'),
        ),
        const SizedBox(height: AppSpacing.md),
        LoanReviewCard(
          title: 'Schedule',
          rows: schedule,
          onEdit: edit == null ? null : () => _edit('schedule'),
        ),
        const SizedBox(height: AppSpacing.md),
        LoanReviewCard(
          title: 'Details',
          rows: <(String, String?)>[
            ('Name', name),
            ('Guarantor', _guarantor.text.trim()),
            ('Purpose', _purpose),
            ('Notes', _notes.text.trim()),
            ('Attachments', _files.isEmpty ? null : '${_files.length}'),
          ],
          onEdit: edit == null ? null : () => _edit('details'),
        ),
      ],
    );
  }

  /// The running outflow line above the footer buttons (key
  /// `outflow_line`).
  Widget _outflowLine(ContractDraft draft, InterestLoanDraft interest) {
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
    return Text(
      outflow,
      key: const ValueKey<String>('outflow_line'),
      style: AppTextStyles.labelLgTabular,
    );
  }
}
