/// One payment from a borrower split across several of their loans: the
/// per-loan figures, the suggested split, its validation and the shared
/// receipt text. Pure Dart.
library;

import '../../core/money/inr_format.dart';
import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/contract.dart';
import '../models/contract_event.dart';
import '../models/enums.dart';
import '../models/installment.dart';
import '../models/ledger_transaction.dart';
import 'contract_projection.dart';
import 'ledger.dart' show projectAny;
import 'loan_name.dart';
import 'promise_overlay.dart';
import 'validators.dart';

/// One loan's line in a combined payment.
final class CombinedLoanDue {
  const CombinedLoanDue({
    required this.contractId,
    required this.loanNo,
    required this.loanName,
    required this.isInterest,
    required this.dueNow,
    required this.cap,
    this.oldestDueDate,
  });

  final String contractId;
  final int loanNo;
  final String loanName;
  final bool isInterest;

  /// Raw overdue + still open today ([promisableAmount] on paidOn).
  final Money dueNow;

  /// The most this loan may take: upfront, the outstanding
  /// (sanctioned − paid pool, floored at 0); interest, the payoff on
  /// paidOn. The same caps single Record Payment applies.
  final Money cap;

  /// Oldest due date with an unpaid amount; null when nothing is due.
  final CivilDate? oldestDueDate;
}

/// Builds the [CombinedLoanDue] of [contract] as of [paidOn], with the same
/// figures single Record Payment uses:
/// - `dueNow` = [promisableAmount] of [projectAny] replayed on [paidOn];
/// - `cap` = upfront: `max(sanctioned − paidPool, 0)` (the repository's
///   `ContractSnapshot.outstanding`); interest: the engine's
///   `InterestProjection.payoff(paidOn)`.
CombinedLoanDue combinedLoanDueFor({
  required Contract contract,
  required List<Installment> installments,
  required List<LedgerTransaction> transactions,
  required List<ContractEvent> events,
  required CivilDate paidOn,
}) {
  final p = projectAny(
    contract: contract,
    installments: installments,
    transactions: transactions,
    events: events,
    today: paidOn,
  );
  final dueNow = promisableAmount(p);
  final Money cap;
  if (contract.isInterest) {
    cap = p.interest!.payoff(paidOn);
  } else {
    final left = contract.sanctioned - paidPool(contract.id, transactions);
    cap = left.isNegative ? Money.zero : left;
  }
  // Rows are in due-date order (extensions last, and later), so the first
  // open overdue / due-today row is the oldest.
  CivilDate? oldest;
  if (dueNow.isPositive) {
    for (final r in p.rows) {
      final dueRow =
          r.status == RowStatus.overdue || r.status == RowStatus.dueToday;
      if (dueRow && r.remaining.isPositive) {
        oldest = r.dueDate;
        break;
      }
    }
  }
  return CombinedLoanDue(
    contractId: contract.id,
    loanNo: contract.loanNo,
    loanName: loanName(contract),
    isInterest: contract.isInterest,
    dueNow: dueNow,
    cap: cap,
    oldestDueDate: oldest,
  );
}

/// The suggested share of [total] for each loan (every id present):
/// - exactly Σ dueNow → each loan its dueNow;
/// - less → loans filled oldest due first (null last, then by loan number),
///   each up to its dueNow;
/// - more → each loan its dueNow and the rest left unassigned
///   ([combinedUnassigned]).
///
/// A [total] ≤ 0 gives every loan zero.
Map<String, Money> suggestCombinedSplit(
  List<CombinedLoanDue> loans,
  Money total,
) {
  final ordered = <CombinedLoanDue>[...loans]..sort(_oldestFirst);
  final shares = <String, Money>{
    for (final l in loans) l.contractId: Money.zero,
  };
  var remaining = total;
  for (final l in ordered) {
    if (!remaining.isPositive) break;
    final share = Money.min(remaining, l.dueNow);
    shares[l.contractId] = share;
    remaining -= share;
  }
  return shares;
}

int _oldestFirst(CombinedLoanDue a, CombinedLoanDue b) {
  final da = a.oldestDueDate;
  final db = b.oldestDueDate;
  if (da != db) {
    if (da == null) return 1;
    if (db == null) return -1;
    return da.compareTo(db);
  }
  return a.loanNo.compareTo(b.loanNo);
}

/// [total] − Σ [shares]: positive when some is still to assign, negative
/// when the shares exceed the amount.
Money combinedUnassigned(Money total, Map<String, Money> shares) =>
    total - Money.sum(shares.values);

/// Errors for a combined payment of [total] split as [shares] (missing ids
/// count as zero):
/// - [LedgerFields.amount]: not more than ₹0, or more than Σ caps;
/// - [LedgerFields.combinedShare]: a share below zero or above its cap;
/// - [LedgerFields.combinedSplit]: Σ shares ≠ total, or no share above 0.
List<ValidationError> validateCombinedSplit(
  List<CombinedLoanDue> loans,
  Money total,
  Map<String, Money> shares,
) {
  final errors = <ValidationError>[];
  final totalCap = Money.sum(loans.map((CombinedLoanDue l) => l.cap));
  if (!total.isPositive) {
    errors.add(
      const ValidationError(
        LedgerFields.amount,
        'Amount must be more than ₹0.',
      ),
    );
  } else if (total > totalCap) {
    errors.add(
      ValidationError(
        LedgerFields.amount,
        'More than the total outstanding ${formatInr(totalCap)}',
      ),
    );
  }
  var anyPositive = false;
  for (final l in loans) {
    final share = shares[l.contractId] ?? Money.zero;
    final field = LedgerFields.combinedShare(l.contractId);
    if (share.isNegative) {
      errors.add(ValidationError(field, 'Share cannot be negative'));
    } else if (share > l.cap) {
      errors.add(
        ValidationError(
          field,
          "More than this loan's outstanding ${formatInr(l.cap)}",
        ),
      );
    }
    if (share.isPositive) anyPositive = true;
  }
  final assigned = Money.sum(
    loans.map((CombinedLoanDue l) => shares[l.contractId] ?? Money.zero),
  );
  final left = total - assigned;
  if (left.isPositive) {
    errors.add(
      ValidationError(
        LedgerFields.combinedSplit,
        '${formatInr(left)} still to assign',
      ),
    );
  } else if (left.isNegative) {
    errors.add(
      ValidationError(
        LedgerFields.combinedSplit,
        'Shares exceed the amount by ${formatInr(-left)}',
      ),
    );
  }
  if (!anyPositive) {
    errors.add(
      const ValidationError(
        LedgerFields.combinedSplit,
        'Assign the amount to at least one loan',
      ),
    );
  }
  return errors;
}

/// One loan's line on a combined receipt.
final class CombinedReceiptPart {
  const CombinedReceiptPart({
    required this.loanName,
    required this.amount,
    this.closes = false,
  });

  final String loanName;
  final Money amount;

  /// This payment closes the loan.
  final bool closes;
}

/// Plain receipt text for a combined payment, e.g.
///
/// ```
/// Payment received from Anita · 16 Dec 2026 · Cash
/// Loan #04 · ₹1,50,000: ₹20,000
/// Loan #05 · ₹50,000: ₹15,000 (closed)
/// Total ₹35,000
/// ```
String combinedReceiptText({
  required String borrowerName,
  required CivilDate paidOn,
  required PaymentMode mode,
  required List<CombinedReceiptPart> parts,
}) {
  final total = Money.sum(parts.map((CombinedReceiptPart p) => p.amount));
  return <String>[
    'Payment received from $borrowerName · ${formatCivilDate(paidOn)} · '
        '${_modeLabel(mode)}',
    for (final p in parts)
      '${p.loanName}: ${formatInr(p.amount)}${p.closes ? ' (closed)' : ''}',
    'Total ${formatInr(total)}',
  ].join('\n');
}

/// Same labels as `paymentModeLabel` (features/contracts), which the
/// domain layer cannot import.
String _modeLabel(PaymentMode m) => switch (m) {
  PaymentMode.upi => 'UPI',
  PaymentMode.cash => 'Cash',
  PaymentMode.bank => 'Bank',
};
