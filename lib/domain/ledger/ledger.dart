/// Ledger engine barrel: pure-Dart schedule, projection, rollover and
/// portfolio maths, plus [projectAny], the single entry point that picks
/// the engine by [Contract.kind].
library;

import '../../core/time/civil_date.dart';
import '../models/contract.dart';
import '../models/contract_event.dart';
import '../models/installment.dart';
import '../models/ledger_transaction.dart';
import 'contract_projection.dart';
import 'interest_projection.dart';

export 'borrower_summary.dart';
export 'contract_projection.dart';
export 'interest_projection.dart';
export 'interest_terms.dart';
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
