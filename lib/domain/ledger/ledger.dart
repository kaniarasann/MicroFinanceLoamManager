/// Ledger engine barrel: pure-Dart schedule, projection, rollover and
/// portfolio maths, plus [projectAny], the single entry point that picks
/// the engine by [Contract.kind].
library;

import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/contract.dart';
import '../models/contract_event.dart';
import '../models/installment.dart';
import '../models/ledger_transaction.dart';
import 'contract_projection.dart';
import 'interest_projection.dart';
import 'promise_overlay.dart';

export 'borrower_summary.dart';
export 'combined_payment.dart';
export 'contract_projection.dart';
export 'interest_projection.dart';
export 'interest_terms.dart';
export 'loan_name.dart';
export 'loan_timeline.dart';
export 'onboarding.dart';
export 'overdue_tracker.dart';
export 'portfolio_metrics.dart';
export 'promise_dashboard_stats.dart';
export 'promise_overlay.dart';
export 'reliability_score.dart';
export 'rollover_calculator.dart';
export 'row_settlement.dart';
export 'schedule_generator.dart';
export 'tx_order.dart';
export 'upfront.dart';
export 'validators.dart';
export 'notification_plan.dart';
export 'financial_year.dart';
export 'vault_accounts.dart';
export 'vault_ledger.dart';
export 'vault_validation.dart';
export 'lender_interest.dart';
export 'lender_validation.dart';
export 'lender_notification_plan.dart';
export 'xirr.dart';
export 'vault_xirr.dart';

/// Projects any loan: upfront loans through [projectContract] (events
/// ignored), interest loans through [projectInterestLoan] +
/// [toContractProjection] (installments ignored; interest loans have
/// none).
ContractProjection projectAny({
  required Contract contract,
  required List<Installment> installments,
  required List<LedgerTransaction> transactions,
  List<ContractEvent> events = const <ContractEvent>[],
  required CivilDate today,
}) {
  if (contract.isInterest) {
    return toContractProjection(
      projectInterestLoan(
        contract: contract,
        transactions: transactions,
        events: events,
        today: today,
      ),
    );
  }
  return projectContract(
    contract: contract,
    installments: installments,
    transactions: transactions,
    today: today,
  );
}

/// The most a promise for [promisedOn] may cover: everything still unpaid
/// by that date, i.e. the overdue amount plus what falls due on
/// [promisedOn], replayed as if [promisedOn] were today (payments recorded
/// so far count; none are assumed after them).
///
/// A promise therefore also covers the dues that fall due between the day
/// it is recorded and its date (a daily or weekly loan gains new dues
/// inside the 7-day window). Its stored amount is that total, so "kept"
/// (`promiseOutcomesFor`: net cash in the window ≥ amount) needs no
/// schedule and reads the same in every consumer, and the Promised hold
/// (`promiseViewFor`) grows as those dues become overdue.
Money promisableThrough({
  required Contract contract,
  required List<Installment> installments,
  required List<LedgerTransaction> transactions,
  List<ContractEvent> events = const <ContractEvent>[],
  required CivilDate promisedOn,
}) => promisableAmount(
  projectAny(
    contract: contract,
    installments: installments,
    transactions: transactions,
    events: events,
    today: promisedOn,
  ),
);
