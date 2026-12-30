import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/activity/activity_builder.dart'
    show vaultAccountLabel;
import '../../../../domain/ledger/vault_accounts.dart' show cashAccountId;
import '../../../../domain/ledger/vault_ledger.dart'
    show negativeBalanceWarning;
import '../../../../domain/ledger/vault_statement.dart' show vaultAccountName;
import '../../../../domain/models/models.dart';
import '../../application/account_stamp.dart';
import '../../application/vault_providers.dart';
import '../vault_form_support.dart' show vaultPickableAccounts;
import 'vault_negative_warning.dart';

/// The account [AccountPickerField] shows for [type] / [picked] /
/// [paymentMode], or null when it shows no picker (no Vault, a collector,
/// or accounts still loading). Review pages use this to name the account.
VaultAccount? shownPickerAccount(
  WidgetRef ref, {
  required TxType type,
  required String? picked,
  PaymentMode? paymentMode,
}) {
  final stamp = ref.watch(accountStampProvider);
  if (!stamp.showPicker) return null;
  final accounts = vaultPickableAccounts(
    ref.watch(vaultAccountsProvider).value ?? const <VaultAccount>[],
  );
  if (accounts.isEmpty) return null;
  VaultAccount? byId(String? id) {
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  return byId(picked ?? stamp.defaultFor(type, paymentMode: paymentMode)) ??
      byId(cashAccountId) ??
      accounts.first;
}

/// The Vault **Account** picker of the loan and payment flows (E-1, Gate 1;
/// Stitch v13): "Paid out from" on a disbursement, "Into account" on a
/// payment.
///
/// Shown to owners only, once the Vault is set up
/// ([AccountStamp.showPicker]); before set-up and for collectors it renders
/// nothing (E-2) and the save stamps silently. It offers the unarchived
/// accounts, Cash first, and marks the default bank with a "Default" pill.
///
/// The form keeps only the owner's pick: [picked] is null until the owner
/// touches the field, and the field then shows the default for [type] and
/// [paymentMode] (Cash → Cash; UPI / bank → the default bank, or Cash). So
/// it re-defaults on every mode change until touched. Pass the same
/// [picked] to the save, which stamps `stampFor(type, picked: picked)`.
///
/// B-3: on a payout, pass [outflow] and [outflowOn] (the net disbursed and
/// the disbursement date). When that would take the shown account below
/// ₹0 on that date, an amber [VaultNegativeWarning] shows under the field.
/// It is a warning only: it never becomes a form error or blocks the save.
class AccountPickerField extends ConsumerWidget {
  const AccountPickerField({
    required this.type,
    required this.picked,
    required this.onPicked,
    this.paymentMode,
    this.enabled = true,
    this.fieldKey = const ValueKey<String>('account_picker'),
    this.outflow,
    this.outflowOn,
    super.key,
  });

  /// [TxType.disbursement] or [TxType.payment].
  final TxType type;
  final PaymentMode? paymentMode;

  /// The owner's pick, or null while untouched (the default shows).
  final String? picked;
  final ValueChanged<String> onPicked;
  final bool enabled;
  final Key fieldKey;

  /// The payout amount and its date, for the B-3 warning (disbursement
  /// only; null shows no warning).
  final Money? outflow;
  final CivilDate? outflowOn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // No Vault, a collector, or still loading: nothing to pick (a save now
    // stamps the default).
    final shown = shownPickerAccount(
      ref,
      type: type,
      picked: picked,
      paymentMode: paymentMode,
    );
    if (shown == null) return const SizedBox.shrink();
    final stamp = ref.watch(accountStampProvider);
    final accounts = vaultPickableAccounts(
      ref.watch(vaultAccountsProvider).value ?? const <VaultAccount>[],
    );
    final value = shown.id;
    final payout = type == TxType.disbursement;
    final defaultBank = stamp.defaultBankId;

    Widget row(VaultAccount a) => Row(
      children: <Widget>[
        Flexible(
          child: Text(
            vaultAccountLabel(a),
            style: AppTextStyles.bodyLgTabular,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (a.id == defaultBank) ...<Widget>[
          const SizedBox(width: AppSpacing.sm),
          const StatusPill(label: 'Default', kind: StatusKind.collected),
        ],
      ],
    );

    final amount = outflow;
    final on = outflowOn;
    final flows = payout && amount != null && on != null
        ? ref.watch(vaultFlowsProvider).value
        : null;
    final warning = flows == null
        ? null
        : negativeBalanceWarning(flows, value, on!, amount!);

    final field = Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: KeyedSubtree(
        key: fieldKey,
        child: DropdownButtonFormField<String>(
          // A new value (mode change re-default) rebuilds the field.
          key: ValueKey<String>('account_picker_$value'),
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: payout ? 'Paid out from' : 'Into account',
            helperText: _helper(payout, defaultBank),
            helperMaxLines: 2,
            constraints: const BoxConstraints(minHeight: AppSizes.inputHeight),
          ),
          items: <DropdownMenuItem<String>>[
            for (final a in accounts)
              DropdownMenuItem<String>(value: a.id, child: row(a)),
          ],
          onChanged: enabled
              ? (String? id) {
                  if (id != null) onPicked(id);
                }
              : null,
        ),
      ),
    );
    if (warning == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        field,
        const SizedBox(height: AppSpacing.sm),
        VaultNegativeWarning(
          key: const ValueKey<String>('account_picker_warning'),
          warning: warning,
          accountName: vaultAccountName(value, accounts),
          on: on!,
        ),
      ],
    );
  }

  String _helper(bool payout, String? defaultBank) {
    if (payout) return 'Loans are paid out from Cash unless you choose.';
    return switch (paymentMode) {
      null || PaymentMode.cash => 'Cash payments go to Cash.',
      PaymentMode.upi || PaymentMode.bank =>
        defaultBank == null
            ? 'No bank account yet, so UPI and bank go to Cash.'
            : 'UPI and bank payments go to the default bank.',
    };
  }
}
