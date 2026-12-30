import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/currency_field.dart';
import '../../../../core/widgets/detail_section.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart'
    show InterestPaymentPreview, InterestProjection;
import '../../../../domain/ledger/vault_accounts.dart' show cashAccountId;
import '../../../../domain/ledger/vault_statement.dart' show vaultAccountName;
import '../../../../domain/models/models.dart';
import '../../../attachments/application/attachment_providers.dart'
    show AttachmentActions, PreparedAttachment, attachmentActionsProvider;
import '../../../attachments/presentation/widgets/pending_attachments_field.dart';
import '../../../company/application/company_providers.dart';
import '../../../contracts/application/contract_providers.dart';
import '../../../contracts/application/interest_labels.dart';
import '../../../contracts/application/loan_label.dart';
import '../../../contracts/presentation/widgets/date_field.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/interest_receipt.dart';
import '../../application/payment_providers.dart';
import '../../data/payment_repository.dart';
import '../widgets/interest_due_header.dart';
import '../widgets/interest_split_card.dart';
import '../../../vault/application/account_stamp.dart';
import '../../../vault/application/vault_providers.dart';
import '../../../vault/presentation/vault_form_support.dart'
    show vaultPickableAccounts;
import '../../../vault/presentation/widgets/account_picker_field.dart';
import '../widgets/payment_mode_selector.dart';
import '../widgets/payment_sheet_frame.dart';
import '../widgets/receipt_share_panel.dart';
import '../widgets/split_summary_line.dart';

enum _Chip { full, partial, advance, close, interestOnly, withPrincipal }

/// FormGate field ids.
const String _amountField = 'amount';
const String _reasonField = 'waiveReason';

/// The FormGate fields that live inside "More options": an error there
/// opens the section before the first error is revealed.
const Set<String> _moreOptionsFields = <String>{_reasonField};

/// `/contracts/{id}/pay` (Stitch v2 `c208cd02…` upfront, `914a3f8e…`
/// interest, `ee94b3b1…` tablet; IA §7.3): a bottom sheet on phones, a
/// dialog (max 560) on wider windows (see `AdaptiveSheetPage`).
///
/// Amount first with quick-fill chips, a one-line split, "More options"
/// (date, mode, account, reference, note, files, waive, roll over;
/// collapsed on phones) and a sticky Save bar. Owners and collectors
/// record; only owners see the waiver and Rollover entry points.
class RecordPaymentSheet extends ConsumerStatefulWidget {
  const RecordPaymentSheet({required this.contractId, super.key});

  final String contractId;

  @override
  ConsumerState<RecordPaymentSheet> createState() => _RecordPaymentSheetState();
}

class _RecordPaymentSheetState extends ConsumerState<RecordPaymentSheet> {
  final TextEditingController _amountText = TextEditingController();
  final FocusNode _amountFocus = FocusNode();
  final TextEditingController _reference = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final TextEditingController _waiveReason = TextEditingController();
  Money? _amount;
  bool _prefilled = false;
  bool _partialPicked = false;

  /// The "Close loan" chip was tapped (kept while the owner edits the cash
  /// of a waiver close).
  bool _closePicked = false;

  /// Owner: "Settle for less (waive the rest)" is on.
  bool _waive = false;
  CivilDate? _date;
  PaymentMode _mode = PaymentMode.cash;

  /// "More options" is open (null until the first build picks the
  /// default: closed on phones, open in a roomy dialog).
  bool? _moreOpen;

  /// The reveal waiting for More options to finish opening (run by the
  /// section's animation end, or by [_revealTimer] as a fallback).
  VoidCallback? _pendingReveal;
  Timer? _revealTimer;

  /// Interest loans: the one-line split is opened to the full card.
  bool _splitOpen = false;

  /// The owner's Vault account pick (null = untouched: the mode's default).
  String? _accountId;

  /// One error source for the amount / reason and Confirm. While a save is
  /// in flight it freezes the [ContractView] the errors are checked against:
  /// the payment lands in the local cache before the server ack, and the
  /// live outstanding / payoff would already include it.
  final FormGate _gate = FormGate();
  String? _error;
  _Saved? _saved;

  /// Receipts / screenshots picked before saving (written in the
  /// payment's batch; discarded if the sheet is abandoned).
  List<PreparedAttachment> _files = const <PreparedAttachment>[];
  late final AttachmentActions _attachments;

  @override
  void initState() {
    super.initState();
    _attachments = ref.read(attachmentActionsProvider);
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    if (_files.isNotEmpty) unawaited(_attachments.discardPrepared(_files));
    _amountText.dispose();
    _amountFocus.dispose();
    _reference.dispose();
    _note.dispose();
    _waiveReason.dispose();
    super.dispose();
  }

  void _setAmount(Money m, {bool close = false}) {
    _amountText.text = m.isPositive ? formatInrPlain(m) : '';
    setState(() {
      _amount = m.isPositive ? m : null;
      _gate.touch(_amountField);
      _partialPicked = false;
      _closePicked = close;
      _waive = false;
    });
  }

  /// Turning the waiver on clears the field for the cash actually
  /// received; turning it off restores the full outstanding.
  void _toggleWaive(bool on, Money outstanding) {
    if (on) {
      _amountText.text = '';
      setState(() {
        _waive = true;
        _amount = null;
        _gate.touch(_amountField);
      });
      _amountFocus.requestFocus();
    } else {
      _setAmount(outstanding, close: true);
    }
  }

  /// Save was pressed: false (first error revealed) when blocked; else the
  /// gate is saving against the frozen [view].
  bool _submit(ContractView view, List<FieldError> errors) {
    final ok = _gate.trySubmit(errors, freeze: view, revealIn: context);
    setState(() {
      if (ok) _error = null;
    });
    return ok;
  }

  /// The write failed: unfreeze and keep the sheet, showing [message].
  void _failed(String message) {
    if (!mounted) return;
    setState(() {
      _gate.failed();
      _error = message;
    });
  }

  /// The write went through: the receipt replaces the form.
  void _done(_Saved saved) {
    if (!mounted) return;
    setState(() {
      _gate.succeeded();
      _saved = saved;
    });
  }

  Future<void> _confirmWaiver(
    ContractView view,
    CivilDate paidOn,
    WaiverSplit split,
    List<FieldError> errors,
  ) async {
    if (!_submit(view, errors)) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final cash = split.cash;
    final mode = cash.isPositive ? _mode : null;
    try {
      final r = await ref
          .read(paymentActionsProvider)
          .closeWithWaiver(
            view: view,
            cash: cash,
            waiver: split.waiver,
            reason: _waiveReason.text,
            paidOn: paidOn,
            mode: mode,
            reference: _reference.text,
          );
      final queued = r.outcome == WriteOutcome.queued;
      messenger?.showSnackBar(
        SnackBar(content: Text(queued ? 'Saved · will sync' : 'Loan closed')),
      );
      final c = view.contract;
      if (mounted) {
        _done(
          _Saved(
            amount: cash,
            balance: Money.zero,
            closed: true,
            waived: split.waiver,
            queued: queued,
            phone: c.borrowerPhoneE164,
            message: receiptMessage(
              amount: cash,
              borrowerName: c.borrowerName,
              loanNo: c.loanNo,
              paidOn: paidOn,
              mode: mode,
              balance: Money.zero,
              waived: split.waiver,
              companyName: ref.read(activeCompanyNameProvider),
            ),
          ),
        );
      }
    } on AppFailure catch (f) {
      _failed(f.userMessage);
    } on Object {
      _failed(const UnknownFailure(null).userMessage);
    }
  }

  /// The single error list of the sheet: the amount (or waiver cash)
  /// errors, then the waiver reason. Both the field texts and Confirm read
  /// it.
  List<FieldError> _errors(List<String> amount, {required bool waiving}) =>
      <FieldError>[
        for (final m in amount) FieldError(_amountField, m),
        if (waiving && _waiveReason.text.trim().isEmpty)
          const FieldError(_reasonField, 'Enter a reason for the waiver.'),
      ];

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.contract(widget.contractId));
    }
  }

  /// Closes the sheet first (so it animates out), then opens the rollover
  /// screen over the contract page.
  void _openRollover() {
    final router = GoRouter.of(context);
    final target = AppRoutes.rollover(widget.contractId);
    if (router.canPop()) {
      router.pop();
      unawaited(router.push<void>(target));
    } else {
      router.go(target);
    }
  }

  /// [split] (interest loans): the engine's split of this payment, for the
  /// receipt text.
  Future<void> _confirm(
    ContractView view,
    CivilDate paidOn,
    List<FieldError> errors, {
    InterestPaymentPreview? split,
  }) async {
    final amount = _amount;
    if (amount == null) return;
    if (!_submit(view, errors)) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final r = await ref
          .read(paymentActionsProvider)
          .record(
            view: view,
            amount: amount,
            paidOn: paidOn,
            mode: _mode,
            reference: _reference.text,
            note: _note.text,
            accountId: _accountId,
            attachments: _files,
          );
      final queued = r.outcome == WriteOutcome.queued;
      messenger?.showSnackBar(
        SnackBar(content: Text(queued ? 'Saved · will sync' : 'Saved')),
      );
      // Saved with the payment: nothing left to discard.
      _files = const <PreparedAttachment>[];
      final c = view.contract;
      if (mounted) {
        _done(
          _Saved(
            amount: amount,
            balance: r.balanceAfter,
            closed: r.closed,
            queued: queued,
            phone: c.borrowerPhoneE164,
            principalAfter: split?.principalAfter,
            message: split != null
                ? interestReceiptMessage(
                    amount: amount,
                    split: split,
                    borrowerName: c.borrowerName,
                    loanNo: c.loanNo,
                    paidOn: paidOn,
                    mode: _mode,
                    companyName: ref.read(activeCompanyNameProvider),
                  )
                : receiptMessage(
                    amount: amount,
                    borrowerName: c.borrowerName,
                    loanNo: c.loanNo,
                    paidOn: paidOn,
                    mode: _mode,
                    balance: r.balanceAfter,
                    companyName: ref.read(activeCompanyNameProvider),
                  ),
          ),
        );
      }
    } on AppFailure catch (f) {
      _failed(f.userMessage);
    } on Object {
      _failed(const UnknownFailure(null).userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = _saved;
    if (saved != null) {
      return _scrolling(
        ReceiptSharePanel(
          amount: saved.amount,
          balance: saved.balance,
          closed: saved.closed,
          waived: saved.waived,
          principalAfter: saved.principalAfter,
          queued: saved.queued,
          phoneE164: saved.phone,
          message: saved.message,
          onDone: _close,
        ),
      );
    }
    final async = ref.watch(contractViewProvider(widget.contractId));
    // Frozen while saving: never re-validate against our own pending write.
    final view = _gate.frozenOr<ContractView?>(async.value);
    if (view == null) {
      return _scrolling(
        SizedBox(
          key: const ValueKey<String>('record_payment_loading'),
          height: AppSizes.emptyStateBadge * 2,
          child: Center(
            child: async.isLoading
                ? const CircularProgressIndicator()
                : Text(
                    async.hasError
                        ? "Couldn't load this loan."
                        : 'Loan not found.',
                    style: AppTextStyles.bodyMd,
                  ),
          ),
        ),
      );
    }
    _moreOpen ??= WindowSize.hasRoomForOpenSheet(context);
    final ip = view.interest;
    if (view.contract.isInterest && ip != null) return _interestForm(view, ip);
    return _form(view);
  }

  /// The loading / receipt states in the sheet's padded scroll view (the
  /// page is self-scrolling, see [recordPaymentPage]).
  static Widget _scrolling(Widget child) =>
      SingleChildScrollView(padding: AppInsets.sheet, child: child);

  /// Save was tapped while blocked (the button is disabled): open
  /// "More options" first when an error lives there, then let the gate
  /// mark the form submitted and reveal the first error (after the frame
  /// that lays the opened section out). When the section has to open, the
  /// reveal waits for the end of its size animation: scrolling during it
  /// would clamp at the half-open height and leave the field below the
  /// fold.
  void _revealBlocked(ContractView view, List<FieldError> errors) {
    if (errors.isEmpty || _gate.saving) return;
    if (!_moreOpenNow &&
        errors.any((FieldError e) => _moreOptionsFields.contains(e.field))) {
      setState(() => _moreOpen = true);
      _pendingReveal = () => _submit(view, errors);
      _revealTimer?.cancel();
      _revealTimer = Timer(AppMotion.expand * 3, _runPendingReveal);
      return;
    }
    _submit(view, errors);
  }

  bool get _moreOpenNow => _moreOpen ?? false;

  void _runPendingReveal() {
    _revealTimer?.cancel();
    final reveal = _pendingReveal;
    _pendingReveal = null;
    if (reveal != null && mounted) reveal();
  }

  /// Title, the borrower and loan line, and Close.
  Widget _titleBar(String subtitle, {Key? subtitleKey}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('Record payment', style: AppTextStyles.headlineSm),
            Text(
              subtitle,
              key: subtitleKey,
              style: AppTextStyles.bodyMdTabular.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
      IconButton(
        key: const ValueKey<String>('record_payment_close'),
        tooltip: 'Close',
        onPressed: _close,
        icon: const Icon(Icons.close),
      ),
    ],
  );

  /// The amount field (both loan kinds).
  Widget _amountInput(
    List<FieldError> errors, {
    required bool waiving,
    required bool closed,
  }) => CurrencyField(
    key: const ValueKey<String>('pay_amount'),
    controller: _amountText,
    focusNode: _amountFocus,
    large: true,
    label: waiving ? 'Cash received' : 'Amount received',
    errorText: _gate.errorFor(errors, _amountField),
    enabled: !closed,
    onChanged: (Money? m) => setState(() {
      _amount = m;
      _gate.touch(_amountField);
      _partialPicked = false;
      if (!waiving) _closePicked = false;
    }),
  );

  Widget _chip({
    required String key,
    required String label,
    required bool selected,
    required ValueChanged<bool>? onSelected,
  }) => ChoiceChip(
    key: ValueKey<String>(key),
    label: Text(label, style: AppTextStyles.labelMdTabular),
    selected: selected,
    onSelected: onSelected,
  );

  /// Owner, Full balance picked: "Settle for less (waive the rest)", the
  /// waived figure and the required reason.
  List<Widget> _waiveFields(
    List<FieldError> errors, {
    required bool waiving,
    required Money outstanding,
    required Money waived,
  }) => <Widget>[
    SwitchListTile(
      key: const ValueKey<String>('waive_toggle'),
      contentPadding: EdgeInsets.zero,
      title: const Text(
        'Settle for less (waive the rest)',
        style: AppTextStyles.bodyMd,
      ),
      value: _waive,
      onChanged: (bool on) => _toggleWaive(on, outstanding),
    ),
    if (waiving) ...<Widget>[
      Text(
        'Waive ${formatInr(waived)}',
        key: const ValueKey<String>('waive_amount'),
        style: AppTextStyles.labelLgTabular,
      ),
      const SizedBox(height: AppSpacing.sm),
      TextField(
        key: const ValueKey<String>('waive_reason'),
        controller: _waiveReason,
        maxLength: 200,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (String _) => setState(() => _gate.touch(_reasonField)),
        decoration: InputDecoration(
          labelText: 'Reason for waiver',
          hintText: 'e.g. Early closure discount',
          counterText: '',
          errorText: _gate.errorFor(errors, _reasonField),
        ),
      ),
    ],
  ];

  /// The Vault account a payment would be stamped with, for the More
  /// options summary: owners with a Vault only (as the picker), never on a
  /// waiver close.
  String? _accountSummary({required bool waiving}) {
    if (waiving) return null;
    final stamp = ref.watch(accountStampProvider);
    if (!stamp.showPicker) return null;
    final accounts = vaultPickableAccounts(
      ref.watch(vaultAccountsProvider).value ?? const <VaultAccount>[],
    );
    if (accounts.isEmpty) return null;
    final wanted =
        _accountId ?? stamp.defaultFor(TxType.payment, paymentMode: _mode);
    final shown = accounts.any((VaultAccount a) => a.id == wanted)
        ? wanted!
        : (accounts.any((VaultAccount a) => a.id == cashAccountId)
              ? cashAccountId
              : accounts.first.id);
    return vaultAccountName(shown, accounts);
  }

  /// "More options" (IA §7.3 item 6): date, mode, account, reference,
  /// note, attachments, then (owner) waive and roll over. Collapsed by
  /// default on phones; its header summarises the choices.
  Widget _moreOptions({
    required CivilDate today,
    required CivilDate paidOn,
    required bool closed,
    required bool waiving,
    required List<Widget> extra,
  }) {
    final account = _accountSummary(waiving: waiving);
    final summary = <String>[
      if (paidOn == today) 'Today' else formatCivilDateWithWeekday(paidOn),
      paymentModeLabel(_mode),
      ?account,
      if (_files.isNotEmpty)
        _files.length == 1 ? '1 file' : '${_files.length} files',
    ].join(' · ');
    return DetailSection(
      key: const ValueKey<String>('more_options'),
      title: 'More options',
      summary: summary,
      expanded: _moreOpenNow,
      onExpandedChanged: (bool open) => setState(() => _moreOpen = open),
      onAnimationEnd: _runPendingReveal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ..._entryFields(
            today: today,
            paidOn: paidOn,
            closed: closed,
            waiving: waiving,
          ),
          ...extra,
        ],
      ),
    );
  }

  /// The sticky Save bar: the write error (if any) and Save. A tap on the
  /// disabled Save reveals the first error (opening More options first).
  Widget _saveBar({
    required ContractView view,
    required List<FieldError> errors,
    required VoidCallback? onPressed,
    required String label,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      if (_error != null) ...<Widget>[
        Text(
          _error!,
          key: const ValueKey<String>('pay_error'),
          style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
      GestureDetector(
        key: const ValueKey<String>('pay_confirm_area'),
        behavior: HitTestBehavior.opaque,
        onTap: onPressed == null && errors.isNotEmpty && !_gate.saving
            ? () => _revealBlocked(view, errors)
            : null,
        child: FilledButton(
          key: const ValueKey<String>('pay_confirm'),
          onPressed: onPressed,
          child: _gate.saving
              ? const SizedBox.square(
                  dimension: AppSizes.iconSm,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.onPrimary,
                  ),
                )
              : Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.labelLgTabular.copyWith(
                    color: AppColors.onPrimary,
                  ),
                ),
        ),
      ),
    ],
  );

  /// "Save ₹4,000", "Save & close loan", or "Save" while the amount is
  /// invalid.
  static String _saveLabel({
    required bool closesLoan,
    required bool amountValid,
    required Money amount,
  }) => closesLoan && amountValid
      ? 'Save & close loan'
      : amountValid
      ? 'Save ${formatInr(amount)}'
      : 'Save';

  Widget _form(ContractView view) {
    final today = ref.watch(todayProvider);
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final p = view.projection;
    final c = view.contract;
    final quick = QuickAmounts.of(p);
    if (!_prefilled) {
      _prefilled = true;
      if (quick.fullDue.isPositive) {
        _amountText.text = formatInrPlain(quick.fullDue);
        _amount = quick.fullDue;
      }
    }
    final late = c.status == ContractStatus.rolledOver;
    final closed = !late && !c.isActive;
    final amount = _amount ?? Money.zero;
    final canClose = c.isActive && p.outstanding.isPositive;
    final chip = _closePicked && canClose
        ? _Chip.close
        : _partialPicked
        ? _Chip.partial
        : amount == quick.fullDue && amount.isPositive
        ? _Chip.full
        : amount == quick.advance && amount.isPositive
        ? _Chip.advance
        : amount == p.outstanding && canClose
        ? _Chip.close
        : _Chip.partial;
    // Owner only: "Settle for less" once Full balance is picked.
    final showWaive = isOwner && chip == _Chip.close;
    final waiving = showWaive && _waive;
    final split = WaiverSplit(cash: amount, outstanding: p.outstanding);
    final amountErrors = waiving
        ? <String>[if (split.error != null) split.error!]
        : <String>[
            for (final e in validateRecordAmount(_amount, c, p.outstanding))
              e.message,
          ];
    final errors = _errors(amountErrors, waiving: waiving);
    final after = late ? Money.zero : p.outstanding - amount;
    final closesLoan = waiving || (!late && canClose && after.isZero);
    final paidOn = _date ?? today;
    final canSubmit = !closed && _gate.canSave(errors);
    final waived = split.waiver.isNegative ? Money.zero : split.waiver;
    final short =
        !closed &&
        !late &&
        amount.isPositive &&
        quick.fullDue.isPositive &&
        amount < quick.fullDue;
    return PaymentSheetFrame(
      key: const ValueKey<String>('record_payment_sheet'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _titleBar(
            '${c.borrowerName} · ${loanName(c)} · '
            '${frequencyLabel(c.frequency)}',
          ),
          if (late) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            const LedgerBanner(
              key: ValueKey<String>('late_payment_note'),
              text:
                  'This loan was rolled over. A payment recorded here shows '
                  'as excess for the owner to review.',
              kind: StatusKind.upcoming,
              icon: Icons.info_outline,
            ),
          ],
          if (closed) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            const LedgerBanner(
              key: ValueKey<String>('closed_note'),
              text: 'This loan is closed. Payments can no longer be recorded.',
              kind: StatusKind.neutral,
              icon: Icons.lock_outline,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      'Due now',
                      style: AppTextStyles.bodyMd.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (p.hasOverdue)
                      const StatusPill(
                        key: ValueKey<String>('due_overdue_pill'),
                        label: 'Overdue',
                        kind: StatusKind.overdue,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              MoneyText(quick.fullDue, key: const ValueKey<String>('due_now')),
            ],
          ),
          Text(
            'Outstanding ${formatInr(p.outstanding)}',
            key: const ValueKey<String>('outstanding_chip'),
            style: AppTextStyles.bodySmTabular,
          ),
          const SizedBox(height: AppSpacing.md),
          _amountInput(errors, waiving: waiving, closed: closed),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              _chip(
                key: 'chip_full',
                label: 'Due ${formatInr(quick.fullDue)}',
                selected: chip == _Chip.full,
                onSelected: closed || !quick.fullDue.isPositive
                    ? null
                    : (bool _) => _setAmount(quick.fullDue),
              ),
              if (canClose)
                _chip(
                  key: 'chip_close',
                  label: 'Full balance ${formatInr(p.outstanding)}',
                  selected: chip == _Chip.close,
                  onSelected: (bool _) =>
                      _setAmount(p.outstanding, close: true),
                ),
              _chip(
                key: 'chip_partial',
                label: 'Partial',
                selected: chip == _Chip.partial,
                onSelected: closed
                    ? null
                    : (bool _) {
                        setState(() {
                          _partialPicked = true;
                          _closePicked = false;
                          _waive = false;
                        });
                        _amountFocus.requestFocus();
                      },
              ),
              _chip(
                key: 'chip_advance',
                label: 'Advance ${formatInr(quick.advance)}',
                selected: chip == _Chip.advance,
                onSelected: closed || !quick.advance.isPositive
                    ? null
                    : (bool _) => _setAmount(quick.advance),
              ),
            ],
          ),
          if (!closed) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            SplitSummaryLine(
              key: const ValueKey<String>('after_line'),
              text: waiving
                  ? 'Cash ${formatInr(amount)} + waived ${formatInr(waived)}'
                        ' = closes the loan'
                  : late
                  ? 'After this: excess of ${formatInr(p.excess + amount)} '
                        'to review'
                  : 'After this: '
                        '${formatInr(after.isNegative ? Money.zero : after)} '
                        'outstanding${after.isZero ? ' · closes the loan' : ''}',
              color: closesLoan ? AppColors.collected : AppColors.textPrimary,
            ),
          ],
          if (short) ...<Widget>[
            const SizedBox(height: AppSpacing.xs),
            const Text(
              'Short amounts are added to the end of the schedule.',
              key: ValueKey<String>('short_helper'),
              style: AppTextStyles.bodySm,
            ),
          ],
          if (!closed) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _moreOptions(
              today: today,
              paidOn: paidOn,
              closed: closed,
              waiving: waiving,
              extra: <Widget>[
                if (showWaive) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  ..._waiveFields(
                    errors,
                    waiving: waiving,
                    outstanding: p.outstanding,
                    waived: waived,
                  ),
                ],
                if (isOwner && c.isActive) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  ListTile(
                    key: const ValueKey<String>('rollover_card'),
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.autorenew,
                      color: AppColors.primary,
                    ),
                    title: const Text(
                      'Roll over this loan',
                      style: AppTextStyles.bodyMd,
                    ),
                    subtitle: Text(
                      'Settle ${formatInr(p.outstanding)} into a new loan',
                      style: AppTextStyles.bodySmTabular,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _openRollover,
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
      footer: _saveBar(
        view: view,
        errors: errors,
        onPressed: !canSubmit
            ? null
            : waiving
            ? () => unawaited(_confirmWaiver(view, paidOn, split, errors))
            : () => unawaited(_confirm(view, paidOn, errors)),
        label: _saveLabel(
          closesLoan: closesLoan,
          amountValid: amountErrors.isEmpty,
          amount: amount,
        ),
      ),
    );
  }

  /// Date, mode, account, reference, note and attachments (both loan
  /// kinds), inside More options.
  List<Widget> _entryFields({
    required CivilDate today,
    required CivilDate paidOn,
    required bool closed,
    required bool waiving,
  }) => <Widget>[
    DateField(
      fieldKey: const ValueKey<String>('pay_date'),
      label: 'Date of collection',
      value: paidOn,
      first: today.addDays(-maxBackdateDays),
      last: today,
      onChanged: (CivilDate d) => setState(() => _date = d),
    ),
    const SizedBox(height: AppSpacing.md),
    Text(
      'Payment mode',
      style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
    ),
    const SizedBox(height: AppSpacing.sm),
    PaymentModeSelector(
      selected: _mode,
      onChanged: (PaymentMode m) => setState(() => _mode = m),
    ),
    // Owners with a Vault only (E-1); a waiver close is not stamped.
    if (!waiving)
      AccountPickerField(
        type: TxType.payment,
        paymentMode: _mode,
        picked: _accountId,
        enabled: !_gate.saving,
        onPicked: (String id) => setState(() => _accountId = id),
      ),
    const SizedBox(height: AppSpacing.md),
    TextField(
      key: const ValueKey<String>('pay_reference'),
      controller: _reference,
      maxLength: 60,
      decoration: const InputDecoration(
        labelText: 'Reference (optional)',
        hintText: 'UPI ref / receipt no.',
        counterText: '',
      ),
    ),
    const SizedBox(height: AppSpacing.md),
    TextField(
      key: const ValueKey<String>('pay_note'),
      controller: _note,
      textCapitalization: TextCapitalization.sentences,
      maxLength: 200,
      decoration: const InputDecoration(
        labelText: 'Internal note (optional)',
        counterText: '',
      ),
    ),
    // A waiver close writes its own entries without files; add them to
    // the payment afterwards from the ledger.
    if (!closed && !waiving) ...<Widget>[
      const SizedBox(height: AppSpacing.md),
      PendingAttachmentsField(
        files: _files,
        enabled: !_gate.saving,
        onChanged: (List<PreparedAttachment> f) => setState(() => _files = f),
      ),
    ],
  ];

  /// Record Payment for an interest loan (Stitch v2 `914a3f8e…`): interest
  /// due now and principal pills, Interest only / Interest + principal /
  /// Full balance chips, the one-line split from `previewAllocation` that
  /// opens the full split card, and the payoff refusal. No rollover
  /// (interest loans are not rolled over in Phase 1).
  Widget _interestForm(ContractView view, InterestProjection ip) {
    final today = ref.watch(todayProvider);
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final c = view.contract;
    final paidOn = _date ?? today;
    final closed = !c.isActive || ip.isClosed;
    final f = InterestPaymentFigures.of(ip, paidOn);
    final payoff = f.payoff;
    final hasPrincipalChip = f.principalDue.isPositive;
    final withPrincipal = f.interestDueNow + f.principalDue;
    if (!_prefilled) {
      _prefilled = true;
      final first = hasPrincipalChip ? withPrincipal : f.interestDueNow;
      if (!closed && first.isPositive) {
        _amountText.text = formatInrPlain(first);
        _amount = first;
      }
    }
    final amount = _amount ?? Money.zero;
    final canClose = !closed && payoff.isPositive;
    final chip = _closePicked && canClose
        ? _Chip.close
        : _partialPicked
        ? _Chip.partial
        : amount == payoff && canClose
        ? _Chip.close
        : hasPrincipalChip && amount == withPrincipal
        ? _Chip.withPrincipal
        : amount == f.interestDueNow && amount.isPositive
        ? _Chip.interestOnly
        : _Chip.partial;
    final showWaive = isOwner && chip == _Chip.close;
    final waiving = showWaive && _waive;
    final waiver = WaiverSplit(cash: amount, outstanding: payoff);
    final amountErrors = waiving
        ? <String>[if (waiver.error != null) waiver.error!]
        : <String>[
            if (!amount.isPositive) 'Amount must be more than ₹0.',
            if (amount > payoff)
              'The most this loan can take on this date is '
                  '${formatInr(payoff)} (payoff).',
          ];
    final errors = _errors(amountErrors, waiving: waiving);
    final preview = !closed && !waiving && amountErrors.isEmpty
        ? ip.previewAllocation(amount, paidOn)
        : null;
    final closesLoan = waiving || (preview?.closesLoan ?? false);
    final canSubmit = !closed && _gate.canSave(errors);
    final rateBps = ip.rateBpsFor(ip.nextDue?.date ?? paidOn);
    final waived = waiver.waiver.isNegative ? Money.zero : waiver.waiver;

    return PaymentSheetFrame(
      key: const ValueKey<String>('record_payment_sheet'),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _titleBar(
            '${c.borrowerName} · ${loanName(c)} · '
            '${frequencyLabel(c.frequency)} · '
            '${rateShortLabel(rateBps, c)}',
            subtitleKey: const ValueKey<String>('interest_pay_subtitle'),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (!closed) InterestDueHeader(figures: f),
          if (closed) ...<Widget>[
            const LedgerBanner(
              key: ValueKey<String>('closed_note'),
              text: 'This loan is closed. Payments can no longer be recorded.',
              kind: StatusKind.neutral,
              icon: Icons.lock_outline,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          _amountInput(errors, waiving: waiving, closed: closed),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: <Widget>[
              if (f.interestDueNow.isPositive)
                _chip(
                  key: 'chip_interest_only',
                  label: 'Interest only ${formatInr(f.interestDueNow)}',
                  selected: chip == _Chip.interestOnly,
                  onSelected: closed
                      ? null
                      : (bool _) => _setAmount(f.interestDueNow),
                ),
              if (hasPrincipalChip)
                _chip(
                  key: 'chip_with_principal',
                  label: 'Interest + ${formatInr(f.principalDue)} principal',
                  selected: chip == _Chip.withPrincipal,
                  onSelected: closed
                      ? null
                      : (bool _) => _setAmount(withPrincipal),
                ),
              if (canClose)
                _chip(
                  key: 'chip_close',
                  label: 'Full balance ${formatInr(payoff)}',
                  selected: chip == _Chip.close,
                  onSelected: (bool _) => _setAmount(payoff, close: true),
                ),
            ],
          ),
          if (preview != null && amount.isPositive) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            SplitSummaryLine(
              key: const ValueKey<String>('split_summary'),
              text: <String>[
                '${formatInr(preview.interest)} interest',
                if (preview.deferred.isPositive)
                  '${formatInr(preview.deferred)} deferred',
                '${formatInr(preview.principal)} principal',
                if (preview.closesLoan) 'closes the loan',
              ].join(' · '),
              color: preview.closesLoan
                  ? AppColors.collected
                  : AppColors.textPrimary,
              expanded: _splitOpen,
              onExpandedChanged: (bool open) =>
                  setState(() => _splitOpen = open),
              detail: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  InterestSplitCard(split: preview),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Overdue interest is cleared first, then this period’s '
                    'interest, then principal.',
                    key: ValueKey<String>('interest_helper'),
                    style: AppTextStyles.bodySm,
                  ),
                ],
              ),
            ),
          ],
          if (waiving) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            Text(
              'Cash ${formatInr(amount)} + waived ${formatInr(waived)} '
              '= closes the loan',
              key: const ValueKey<String>('after_line'),
              style: AppTextStyles.labelLgTabular.copyWith(
                color: AppColors.collected,
              ),
            ),
          ],
          if (!closed) ...<Widget>[
            const SizedBox(height: AppSpacing.md),
            _moreOptions(
              today: today,
              paidOn: paidOn,
              closed: closed,
              waiving: waiving,
              extra: <Widget>[
                if (showWaive) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  ..._waiveFields(
                    errors,
                    waiving: waiving,
                    outstanding: payoff,
                    waived: waived,
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
      footer: _saveBar(
        view: view,
        errors: errors,
        onPressed: !canSubmit
            ? null
            : waiving
            ? () => unawaited(_confirmWaiver(view, paidOn, waiver, errors))
            : () => unawaited(_confirm(view, paidOn, errors, split: preview)),
        label: _saveLabel(
          closesLoan: closesLoan,
          amountValid: amountErrors.isEmpty,
          amount: amount,
        ),
      ),
    );
  }
}

final class _Saved {
  const _Saved({
    required this.amount,
    required this.balance,
    required this.closed,
    required this.queued,
    required this.phone,
    required this.message,
    this.waived = Money.zero,
    this.principalAfter,
  });

  /// Interest loans: the principal left after this payment.
  final Money? principalAfter;
  final Money waived;
  final Money amount;
  final Money balance;
  final bool closed;
  final bool queued;
  final String phone;
  final String message;
}

/// The `/contracts/{id}/pay` page: [RecordPaymentSheet] as a bottom sheet
/// (compact) or a dialog (wider), over the contract page.
Page<void> recordPaymentPage(GoRouterState state) {
  final id = state.pathParameters['id']!;
  return AdaptiveSheetPage<void>(
    selfScrolling: true,
    key: state.pageKey,
    name: state.name,
    builder: (BuildContext _) => RecordPaymentSheet(contractId: id),
  );
}
