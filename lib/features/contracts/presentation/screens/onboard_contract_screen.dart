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
import '../../../../core/time/civil_date.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/step_flow.dart';
import '../../../../core/phone/indian_phone.dart';
import '../../application/loan_label.dart' show frequencyLabel;
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../attachments/application/attachment_providers.dart'
    show AttachmentActions, PreparedAttachment, attachmentActionsProvider;
import '../../../attachments/presentation/widgets/pending_attachments_field.dart';
import '../../../borrowers/application/borrower_providers.dart';
import '../../../company/application/company_providers.dart';
import '../../application/contract_providers.dart';
import '../../application/loan_number.dart';
import '../../application/onboarding_draft.dart';
import '../../data/contract_repository.dart';
import '../widgets/borrower_card.dart';
import '../widgets/date_field.dart';
import '../widgets/loan_amount_fields.dart';
import '../widgets/loan_review_card.dart';
import '../widgets/loan_type_choice.dart';
import '../widgets/loan_schedule_fields.dart';
import '../widgets/loan_summary_card.dart';
import '../widgets/loan_terms_controller.dart';
import '../widgets/onboarding_preview.dart';
import '../widgets/past_payment_sheet.dart';
import '../widgets/past_payments_section.dart';
import '../widgets/loan_name_field.dart';
import 'create_contract_screen.dart' show loanAttachmentsHelper, loanPurposes;

/// `/contracts/onboard?borrowerId=`: onboard an existing, in-progress loan
/// with its original terms and dates plus what was already collected
/// (Section 1 addendum 2026-11-24). Composed from Stitch "4. Create New
/// Loan Contract" (form) and "7. Contract Installment Schedule" (preview).
/// Owner only; collectors are sent away. Expanded windows show the form
/// (7 of 12 columns) beside a sticky "As of today" preview (5 of 12).
class OnboardContractScreen extends ConsumerStatefulWidget {
  const OnboardContractScreen({this.borrowerId, super.key});

  final String? borrowerId;

  @override
  ConsumerState<OnboardContractScreen> createState() =>
      _OnboardContractScreenState();
}

/// FormGate field id of the borrower picker.
const String _borrowerField = 'borrower';

class _OnboardContractScreenState extends ConsumerState<OnboardContractScreen> {
  late String? _borrowerId = widget.borrowerId;
  final LoanTermsController _terms = LoanTermsController();
  final TextEditingController _opening = TextEditingController();
  final TextEditingController _previousRef = TextEditingController();
  final TextEditingController _guarantor = TextEditingController();
  final TextEditingController _notes = TextEditingController();
  final TextEditingController _name = TextEditingController();

  PastPaymentsMode _mode = PastPaymentsMode.openingTotal;
  Money? _openingTotal;
  PaymentMode _openingMode = PaymentMode.cash;
  List<PastPaymentInput> _rows = const <PastPaymentInput>[];
  String? _purpose;

  /// One error source for the borrower / draft and Save (see [_errors]).
  final FormGate _gate = FormGate();
  bool _leaving = false;
  String? _error;

  /// Agreement photos / PDFs picked before saving (written in batch 1 with
  /// the contract; discarded if the form is abandoned).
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
    _opening.dispose();
    _previousRef.dispose();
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

  OnboardingDraft _draft(CivilDate today, int nextLoanNo) => OnboardingDraft(
    terms: _terms.draft(today),
    today: today,
    mode: _mode,
    openingTotal: _openingTotal,
    openingMode: _openingMode,
    rows: _rows,
    previousRef: _previousRef.text,
    cachedNextLoanNo: nextLoanNo,
  );

  Future<void> _addRow(CivilDate disbursedOn, CivilDate today) async {
    final row = await showPastPaymentSheet(
      context,
      disbursedOn: disbursedOn,
      today: today,
    );
    if (row == null || !mounted) return;
    setState(() => _rows = <PastPaymentInput>[..._rows, row]);
  }

  Future<void> _editRow(
    int index,
    CivilDate disbursedOn,
    CivilDate today,
  ) async {
    final row = await showPastPaymentSheet(
      context,
      disbursedOn: disbursedOn,
      today: today,
      initial: _rows[index],
    );
    if (row == null || !mounted) return;
    setState(() {
      _rows = <PastPaymentInput>[
        for (var i = 0; i < _rows.length; i++) i == index ? row : _rows[i],
      ];
    });
  }

  void _deleteRow(int index) => setState(() {
    _rows = <PastPaymentInput>[
      for (var i = 0; i < _rows.length; i++)
        if (i != index) _rows[i],
    ];
  });

  Future<void> _fill(OnboardingDraft d) async {
    final schedule = d.schedule;
    if (schedule == null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final first = schedule.first.dueDate;
    if (first.isAfter(d.today)) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('No installment is due yet.')),
      );
      return;
    }
    // Default to the last due date before today (or yesterday), so today's
    // installment stays open unless the owner picks today explicitly.
    final before = <CivilDate>[
      for (final r in schedule)
        if (r.dueDate.isBefore(d.today)) r.dueDate,
    ];
    var initial = before.isEmpty ? d.today.addDays(-1) : before.last;
    if (initial.isBefore(first)) initial = first;
    final picked = await showDatePicker(
      context: context,
      helpText: 'Fill installments due up to',
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(first.year, first.month, first.day),
      lastDate: DateTime(d.today.year, d.today.month, d.today.day),
    );
    if (picked == null || !mounted) return;
    final upTo = CivilDate(picked.year, picked.month, picked.day);
    if (_rows.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (BuildContext c) => AlertDialog(
          title: const Text('Replace the payments?'),
          content: Text(
            'The ${_rows.length} payments entered so far are replaced by one '
            'payment per installment due up to ${formatCivilDate(upTo)}.',
            style: AppTextStyles.bodyMdTabular,
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const ValueKey<String>('fill_replace_confirm'),
              onPressed: () => Navigator.of(c).pop(true),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final rows = fillFromSchedule(
      schedule: schedule,
      upTo: upTo,
      mode: PaymentMode.cash,
    );
    setState(() => _rows = rows);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          'Filled ${rows.length} ${rows.length == 1 ? 'payment' : 'payments'}'
          '. Edit any that differ.',
        ),
      ),
    );
  }

  /// The single error list: the borrower, then the draft's (terms, past
  /// payments, opening total). The fields paint from the same draft.
  List<FieldError> _errors(OnboardingDraft d, Borrower? borrower) =>
      <FieldError>[
        if (borrower == null)
          const FieldError(_borrowerField, 'Choose a borrower.'),
        ...d.errors,
      ];

  void _failed(String message) {
    if (!mounted) return;
    setState(() {
      _gate.failed();
      _error = message;
    });
  }

  Future<void> _submit(
    OnboardingDraft d,
    Borrower? borrower,
    int nextLoanNo,
  ) async {
    final ok = _gate.trySubmit(
      _errors(d, borrower),
      freeze: (borrower, nextLoanNo),
      revealIn: context,
    );
    setState(() => _error = null);
    if (!ok || borrower == null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final router = GoRouter.of(context);
    final t = d.terms;
    try {
      final r = await ref
          .read(contractActionsProvider)
          .onboard(
            borrower: borrower,
            sanctioned: t.sanctioned ?? Money.zero,
            upfrontMode: t.upfrontMode,
            upfrontInput: t.upfrontInput ?? 0,
            installmentAmount: t.installmentAmount ?? Money.zero,
            frequency: t.frequency,
            preferredWeekday: t.weekday,
            preferredMonthDay: t.monthDay,
            scheduleMonthDays: t.monthDays,
            everyNWeeks: t.everyNWeeks,
            disbursedOn: t.disbursedOn,
            firstDueDate: t.firstDueDate,
            // Only the selected mode: the spread OR the itemised rows.
            pastPayments: d.pastPayments,
            previousRef: _previousRef.text,
            guarantor: _guarantor.text,
            notes: _notes.text,
            purpose: _purpose,
            name: _name.text,
            tenure: t.tenure,
            attachments: _files,
          );
      // Saved with the contract: nothing left to discard.
      _files = const <PreparedAttachment>[];
      messenger
        ?..removeCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              r.outcome == WriteOutcome.queued
                  ? 'Saved · will sync'
                  : 'Loan onboarded · ${formatInr(d.collected)} collected so far',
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

  final GlobalKey<StepFlowState> _flow = GlobalKey<StepFlowState>();

  /// The borrower page shows on its own after "Change".
  bool _pickBorrower = false;

  void _edit(String page) =>
      _flow.currentState?.goTo(page, returnToReview: true);

  /// Something was typed or picked past page 1 (switching to New loan
  /// would lose it).
  bool get _typedAnything =>
      <TextEditingController>[
        _terms.sanctioned,
        _terms.upfrontFlat,
        _terms.upfrontPct,
        _terms.installment,
        _terms.tenure,
        _opening,
        _previousRef,
        _guarantor,
        _notes,
        _name,
      ].any((TextEditingController c) => c.text.trim().isNotEmpty) ||
      _rows.isNotEmpty ||
      _purpose != null ||
      _files.isNotEmpty ||
      _terms.disbursedOn != null;

  bool get _detailsEmpty =>
      _previousRef.text.trim().isEmpty &&
      _name.text.trim().isEmpty &&
      _guarantor.text.trim().isEmpty &&
      _notes.text.trim().isEmpty &&
      _purpose == null &&
      _files.isEmpty;

  /// Page 1 "New loan": the create flow, for the same borrower.
  Future<void> _switchToNew() async {
    if (_typedAnything) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (BuildContext c) => AlertDialog(
          key: const ValueKey<String>('switch_loan_type_dialog'),
          title: const Text('Switch to New loan?'),
          content: const Text(
            'The amounts, dates and payments you entered will be cleared.',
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
    context.pushReplacement(AppRoutes.newContract(borrowerId: _borrowerId));
  }

  /// The borrower page shows without a preset borrower, after "Change",
  /// and when the preset one no longer resolves.
  bool _borrowerPageShown(bool missing) =>
      widget.borrowerId == null || _pickBorrower || missing;

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(currentRoleProvider);
    if (role == Role.collector) {
      _leave('Only owners can onboard loans.');
      return const Scaffold(body: SizedBox.shrink());
    }
    final today = ref.watch(todayProvider);
    final id = _borrowerId;
    final async = id == null ? null : ref.watch(borrowerProvider(id));
    // Frozen while saving: never re-validate against our own pending write.
    final (borrower, nextLoanNo) = _gate.frozenOr<(Borrower?, int)>((
      async?.value,
      ref.watch(nextLoanNoPreviewBaseProvider),
    ));
    final missing = async != null && async.hasValue && async.value == null;
    final d = _draft(today, nextLoanNo);
    final errors = _errors(d, borrower);
    final saving = _gate.saving;
    final firstName = borrower?.name.split(' ').first ?? 'the borrower';
    final summary = _summaryLine(d);

    return StepFlow(
      key: _flow,
      flowKey: 'existing_loan',
      appBarTitle: 'Add loan',
      gate: _gate,
      errors: errors,
      submitLabel: 'Onboard loan',
      submitKey: const ValueKey<String>('onboard_submit'),
      submitError: _error,
      onSubmit: () => unawaited(_submit(d, borrower, nextLoanNo)),
      hideOnExpanded: const <String>{'today'},
      sidePane: (BuildContext c) => ListView(
        key: const ValueKey<String>('onboard_preview_pane'),
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          WindowSize.of(c).margin,
          AppSpacing.xl,
        ),
        children: <Widget>[
          const Text('As of today', style: AppTextStyles.headlineSm),
          const SizedBox(height: AppSpacing.sm),
          OnboardingPreview(projection: d.preview),
        ],
      ),
      pages: <StepFlowPage>[
        StepFlowPage(
          id: 'type',
          title: 'Is this a new loan or one you already gave?',
          builder: (BuildContext c, bool _) => LoanTypeChoice(
            selected: LoanKind.existing,
            borrower: borrower,
            enabled: !saving,
            onChangeBorrower: () {
              setState(() => _pickBorrower = true);
              _flow.currentState?.goTo('borrower');
            },
            onChanged: (LoanKind _) => unawaited(_switchToNew()),
          ),
        ),
        StepFlowPage(
          id: 'borrower',
          title: 'Who borrowed the money?',
          fields: const <String>{_borrowerField},
          visible: _borrowerPageShown(missing),
          builder: (BuildContext c, bool _) => KeyedSubtree(
            key: _gate.anchor(_borrowerField),
            child: BorrowerCard(
              borrower: borrower,
              loading: async != null && !async.hasValue,
              errorText: _gate.errorFor(errors, _borrowerField),
              onPicked: (String picked) => setState(() => _borrowerId = picked),
            ),
          ),
        ),
        StepFlowPage(
          id: 'original',
          title: 'What was the original loan?',
          catchAll: true,
          fields: const <String>{
            LedgerFields.sanctioned,
            LedgerFields.upfrontInput,
            LedgerFields.disbursedOn,
          },
          builder: (BuildContext c, bool show) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              LoanAmountFields(
                terms: _terms,
                draft: d.terms,
                showAllErrors: show,
                upfrontHelperText:
                    'Enter what was deducted at disbursement. Unknown? '
                    'Enter ₹0.',
              ),
              const SizedBox(height: AppSpacing.md),
              LoanSummaryCard(
                sanctioned: d.terms.sanctioned ?? Money.zero,
                upfront: d.terms.upfront,
                net: d.terms.netDisbursed,
              ),
              const SizedBox(height: AppSpacing.md),
              DateField(
                fieldKey: const ValueKey<String>('disbursed_on_field'),
                label: 'Disbursed on',
                value: d.disbursedOn,
                first: earliestOnboardDisbursal(today),
                last: today,
                errorText: d.errorFor(LedgerFields.disbursedOn),
                onChanged: _terms.disbursedOnChanged,
              ),
            ],
          ),
        ),
        StepFlowPage(
          id: 'schedule',
          title: 'How was it being repaid?',
          fields: const <String>{
            LedgerFields.installmentAmount,
            LedgerFields.installmentCount,
            LedgerFields.preferredWeekday,
            LedgerFields.preferredMonthDay,
            LedgerFields.scheduleMonthDays,
            LedgerFields.everyNWeeks,
            LedgerFields.firstDueDate,
          },
          builder: (BuildContext c, bool show) => LoanScheduleFields(
            terms: _terms,
            draft: d.terms,
            today: today,
            showAllErrors: show,
            firstDueMin: d.disbursedOn,
            firstDueMax: latestOnboardFirstDue(d.disbursedOn),
            firstDueErrorText: d.errorFor(LedgerFields.firstDueDate),
            showSchedulePreview: false,
            showTenureField: true,
          ),
        ),
        StepFlowPage(
          id: 'collected',
          title: 'What has $firstName paid so far?',
          fields: const <String>{
            LedgerFields.openingTotal,
            LedgerFields.pastPayments,
            '${LedgerFields.pastPayments}.*',
          },
          footerLine: summary,
          builder: (BuildContext c, bool show) => PastPaymentsSection(
            draft: d,
            openingController: _opening,
            showAllErrors: show,
            onModeChanged: (PastPaymentsMode m) => setState(() => _mode = m),
            onOpeningChanged: (Money? m) => setState(() => _openingTotal = m),
            onOpeningModeChanged: (PaymentMode m) =>
                setState(() => _openingMode = m),
            onAdd: () => unawaited(_addRow(d.disbursedOn, today)),
            onEdit: (int i) => unawaited(_editRow(i, d.disbursedOn, today)),
            onDelete: _deleteRow,
            onFill: () => unawaited(_fill(d)),
          ),
        ),
        StepFlowPage(
          id: 'today',
          title: 'As of today',
          footerLine: summary,
          builder: (BuildContext c, bool _) =>
              OnboardingPreview(projection: d.preview),
        ),
        StepFlowPage(
          id: 'details',
          title: 'Anything else to note?',
          subtitle: 'All optional.',
          fields: const <String>{LedgerFields.previousRef},
          optional: true,
          isEmpty: () => _detailsEmpty,
          builder: (BuildContext c, bool _) => _details(d),
        ),
        StepFlowPage(
          id: 'review',
          title: 'Check and onboard',
          footerLine: summary,
          builder: (BuildContext c, bool _) => _review(d, borrower),
        ),
      ],
    );
  }

  static final TextStyle _label = AppTextStyles.labelMd.copyWith(
    color: AppColors.textSecondary,
  );

  Widget _details(OnboardingDraft d) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      TextField(
        key: const ValueKey<String>('previous_ref_field'),
        controller: _previousRef,
        maxLength: maxPreviousRefLength,
        onChanged: (String _) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Previous reference no. (optional)',
          hintText: 'Paper book or old-system loan number',
          errorText: d.errorFor(LedgerFields.previousRef),
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      LoanNameField(
        controller: _name,
        defaultName: null,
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

  Widget _review(OnboardingDraft d, Borrower? borrower) {
    final edit = _gate.saving ? null : _edit;
    final t = d.terms;
    final rows = d.schedule;
    final p = d.preview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('Outstanding today', style: _label),
        Text(
          p == null ? '—' : formatInr(p.outstanding),
          key: const ValueKey<String>('review_outstanding'),
          style: AppTextStyles.currencyDisplayTabular,
        ),
        Text(
          '${formatInr(d.collected)} collected so far',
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
          title: 'Original loan',
          rows: <(String, String?)>[
            ('Sanctioned', formatInr(t.sanctioned ?? Money.zero)),
            ('Upfront interest', formatInr(t.upfront)),
            ('Paid out', formatInr(t.netDisbursed)),
            ('Disbursed on', formatCivilDate(d.disbursedOn)),
          ],
          onEdit: edit == null ? null : () => _edit('original'),
        ),
        const SizedBox(height: AppSpacing.md),
        LoanReviewCard(
          title: 'Schedule',
          rows: <(String, String?)>[
            ('Frequency', frequencyLabel(t.frequency)),
            (
              'Installment',
              t.installmentAmount == null
                  ? null
                  : formatInr(t.installmentAmount!),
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
        const SizedBox(height: AppSpacing.md),
        LoanReviewCard(
          title: 'Collected so far',
          rows: <(String, String?)>[
            ('Collected', formatInr(d.collected)),
            ('Payments', '${d.pastPayments.length}'),
            if (p != null) ('Overdue installments', '${p.overdueCount}'),
          ],
          onEdit: edit == null ? null : () => _edit('collected'),
        ),
        const SizedBox(height: AppSpacing.md),
        LoanReviewCard(
          title: 'Details',
          rows: <(String, String?)>[
            ('Previous ref.', _previousRef.text.trim()),
            ('Name', _name.text.trim()),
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

  /// "Outstanding ₹… · n overdue" above the footer buttons (key
  /// `onboard_summary_line`).
  Widget _summaryLine(OnboardingDraft d) {
    final p = d.preview;
    final summary = p == null
        ? 'Complete the form to see the balance'
        : 'Outstanding ${formatInr(p.outstanding)} · '
              '${p.overdueCount} overdue';
    return Text(
      summary,
      key: const ValueKey<String>('onboard_summary_line'),
      style: AppTextStyles.labelLgTabular.copyWith(
        color: p != null && p.hasOverdue
            ? AppColors.overdue
            : AppColors.textPrimary,
      ),
    );
  }
}
