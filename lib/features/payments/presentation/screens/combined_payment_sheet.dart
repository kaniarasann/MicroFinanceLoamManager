import 'dart:async';

import 'package:flutter/material.dart';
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
import '../../../../domain/ledger/combined_payment.dart';
import '../../../../domain/ledger/validators.dart' show LedgerFields;
import '../../../../domain/models/models.dart';
import '../../../attachments/application/attachment_providers.dart'
    show AttachmentActions, PreparedAttachment, attachmentActionsProvider;
import '../../../attachments/presentation/widgets/pending_attachments_field.dart';
import '../../../borrowers/application/borrower_providers.dart';
import '../../../company/application/members_providers.dart';
import '../../../contracts/application/contract_providers.dart';
import '../../../contracts/presentation/widgets/date_field.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/combined_payment_providers.dart';
import '../../application/payment_providers.dart';
import '../../data/payment_repository.dart';
import '../../../vault/presentation/widgets/account_picker_field.dart';
import '../widgets/payment_mode_selector.dart';

/// FormGate id of the "only one loan has a share" error (the repository
/// refuses a combined payment with fewer than 2 shares).
const String _singleLoanField = 'combinedSingleLoan';

/// Opens [CombinedPaymentSheet] for [borrowerId]: a bottom sheet on
/// compact windows, a dialog (max width 560) on wider ones. [paidOn]
/// (e.g. the calendar day) is clamped to the allowed collection dates.
Future<void> showCombinedPaymentSheet(
  BuildContext context, {
  required String borrowerId,
  CivilDate? paidOn,
}) => showAdaptiveSheet<void>(
  context,
  (BuildContext _) =>
      CombinedPaymentSheet(borrowerId: borrowerId, initialDate: paidOn),
);

/// One cash handover split across several of a borrower's loans (Stitch
/// C1 / C2 / C3): the amount received, date, mode, reference, note and
/// files once, then a share per loan (defaulting to the suggested split)
/// and one live summary banner. Owners and collectors record.
class CombinedPaymentSheet extends ConsumerStatefulWidget {
  const CombinedPaymentSheet({
    required this.borrowerId,
    this.initialDate,
    super.key,
  });

  final String borrowerId;

  /// The collection date to start from (defaults to today).
  final CivilDate? initialDate;

  @override
  ConsumerState<CombinedPaymentSheet> createState() =>
      _CombinedPaymentSheetState();
}

class _CombinedPaymentSheetState extends ConsumerState<CombinedPaymentSheet> {
  final TextEditingController _amountText = TextEditingController();
  final TextEditingController _reference = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final Map<String, TextEditingController> _shareText =
      <String, TextEditingController>{};
  final Map<String, Money> _shares = <String, Money>{};
  Money? _amount;
  CivilDate? _date;
  PaymentMode _mode = PaymentMode.cash;

  /// The owner's Vault account pick for the whole payment (null =
  /// untouched: the mode's default). Copied onto every loan's share.
  String? _accountId;

  /// The defaults (amount = Σ due now, suggested split) were applied.
  bool _prefilled = false;

  /// The user typed an amount: a date change no longer resets it.
  bool _amountEdited = false;

  /// The user typed a share: amount / date changes keep the shares.
  bool _sharesEdited = false;

  /// Errors are shown as soon as they apply; Save is disabled meanwhile.
  final FormGate _gate = FormGate.immediate();
  String? _error;

  List<PreparedAttachment> _files = const <PreparedAttachment>[];
  late final AttachmentActions _attachments;

  @override
  void initState() {
    super.initState();
    _attachments = ref.read(attachmentActionsProvider);
  }

  @override
  void dispose() {
    if (_files.isNotEmpty) unawaited(_attachments.discardPrepared(_files));
    _amountText.dispose();
    _reference.dispose();
    _note.dispose();
    for (final c in _shareText.values) {
      c.dispose();
    }
    super.dispose();
  }

  CivilDate _clamp(CivilDate d, CivilDate today) {
    final first = today.addDays(-maxBackdateDays);
    if (d.isAfter(today)) return today;
    if (d.isBefore(first)) return first;
    return d;
  }

  TextEditingController _controllerFor(String id) =>
      _shareText.putIfAbsent(id, TextEditingController.new);

  void _setShareText(String id, Money m) {
    _shares[id] = m;
    _controllerFor(id).text = m.isPositive ? formatInrPlain(m) : '';
  }

  /// Fills every share with [suggestCombinedSplit] of the amount.
  void _applySuggested(List<CombinedPaymentLoan> loans) {
    final split = suggestCombinedSplit(<CombinedLoanDue>[
      for (final l in loans) l.due,
    ], _amount ?? Money.zero);
    for (final e in split.entries) {
      _setShareText(e.key, e.value);
    }
  }

  void _setAmountText(Money m) {
    _amount = m.isPositive ? m : null;
    _amountText.text = m.isPositive ? formatInrPlain(m) : '';
  }

  List<CombinedPaymentLoan> _loansOn(CivilDate paidOn) =>
      ref.read(combinedPaymentDuesProvider(widget.borrowerId, paidOn)).value ??
      const <CombinedPaymentLoan>[];

  void _onAmountChanged(Money? m, List<CombinedPaymentLoan> loans) {
    setState(() {
      _amount = m;
      _amountEdited = true;
      _gate.touch(LedgerFields.amount);
      if (!_sharesEdited) _applySuggested(loans);
    });
  }

  void _onShareChanged(String id, Money? m) {
    setState(() {
      _shares[id] = m ?? Money.zero;
      _sharesEdited = true;
      _gate.touch(LedgerFields.combinedShare(id));
    });
  }

  /// A new date recomputes the dues and caps; the untouched amount and
  /// shares follow them.
  void _onDateChanged(CivilDate d) {
    final loans = _loansOn(d);
    setState(() {
      _date = d;
      if (!_amountEdited) _setAmountText(combinedDueNow(loans));
      if (!_sharesEdited) _applySuggested(loans);
    });
  }

  void _useSuggested(List<CombinedPaymentLoan> loans) {
    setState(() {
      _sharesEdited = false;
      _applySuggested(loans);
    });
  }

  Map<String, Money> _sharesOf(List<CombinedPaymentLoan> loans) =>
      <String, Money>{
        for (final l in loans)
          l.due.contractId: _shares[l.due.contractId] ?? Money.zero,
      };

  /// The single error list: [validateCombinedSplit] plus the repository's
  /// "at least 2 loans" rule.
  List<FieldError> _errors(
    List<CombinedPaymentLoan> loans,
    Money total,
    Map<String, Money> shares,
  ) {
    final positive = shares.values.where((Money m) => m.isPositive).length;
    return <FieldError>[
      for (final e in validateCombinedSplit(
        <CombinedLoanDue>[for (final l in loans) l.due],
        total,
        shares,
      ))
        FieldError(e.field, e.message),
      if (positive == 1)
        const FieldError(
          _singleLoanField,
          'Only one loan has a share. Use Record payment on that loan '
          'instead.',
        ),
    ];
  }

  void _close() => Navigator.of(context).maybePop();

  Future<void> _save({
    required Borrower borrower,
    required List<CombinedPaymentLoan> loans,
    required Money total,
    required Map<String, Money> shares,
    required CivilDate paidOn,
    required List<FieldError> errors,
  }) async {
    final ok = _gate.trySubmit(errors, freeze: loans, revealIn: context);
    setState(() {
      if (ok) _error = null;
    });
    if (!ok) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final share = ref.read(inviteShareServiceProvider);
    final navigator = Navigator.of(context);
    final mode = _mode;
    final parts = <(CombinedPaymentLoan, Money)>[
      for (final l in loans)
        if ((shares[l.due.contractId] ?? Money.zero).isPositive)
          (l, shares[l.due.contractId]!),
    ];
    try {
      final r = await ref
          .read(paymentActionsProvider)
          .recordCombined(
            borrower: borrower,
            parts: <(ContractView, Money)>[
              for (final (l, m) in parts) (l.view, m),
            ],
            paidOn: paidOn,
            mode: mode,
            reference: _reference.text,
            note: _note.text,
            accountId: _accountId,
            attachments: _files,
          );
      // Saved with the payment: nothing left to discard.
      _files = const <PreparedAttachment>[];
      final receipt = combinedReceiptText(
        borrowerName: borrower.name,
        paidOn: paidOn,
        mode: mode,
        parts: <CombinedReceiptPart>[
          for (var i = 0; i < parts.length; i++)
            CombinedReceiptPart(
              loanName: parts[i].$1.due.loanName,
              amount: parts[i].$2,
              closes: i < r.parts.length && r.parts[i].closed,
            ),
        ],
      );
      if (mounted) setState(_gate.succeeded);
      final queued = r.outcome == WriteOutcome.queued;
      final phone = borrower.phoneE164;
      // An earlier receipt snackbar (it has an action) would otherwise
      // stay up and hold this one in the queue.
      messenger?.removeCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          key: const ValueKey<String>('combined_snackbar'),
          // With an action a SnackBar persists by default; let it time out.
          persist: false,
          duration: combinedSnackbarDuration,
          content: Text(
            queued
                ? 'Saved · will sync'
                : combinedRecordedCopy(total, parts.length),
            style: AppTextStyles.bodyMdTabular.copyWith(
              color: AppColors.onPrimary,
            ),
          ),
          action: SnackBarAction(
            key: const ValueKey<String>('combined_share_receipt'),
            label: 'Share receipt',
            onPressed: () => unawaited(() async {
              if (!await share.openWhatsApp(phone, receipt)) {
                await share.openSms(phone, receipt);
              }
            }()),
          ),
        ),
      );
      if (navigator.mounted) navigator.pop();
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
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayProvider);
    final paidOn = _date ?? _clamp(widget.initialDate ?? today, today);
    final borrowerAsync = ref.watch(borrowerProvider(widget.borrowerId));
    final duesAsync = ref.watch(
      combinedPaymentDuesProvider(widget.borrowerId, paidOn),
    );
    // Frozen while saving: never re-validate against our own pending write.
    final loans = _gate.frozenOr<List<CombinedPaymentLoan>?>(duesAsync.value);
    final borrower = borrowerAsync.value;
    if (loans == null || borrower == null) {
      final failed = duesAsync.hasError || borrowerAsync.hasError;
      final missing = !borrowerAsync.isLoading && borrower == null;
      return SizedBox(
        key: const ValueKey<String>('combined_payment_loading'),
        height: AppSizes.emptyStateBadge * 2,
        child: Center(
          child: failed || missing
              ? Text(
                  failed
                      ? "Couldn't load this borrower's loans."
                      : 'Borrower not found.',
                  style: AppTextStyles.bodyMd,
                )
              : const CircularProgressIndicator(),
        ),
      );
    }
    final dueNow = combinedDueNow(loans);
    if (!_prefilled) {
      // The fields are not mounted yet: safe to set their text here.
      _prefilled = true;
      _date ??= paidOn;
      _setAmountText(dueNow);
      _applySuggested(loans);
    }
    final total = _amount ?? Money.zero;
    final shares = _sharesOf(loans);
    final errors = _errors(loans, total, shares);
    final unassigned = combinedUnassigned(total, shares);
    final positive = shares.values.where((Money m) => m.isPositive).length;
    final canSave = _gate.canSave(errors);
    final bannerErrors = <String>{
      for (final e in errors)
        if (e.field == LedgerFields.amount || e.field == _singleLoanField)
          e.message,
    };

    return Column(
      key: const ValueKey<String>('combined_payment_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Combined payment · ${borrower.name}',
                    key: const ValueKey<String>('combined_title'),
                    style: AppTextStyles.headlineSm,
                  ),
                  Text(
                    '${loans.length == 1 ? '1 active loan' : '${loans.length} active loans'}'
                    ' · ${formatInr(dueNow)} due now',
                    key: const ValueKey<String>('combined_subtitle'),
                    style: AppTextStyles.bodyMdTabular.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const ValueKey<String>('combined_close'),
              tooltip: 'Close',
              onPressed: _close,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        CurrencyField(
          key: const ValueKey<String>('combined_amount'),
          controller: _amountText,
          large: true,
          label: 'Amount received',
          enabled: !_gate.saving,
          onChanged: (Money? m) => _onAmountChanged(m, loans),
        ),
        const SizedBox(height: AppSpacing.md),
        DateField(
          fieldKey: const ValueKey<String>('combined_date'),
          label: 'Date of collection',
          value: paidOn,
          first: today.addDays(-maxBackdateDays),
          last: today,
          onChanged: _onDateChanged,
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
        // One account for the whole payment (owners with a Vault, E-1).
        AccountPickerField(
          type: TxType.payment,
          paymentMode: _mode,
          picked: _accountId,
          enabled: !_gate.saving,
          onPicked: (String id) => setState(() => _accountId = id),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('combined_reference'),
          controller: _reference,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Reference (optional)',
            hintText: 'UPI ref / receipt no.',
            counterText: '',
          ),
        ),
        // No "matches" at ₹0: the amount error already says what is wrong.
        if (total.isPositive ||
            unassigned.isNegative ||
            total < dueNow) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _SummaryBanner(total: total, dueNow: dueNow, unassigned: unassigned),
        ],
        for (final m in bannerErrors) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.error_outline,
                size: AppSizes.iconSm,
                color: AppColors.overdue,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  m,
                  key: const ValueKey<String>('combined_split_error'),
                  style: AppTextStyles.bodyMdTabular.copyWith(
                    color: AppColors.overdue,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            const Text('Split across loans', style: AppTextStyles.titleMd),
            if (_sharesEdited)
              TextButton(
                key: const ValueKey<String>('combined_use_suggested'),
                onPressed: _gate.saving ? null : () => _useSuggested(loans),
                child: const Text('Use suggested split'),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadii.lgAll,
            border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var i = 0; i < loans.length; i++) ...<Widget>[
                if (i > 0) const Divider(height: AppSizes.borderWidth),
                _LoanShareRow(
                  loan: loans[i],
                  controller: _controllerFor(loans[i].due.contractId),
                  errorText: _gate.errorFor(
                    errors,
                    LedgerFields.combinedShare(loans[i].due.contractId),
                  ),
                  enabled: !_gate.saving,
                  onChanged: (Money? m) =>
                      _onShareChanged(loans[i].due.contractId, m),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('combined_note'),
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'Internal note (optional)',
            counterText: '',
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        PendingAttachmentsField(
          files: _files,
          enabled: !_gate.saving,
          onChanged: (List<PreparedAttachment> f) => setState(() => _files = f),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          Text(
            _error!,
            key: const ValueKey<String>('combined_error'),
            style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const ValueKey<String>('combined_save'),
          onPressed: !canSave
              ? null
              : () => unawaited(
                  _save(
                    borrower: borrower,
                    loans: loans,
                    total: total,
                    shares: shares,
                    paidOn: paidOn,
                    errors: errors,
                  ),
                ),
          child: _gate.saving
              ? const SizedBox.square(
                  dimension: AppSizes.iconSm,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.onPrimary,
                  ),
                )
              : Text(
                  'Record ${formatInr(total)} across '
                  '${positive == 1 ? '1 loan' : '$positive loans'}',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.labelLgTabular.copyWith(
                    color: AppColors.onPrimary,
                  ),
                ),
        ),
        const SizedBox(height: AppSpacing.sm),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              Icons.cloud_done_outlined,
              size: AppSizes.iconSm,
              color: AppColors.textSecondary,
            ),
            SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                'Works offline · syncs automatically',
                style: AppTextStyles.bodySm,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// "Recorded ₹35,000 across 2 loans".
String combinedRecordedCopy(Money total, int loans) =>
    'Recorded ${formatInr(total)} across '
    '${loans == 1 ? '1 loan' : '$loans loans'}';

/// How long the "Recorded … · Share receipt" snackbar stays up.
const Duration combinedSnackbarDuration = Duration(seconds: 8);

/// The one live summary of the split, from [combinedUnassigned]:
/// over-assigned, still to assign, short of what's due, or matching.
class _SummaryBanner extends StatelessWidget {
  const _SummaryBanner({
    required this.total,
    required this.dueNow,
    required this.unassigned,
  });

  final Money total;
  final Money dueNow;
  final Money unassigned;

  @override
  Widget build(BuildContext context) {
    final (String text, StatusKind kind, IconData icon) = unassigned.isNegative
        ? (
            'Shares exceed the amount by ${formatInr(-unassigned)}',
            StatusKind.overdue,
            Icons.error_outline,
          )
        : unassigned.isPositive
        ? (
            '${formatInr(unassigned)} to assign: choose which loans get it '
                '(extra counts as an advance)',
            StatusKind.info,
            Icons.info_outline,
          )
        : total < dueNow
        ? (
            "${formatInr(dueNow - total)} short of what's due",
            StatusKind.upcoming,
            Icons.warning_amber_outlined,
          )
        : (
            'Split matches the amount received',
            StatusKind.collected,
            Icons.check_circle_outline,
          );
    return Semantics(
      liveRegion: true,
      child: LedgerBanner(
        key: const ValueKey<String>('combined_summary_banner'),
        text: text,
        kind: kind,
        icon: icon,
      ),
    );
  }
}

/// One loan: name, "Due now ₹X", "Max ₹Y" and its ₹ share field.
class _LoanShareRow extends StatelessWidget {
  const _LoanShareRow({
    required this.loan,
    required this.controller,
    required this.errorText,
    required this.enabled,
    required this.onChanged,
  });

  final CombinedPaymentLoan loan;
  final TextEditingController controller;
  final String? errorText;
  final bool enabled;
  final ValueChanged<Money?> onChanged;

  @override
  Widget build(BuildContext context) {
    final due = loan.due;
    return Padding(
      key: ValueKey<String>('combined_row_${due.contractId}'),
      padding: AppInsets.cardCompact,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '${due.loanName} · ${formatInr(loan.contract.sanctioned)}',
            style: AppTextStyles.titleMdTabular,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Wrap(
            spacing: AppSpacing.md,
            children: <Widget>[
              Text(
                'Due now ${formatInr(due.dueNow)}',
                style: AppTextStyles.bodyMdTabular,
              ),
              Text(
                'Max ${formatInr(due.cap)}',
                style: AppTextStyles.bodyMdTabular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            label: 'Amount for ${due.loanName}',
            child: CurrencyField(
              key: ValueKey<String>('combined_share_${due.contractId}'),
              controller: controller,
              errorText: errorText,
              enabled: enabled,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
