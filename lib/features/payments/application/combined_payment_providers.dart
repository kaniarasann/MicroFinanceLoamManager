import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/ledger/combined_payment.dart';
import '../../../domain/models/models.dart';
import '../../contracts/application/contract_providers.dart';
import '../../contracts/application/ledger_providers.dart';
import '../data/payment_repository.dart';
import 'payment_providers.dart';

part 'combined_payment_providers.g.dart';

/// One loan of a combined payment: its figures on the payment date and the
/// live docs the write command needs.
final class CombinedPaymentLoan {
  const CombinedPaymentLoan({required this.due, required this.view});

  final CombinedLoanDue due;

  /// The cached per-contract view (the same source Record Payment uses).
  final ContractView view;

  Contract get contract => view.contract;

  ContractSnapshot get snapshot => view.snapshot;
}

/// Σ dueNow of [loans].
Money combinedDueNow(Iterable<CombinedPaymentLoan> loans) =>
    Money.sum(loans.map((CombinedPaymentLoan l) => l.due.dueNow));

/// Whether a contract may take a share of a combined payment: active (so
/// not cancelled, closed or rolled over).
bool combinedEligible(Contract c) => c.status == ContractStatus.active;

/// The loans of [borrowerId] a combined payment on [paidOn] can be split
/// across, oldest due first (then loan number), each with its
/// [CombinedLoanDue] as of [paidOn].
///
/// Built only from the cached snapshots: the active contracts listener
/// picks the borrower's loans and each loan's [contractViewProvider]
/// supplies its docs. No extra queries and no aggregation queries.
@riverpod
AsyncValue<List<CombinedPaymentLoan>> combinedPaymentDues(
  Ref ref,
  String borrowerId,
  CivilDate paidOn,
) {
  final active = ref.watch(activeContractsProvider);
  if (active.hasError) {
    return AsyncError<List<CombinedPaymentLoan>>(
      active.error!,
      active.stackTrace ?? StackTrace.current,
    );
  }
  final contracts = active.value;
  if (contracts == null) return const AsyncLoading<List<CombinedPaymentLoan>>();
  final ids = <String>[
    for (final c in contracts)
      if (c.borrowerId == borrowerId && combinedEligible(c)) c.id,
  ];
  final loans = <CombinedPaymentLoan>[];
  for (final id in ids) {
    final v = ref.watch(contractViewProvider(id));
    if (v.hasError) {
      return AsyncError<List<CombinedPaymentLoan>>(
        v.error!,
        v.stackTrace ?? StackTrace.current,
      );
    }
    if (!v.hasValue) return const AsyncLoading<List<CombinedPaymentLoan>>();
    final view = v.requireValue;
    if (view == null || !combinedEligible(view.contract)) continue;
    loans.add(
      CombinedPaymentLoan(
        view: view,
        due: combinedLoanDueFor(
          contract: view.contract,
          installments: view.installments.values.toList(),
          transactions: view.transactions,
          events: view.events,
          paidOn: paidOn,
        ),
      ),
    );
  }
  loans.sort(_byOldestDue);
  return AsyncData<List<CombinedPaymentLoan>>(loans);
}

int _byOldestDue(CombinedPaymentLoan a, CombinedPaymentLoan b) {
  final da = a.due.oldestDueDate;
  final db = b.due.oldestDueDate;
  if (da != db) {
    if (da == null) return 1;
    if (db == null) return -1;
    return da.compareTo(db);
  }
  return a.due.loanNo.compareTo(b.due.loanNo);
}
