import '../../core/money/inr_format.dart';
import '../../core/money/money.dart';
import '../models/contract.dart';

/// Longest loan name accepted (the forms, the repository and the rules).
const int maxLoanNameLength = 40;

/// "Loan #04 · ₹1,50,000": the name of a loan the owner has not named (its
/// number and sanctioned total).
String defaultLoanName(int loanNo, Money sanctioned) =>
    'Loan #${loanNo.toString().padLeft(2, '0')} · ${formatInr(sanctioned)}';

/// The loan's own name, or [defaultLoanName] when it has none.
String loanName(Contract c) =>
    normalizedLoanName(c.name) ?? defaultLoanName(c.loanNo, c.sanctioned);

/// True when the owner has given the loan a name.
bool hasLoanName(Contract c) => normalizedLoanName(c.name) != null;

/// The name to store: trimmed, inner runs of spaces collapsed; null for
/// "use the default".
String? normalizedLoanName(String? raw) {
  final n = raw?.trim().replaceAll(RegExp(r'\s+'), ' ');
  return n == null || n.isEmpty ? null : n;
}

/// The error for a typed loan name, or null when it is fine (empty is
/// fine: the loan keeps its default name).
String? loanNameError(String? raw) {
  final n = normalizedLoanName(raw);
  if (n != null && n.length > maxLoanNameLength) {
    return 'Use $maxLoanNameLength characters or fewer';
  }
  return null;
}
