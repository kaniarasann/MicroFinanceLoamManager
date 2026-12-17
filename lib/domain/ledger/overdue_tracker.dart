import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../activity/activity_builder.dart' show promiseReasonLabel;
import '../models/enums.dart';
import '../models/promise.dart';
import 'portfolio_metrics.dart';

/// Overdue tracker filter chips: All / Critical (> 3 days) / Recent (1–3).
enum OverdueFilter { all, critical, recent }

/// One overdue loan in the tracker: every overdue row of a contract folded
/// into one card.
final class OverdueLoan {
  const OverdueLoan({
    required this.contractId,
    required this.borrowerId,
    required this.borrowerName,
    required this.borrowerPhoneE164,
    required this.loanNo,
    required this.frequency,
    required this.amount,
    required this.daysOverdue,
    required this.oldestDueDate,
    required this.installmentCount,
    this.isInterest = false,
    this.loanName,
  });

  /// The loan's display name (`loanName`), or null when built without it.
  final String? loanName;

  final String contractId;
  final String borrowerId;
  final String borrowerName;
  final String borrowerPhoneE164;
  final int loanNo;
  final Frequency frequency;

  /// Σ unpaid amount of the contract's overdue rows.
  final Money amount;

  /// The highest delay among its rows (the oldest row's days).
  final int daysOverdue;
  final CivilDate oldestDueDate;

  /// How many overdue rows the loan has.
  final int installmentCount;

  /// An interest-per-period loan (its rows are missed periods).
  final bool isInterest;

  OverdueSeverity get severity => severityFor(daysOverdue);
}

/// Groups [items] by contract. Sorted by daysOverdue desc, then loanNo and
/// contractId.
List<OverdueLoan> groupOverdueByLoan(Iterable<OverdueItem> items) {
  final byContract = <String, List<OverdueItem>>{};
  for (final i in items) {
    (byContract[i.contractId] ??= <OverdueItem>[]).add(i);
  }
  final loans = <OverdueLoan>[
    for (final rows in byContract.values) _fold(rows),
  ];
  loans.sort((OverdueLoan a, OverdueLoan b) {
    final byDays = b.daysOverdue.compareTo(a.daysOverdue);
    if (byDays != 0) return byDays;
    final byLoan = a.loanNo.compareTo(b.loanNo);
    return byLoan != 0 ? byLoan : a.contractId.compareTo(b.contractId);
  });
  return List<OverdueLoan>.unmodifiable(loans);
}

OverdueLoan _fold(List<OverdueItem> rows) {
  final first = rows.first;
  var amount = 0;
  var days = 0;
  var oldest = first.dueDate;
  for (final r in rows) {
    amount += r.amount.paise;
    if (r.daysOverdue > days) days = r.daysOverdue;
    if (r.dueDate.isBefore(oldest)) oldest = r.dueDate;
  }
  return OverdueLoan(
    contractId: first.contractId,
    borrowerId: first.borrowerId,
    borrowerName: first.borrowerName,
    borrowerPhoneE164: first.borrowerPhoneE164,
    loanNo: first.loanNo,
    loanName: first.loanName,
    frequency: first.frequency,
    amount: Money(amount),
    daysOverdue: days,
    oldestDueDate: oldest,
    installmentCount: rows.length,
    isInterest: first.isInterest,
  );
}

/// Whether [loan] passes [filter].
bool matchesOverdueFilter(OverdueLoan loan, OverdueFilter filter) =>
    switch (filter) {
      OverdueFilter.all => true,
      OverdueFilter.critical => loan.severity == OverdueSeverity.critical,
      OverdueFilter.recent => loan.severity == OverdueSeverity.recent,
    };

/// The tracker's figures for one filter.
final class OverdueSummary {
  const OverdueSummary({
    required this.loans,
    required this.total,
    required this.maxDaysOverdue,
    required this.criticalCount,
    required this.recentCount,
    required this.allCount,
  });

  /// Builds the summary of [all] (grouped loans) for [filter]. The chip
  /// counts always cover every loan.
  factory OverdueSummary.of(List<OverdueLoan> all, OverdueFilter filter) {
    var critical = 0;
    for (final l in all) {
      if (l.severity == OverdueSeverity.critical) critical++;
    }
    final shown = <OverdueLoan>[
      for (final l in all)
        if (matchesOverdueFilter(l, filter)) l,
    ];
    var total = 0;
    var maxDays = 0;
    for (final l in shown) {
      total += l.amount.paise;
      if (l.daysOverdue > maxDays) maxDays = l.daysOverdue;
    }
    return OverdueSummary(
      loans: List<OverdueLoan>.unmodifiable(shown),
      total: Money(total),
      maxDaysOverdue: maxDays,
      criticalCount: critical,
      recentCount: all.length - critical,
      allCount: all.length,
    );
  }

  /// Loans that pass the filter, in tracker order.
  final List<OverdueLoan> loans;

  /// Σ overdue of [loans].
  final Money total;
  final int maxDaysOverdue;
  final int criticalCount;
  final int recentCount;
  final int allCount;
}

/// The overdue tracker's separate "Promised" group (B-4): loans whose open
/// promise holds money. Shown, labelled, never counted as overdue.
final class PromisedGroup {
  const PromisedGroup({required this.loans, required this.total});

  /// [loans] in promised-date order (as `PortfolioMetrics.promisedLoans`),
  /// keeping only those that hold some overdue money: a promise that only
  /// covers money due today is not an overdue-tracker entry.
  factory PromisedGroup.of(Iterable<PromisedLoan> loans) {
    final shown = <PromisedLoan>[
      for (final l in loans)
        if (l.heldOverdue.isPositive) l,
    ];
    return PromisedGroup(
      loans: List<PromisedLoan>.unmodifiable(shown),
      total: Money.sum(shown.map((PromisedLoan l) => l.heldOverdue)),
    );
  }

  final List<PromisedLoan> loans;

  /// Σ overdue money the promises hold.
  final Money total;

  bool get isEmpty => loans.isEmpty;
  int get count => loans.length;
}

/// The promise's reason for display: the quick pick ("Not at home"), with
/// the free text after it when there is one ("Other" shows the text only).
String promiseReasonText(PromiseReason? code, String? text) {
  final note = text?.trim() ?? '';
  final hasNote = note.isNotEmpty;
  if (code == null || code == PromiseReason.other) {
    return hasNote ? note : promiseReasonLabel(PromiseReason.other);
  }
  final label = promiseReasonLabel(code);
  return hasNote ? '$label · $note' : label;
}
