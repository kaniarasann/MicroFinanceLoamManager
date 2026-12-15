import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/time/today_provider.dart';
import '../../../domain/ledger/ledger.dart'
    as ledger
    show promiseDashboardStats;
import '../../../domain/ledger/ledger.dart' hide promiseDashboardStats;
import '../../../domain/models/models.dart';
import '../../contracts/application/ledger_providers.dart';
import '../../promises/application/promise_providers.dart';
import 'portfolio_providers.dart';

part 'promise_dashboard_providers.g.dart';

/// The dashboard Promises card figures (G-4) for the active company, from
/// the cached snapshots the dashboard already listens to (no extra
/// query): the active projections and their promise overlays, the closed /
/// rolled-over loans, the dashboard transactions and the company promises.
///
/// Null (the card is not shown) until the active projections and the
/// promises listener have a value, and while that listener is in error
/// (e.g. denied before the rules are deployed). It never blocks or fails
/// the dashboard, like [activePromiseViewsProvider].
@Riverpod(keepAlive: true)
PromiseDashboardStats? promiseDashboardStats(Ref ref) {
  final projections = ref.watch(activeProjectionsProvider).value;
  final promises = ref.watch(companyPromisesProvider);
  if (projections == null || promises.hasError || !promises.hasValue) {
    return null;
  }
  final history =
      ref.watch(historyContractsProvider).value ?? const <Contract>[];
  return ledger.promiseDashboardStats(
    promises: promises.requireValue,
    projections: projections,
    views:
        ref.watch(activePromiseViewsProvider).value ??
        const <String, PromiseView>{},
    historyContracts: history,
    txs: dashboardTransactions(
      active:
          ref.watch(activeTransactionsProvider).value ??
          const <LedgerTransaction>[],
      history:
          ref.watch(historyTransactionsProvider).value ??
          const <LedgerTransaction>[],
      historyContractIds: <String>{for (final c in history) c.id},
    ),
    today: ref.watch(todayProvider),
  );
}
