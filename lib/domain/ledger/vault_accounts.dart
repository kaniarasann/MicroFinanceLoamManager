import '../models/enums.dart';
import '../models/ledger_transaction.dart';

/// The fixed id of the Cash account: every client knows it without a read.
const String cashAccountId = 'cash';

/// The preset expense category that requires a note (C-2).
const String otherCategoryId = 'other';

/// A preset expense category: a code constant with a fixed id, never
/// stored (C-2).
final class ExpenseCategoryPreset {
  const ExpenseCategoryPreset(this.id, this.name);

  final String id;
  final String name;
}

/// Fuel, Salary, Rent, Phone & internet, Travel, Bank charges, Stationery,
/// Other, in display order.
const List<ExpenseCategoryPreset> presetExpenseCategories =
    <ExpenseCategoryPreset>[
      ExpenseCategoryPreset('fuel', 'Fuel'),
      ExpenseCategoryPreset('salary', 'Salary'),
      ExpenseCategoryPreset('rent', 'Rent'),
      ExpenseCategoryPreset('phone', 'Phone & internet'),
      ExpenseCategoryPreset('travel', 'Travel'),
      ExpenseCategoryPreset('bankCharges', 'Bank charges'),
      ExpenseCategoryPreset('stationery', 'Stationery'),
      ExpenseCategoryPreset(otherCategoryId, 'Other'),
    ];

/// The preset with [id], or null for a custom (stored) category.
ExpenseCategoryPreset? presetExpenseCategory(String id) {
  for (final p in presetExpenseCategories) {
    if (p.id == id) return p;
  }
  return null;
}

/// The account a new loan tx is stamped with at save time (E-1, Gate 1).
///
/// - `null` when the Vault is not set up (E-2), and for every type other
///   than disbursement and payment (they never carry an account);
/// - Cash for a disbursement, and for a payment in cash or with no mode;
/// - otherwise (UPI / bank) the default bank, or Cash when there is none.
String? defaultAccountFor({
  required bool vaultEnabled,
  required String? defaultBankId,
  required TxType type,
  PaymentMode? mode,
}) {
  if (!vaultEnabled) return null;
  if (type != TxType.disbursement && type != TxType.payment) return null;
  return _fallback(type, mode, defaultBankId);
}

/// The account [tx]'s money counts in (E-3 fallback).
///
/// A stamped [LedgerTransaction.accountId] naming Cash or one of
/// [accountIds] (archived included) wins. Otherwise, and for an unknown
/// id: a disbursement → Cash; a payment with mode cash or none → Cash;
/// UPI or bank → the *current* [defaultBankId] if it is a known account,
/// else Cash. Only txs written before the Vault (or before this run)
/// follow the current default: new ones are stamped at save (Gate 1).
///
/// Reversals are not resolved here: the Vault books them through the
/// original (`vaultFlows`).
String resolveTxAccount(
  LedgerTransaction tx, {
  required String? defaultBankId,
  required Set<String> accountIds,
}) {
  final stamped = tx.accountId;
  if (stamped != null && _known(stamped, accountIds)) return stamped;
  final bank = defaultBankId != null && _known(defaultBankId, accountIds)
      ? defaultBankId
      : null;
  return _fallback(tx.type, tx.mode, bank);
}

bool _known(String id, Set<String> accountIds) =>
    id == cashAccountId || accountIds.contains(id);

String _fallback(TxType type, PaymentMode? mode, String? defaultBankId) {
  if (type == TxType.disbursement) return cashAccountId;
  return switch (mode) {
    null || PaymentMode.cash => cashAccountId,
    PaymentMode.upi || PaymentMode.bank => defaultBankId ?? cashAccountId,
  };
}
