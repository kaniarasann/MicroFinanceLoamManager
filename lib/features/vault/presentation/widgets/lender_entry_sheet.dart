import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/currency_field.dart';
import '../../../../core/widgets/form_gate.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../../../domain/ledger/lender_interest.dart';
import '../../../../domain/ledger/vault_accounts.dart';
import '../../../../domain/ledger/vault_ledger.dart';
import '../../../../domain/ledger/vault_validation.dart';
import '../../../../domain/models/models.dart';
import '../../../contracts/presentation/widgets/date_field.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/vault_actions.dart';
import '../../application/vault_home_view.dart' show vaultAccountName;
import '../../application/vault_providers.dart';
import '../../data/vault_repository.dart' show VaultSnapshot;
import '../vault_form_support.dart';
import 'vault_account_field.dart';
import 'vault_negative_warning.dart';

/// The three lender entry types, in the order the lender detail offers
/// them.
const List<VaultEntryType> lenderEntryTypes = <VaultEntryType>[
  VaultEntryType.lenderInterestPaid,
  VaultEntryType.lenderPrincipalRepaid,
  VaultEntryType.lenderReceived,
];

/// Opens Record interest / Repay principal / Money received for
/// [lenderId]: a bottom sheet on phones, a dialog (max 560) on wider
/// windows. Resolves to true when the entry was recorded.
Future<bool?> showLenderEntrySheet(
  BuildContext context, {
  required String lenderId,
  required VaultEntryType type,
}) => showAdaptiveSheet<bool>(
  context,
  (BuildContext _) => LenderEntrySheet(lenderId: lenderId, type: type),
);

/// `/vault/lenders/:id/interest` (the lender-interest notification's deep
/// link): Record interest as a sheet / dialog over the lender.
Page<void> lenderInterestPage(GoRouterState state) => AdaptiveSheetPage<void>(
  key: state.pageKey,
  name: state.name,
  builder: (BuildContext _) => LenderEntrySheet(
    lenderId: state.pathParameters['id']!,
    type: VaultEntryType.lenderInterestPaid,
  ),
);

/// What the lender form validates against (frozen while saving).
typedef _LenderEntryView = ({VaultFormView v, VaultLender lender});

/// Money received from / principal repaid to / interest paid to a lender
/// (C-1, D-2): amount, account (unarchived; the default bank first picked
/// when there is one), date (Vault start ≤ date ≤ today) and an optional
/// note. `validateVaultEntry` (the repository's own validator) is the one
/// error list; for a principal repayment it is given the lender's
/// `maxRepayable(date)` from the replay, so a repayment above the
/// outstanding on its date is blocked with a message (D-2). A repayment or
/// interest payment that takes the account below ₹0 warns (B-3) but never
/// blocks. Record interest starts at the interest due.
class LenderEntrySheet extends ConsumerStatefulWidget {
  const LenderEntrySheet({
    required this.lenderId,
    required this.type,
    super.key,
  });

  final String lenderId;
  final VaultEntryType type;

  static String titleOf(VaultEntryType t) => switch (t) {
    VaultEntryType.lenderInterestPaid => 'Record interest',
    VaultEntryType.lenderPrincipalRepaid => 'Repay principal',
    _ => 'Money received',
  };

  @override
  ConsumerState<LenderEntrySheet> createState() => _LenderEntrySheetState();
}

class _LenderEntrySheetState extends ConsumerState<LenderEntrySheet>
    with VaultFormSave<LenderEntrySheet> {
  final TextEditingController _amountText = TextEditingController();
  final TextEditingController _note = TextEditingController();
  Money? _amount;
  String? _accountId;
  CivilDate? _on;
  bool _prefilled = false;

  bool get _isInterest => widget.type == VaultEntryType.lenderInterestPaid;
  bool get _isRepay => widget.type == VaultEntryType.lenderPrincipalRepaid;

  @override
  void dispose() {
    _amountText.dispose();
    _note.dispose();
    super.dispose();
  }

  LenderState _replay(_LenderEntryView f, CivilDate asOf) => replayLender(
    f.lender,
    f.v.vault.entries,
    asOf: asOf,
    startOn: f.v.settings.startOn,
  );

  List<FieldError> _errors(_LenderEntryView f, CivilDate on, String account) =>
      validateVaultEntry(
        type: widget.type,
        amount: _amount ?? Money.zero,
        on: on,
        accountId: account,
        accounts: f.v.vault.accounts,
        startOn: f.v.settings.startOn,
        today: f.v.today,
        lenderId: f.lender.id,
        lenderName: f.lender.name,
        lenderOutstanding: _isRepay ? _replay(f, on).maxRepayable(on) : null,
        note: _note.text,
      );

  /// The default bank when it is pickable, else Cash.
  static String _defaultAccount(VaultSnapshot vault) {
    final id = vault.defaultBankId;
    final ok =
        id != null &&
        vault.accounts.any((VaultAccount a) => a.id == id && !a.archived);
    return ok ? id : cashAccountId;
  }

  @override
  Widget build(BuildContext context) {
    final view = watchVaultFormView(ref);
    final lenders = ref.watch(vaultLendersProvider);
    if (view == null || !lenders.hasValue) return const VaultSheetLoading();
    final lender = lenders.requireValue
        .where((VaultLender l) => l.id == widget.lenderId)
        .firstOrNull;
    if (lender == null) return _missing();
    final f = gate.frozenOr<_LenderEntryView>((v: view, lender: lender));
    final v = f.v;
    final on = _on ?? v.today;
    final account = _accountId ?? _defaultAccount(v.vault);
    final today = _replay(f, v.today);
    if (_isInterest && !_prefilled) {
      // Record interest starts at what is due (the owner may change it).
      _prefilled = true;
      if (today.interestDue.isPositive) {
        _amount = today.interestDue;
        _amountText.text = formatInrPlain(today.interestDue);
      }
    }
    final errors = _errors(f, on, account);
    final busy = gate.saving;
    final amount = _amount ?? Money.zero;
    final warning =
        widget.type == VaultEntryType.lenderReceived || !amount.isPositive
        ? null
        : negativeBalanceWarning(v.flows, account, on, amount);
    final balances = vaultBalancesOn(v.flows, v.vault.accounts, on);
    final title = LenderEntrySheet.titleOf(widget.type);

    return Column(
      key: const ValueKey<String>('lender_entry_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(title: title, subtitle: lender.name, busy: busy),
        const SizedBox(height: AppSpacing.md),
        ..._facts(f, on, today),
        CurrencyField(
          key: const ValueKey<String>('lender_entry_amount'),
          controller: _amountText,
          label: 'Amount',
          enabled: !busy,
          errorText: gate.errorFor(errors, VaultFields.amount),
          onChanged: (Money? m) => setState(() {
            _amount = m;
            gate.touch(VaultFields.amount);
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        VaultAccountField(
          fieldKey: const ValueKey<String>('lender_entry_account'),
          label: widget.type == VaultEntryType.lenderReceived
              ? 'Into account'
              : 'From account',
          accounts: vaultPickableAccounts(v.vault.accounts),
          value: account,
          enabled: !busy,
          balanceOf: balances.of,
          errorText: gate.errorFor(errors, VaultFields.accountId),
          onChanged: (String id) => setState(() {
            _accountId = id;
            gate.touch(VaultFields.accountId);
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        DateField(
          fieldKey: const ValueKey<String>('lender_entry_date'),
          label: 'Date',
          value: on,
          first: v.settings.startOn,
          last: v.today,
          errorText: gate.errorFor(errors, VaultFields.on),
          onChanged: (CivilDate d) {
            if (busy) return;
            setState(() {
              _on = d;
              gate.touch(VaultFields.on);
            });
          },
        ),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('lender_entry_note'),
          controller: _note,
          enabled: !busy,
          maxLength: maxVaultNote,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (String _) => setState(() => gate.touch(VaultFields.note)),
          decoration: InputDecoration(
            labelText: 'Note (optional)',
            errorText: gate.errorFor(errors, VaultFields.note),
            counterText: '',
          ),
        ),
        if (warning != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          VaultNegativeWarning(
            key: const ValueKey<String>('lender_entry_warning'),
            warning: warning,
            accountName: vaultAccountName(account, v.vault.accounts),
            on: on,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Text(
          'Saved to the Vault for ${FinancialYear.of(on).label}.',
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyMdTabular.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        ...failureBanner('lender_entry_failure'),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          key: const ValueKey<String>('lender_entry_save'),
          onPressed: busy
              ? null
              : () => unawaited(
                  runVaultSave(
                    errors: errors,
                    freeze: f,
                    done: '$title saved',
                    write: () => ref
                        .read(vaultActionsProvider)
                        .recordLenderEntry(
                          lenderId: lender.id,
                          type: widget.type,
                          amount: amount,
                          on: on,
                          accountId: account,
                          note: _note.text,
                        ),
                  ),
                ),
          child: busy ? VaultFormSave.savingIndicator : Text(title),
        ),
      ],
    );
  }

  /// The lender figures the form is about: interest due / paid in advance
  /// for interest, the outstanding (and the most that may be repaid on the
  /// chosen date) for a repayment.
  List<Widget> _facts(_LenderEntryView f, CivilDate on, LenderState today) {
    final lines = <String>[
      if (_isInterest) ...<String>[
        'Interest due ${formatInr(today.interestDue)}',
        if (today.paidInAdvance.isPositive)
          'Paid in advance ${formatInr(today.paidInAdvance)}',
        if (today.nextDue != null)
          'Next due ${formatCivilDate(today.nextDue!.dueOn)} · '
              '${formatInr(today.nextDue!.payable)}',
      ],
      if (_isRepay) ...<String>[
        'Outstanding ${formatInr(today.outstandingPrincipal)}',
        if (on != f.v.today)
          'Up to ${formatInr(_replay(f, on).maxRepayable(on))} on '
              '${formatCivilDate(on)}',
      ],
      if (widget.type == VaultEntryType.lenderReceived)
        'Outstanding ${formatInr(today.outstandingPrincipal)}',
    ];
    return <Widget>[
      for (final l in lines)
        Text(
          l,
          style: AppTextStyles.bodyMdTabular.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      const SizedBox(height: AppSpacing.md),
    ];
  }

  Widget _missing() => const Column(
    key: ValueKey<String>('lender_entry_missing'),
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      VaultSheetHeader(title: 'Lender not found', busy: false),
      SizedBox(height: AppSpacing.md),
      LedgerBanner(
        text: 'This lender is not on this phone yet. Try again once it syncs.',
        kind: StatusKind.upcoming,
        icon: Icons.cloud_off_outlined,
      ),
    ],
  );
}
