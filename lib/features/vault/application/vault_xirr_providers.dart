import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/money/inr_format.dart' show groupIndianDecimal, minusSign;
import '../../../core/time/civil_date.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/ledger/financial_year.dart';
import '../../../domain/ledger/vault_ledger.dart' show VaultFlow;
import '../../../domain/ledger/vault_xirr.dart';
import '../../../domain/ledger/xirr.dart';
import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart';
import '../../contracts/application/ledger_providers.dart'
    show companyContractEventsProvider;
import '../../promises/application/promise_providers.dart'
    show companyPromisesProvider;
import '../data/vault_ledger_repository.dart';
import 'vault_providers.dart';

part 'vault_xirr_providers.g.dart';

// The Vault XIRR in the app (2026-12-17 run, Task 14).
//
// `vaultXirrProvider(fy)` = the one-shot FY load (`VaultLedgerRepository`,
// server first, cache offline) + the live Vault flows, entries and lenders,
// solved by `vaultXirrFlows` + `vaultXirr` in a background isolate
// (`compute`). It is owner only like every Vault figure: for anyone else it
// is null and attaches nothing.

@Riverpod(keepAlive: true)
VaultLedgerRepository vaultLedgerRepository(Ref ref) =>
    VaultLedgerRepository(firestore: ref.watch(firestoreProvider));

/// How long the XIRR waits after a Vault change (a loan payment, an entry,
/// a lender edit) before it re-loads and re-solves. Tests use zero (one
/// microtask).
@Riverpod(keepAlive: true)
Duration vaultXirrDebounce(Ref ref) => const Duration(seconds: 2);

/// Runs a [VaultXirrJob] off the UI thread. Tests run it inline.
typedef VaultXirrRunner = Future<VaultXirr> Function(VaultXirrJob job);

@Riverpod(keepAlive: true)
VaultXirrRunner vaultXirrRunner(Ref ref) =>
    (VaultXirrJob job) => compute(runVaultXirrJob, job);

/// Everything `vaultXirrFlows` needs, sent to the isolate in one message.
@immutable
final class VaultXirrJob {
  const VaultXirrJob({
    required this.fy,
    required this.startOn,
    required this.today,
    required this.flows,
    required this.ledger,
    required this.lenders,
    required this.entries,
  });

  final FinancialYear fy;
  final CivilDate startOn;
  final CivilDate today;
  final List<VaultFlow> flows;
  final VaultLedgerData ledger;
  final List<VaultLender> lenders;
  final List<VaultEntry> entries;
}

/// Top-level entry point for `compute()`.
VaultXirr runVaultXirrJob(VaultXirrJob job) => vaultXirr(
  vaultXirrFlows(
    fy: job.fy,
    startOn: job.startOn,
    today: job.today,
    flows: job.flows,
    contracts: job.ledger.contracts,
    installments: job.ledger.installments,
    loanTxs: job.ledger.transactions,
    events: job.ledger.events,
    promises: job.ledger.promises,
    lenders: job.lenders,
    entries: job.entries,
  ),
);

/// Both XIRR views of one FY, with what the explainer needs.
@immutable
final class VaultXirrFigures {
  const VaultXirrFigures({
    required this.xirr,
    this.complete = true,
    this.skippedLoans = 0,
  });

  final VaultXirr xirr;

  /// False when the load came from the phone's cache (offline).
  final bool complete;

  /// Loans left out because their docs were missing from the load.
  final int skippedLoans;

  XirrResult get lending => xirr.lending;
  XirrResult get netOfFunding => xirr.netOfFunding;
  DateWindow get window => xirr.inputs.window;
  List<ExcludedOverdueLoan> get excluded => xirr.inputs.excludedOverdueLoans;

  /// Distinct loans valued at ₹0 as 90+ days overdue (either edge).
  int get excludedLoanCount =>
      <String>{for (final e in excluded) e.contractId}.length;
}

/// `vaultXirrProvider(fy)`: [fy]'s lending and net-of-funding XIRR.
///
/// - Null for anyone but an owner, and before set-up (nothing attached).
/// - Loading until the Vault flows, entries and lenders have delivered,
///   then the FY load and the solve (in `compute`).
/// - A Vault change afterwards (loan money, an entry or reversal, a lender
///   edit, an account / default bank change) re-loads and re-solves after
///   [vaultXirrDebounce]; the previous figures stay on screen meanwhile.
/// - So does a promise or contract event recorded afterwards (a promise
///   can shield a 90+ day loan; a rate change, waiver, capitalisation or
///   deferral re-prices an interest loan). Those two company listeners are
///   attached only after the owner gate, and their first delivery does not
///   re-solve (the FY load already holds the server's docs).
/// - A company, role, start date or day change rebuilds it from scratch.
@riverpod
class VaultXirrNotifier extends _$VaultXirrNotifier {
  Timer? _debounce;
  bool _microtaskQueued = false;
  int _generation = 0;

  List<VaultFlow>? _usedFlows;
  List<VaultLender>? _usedLenders;
  List<LedgerTransaction>? _usedLoanTxs;
  List<Promise>? _usedPromises;
  List<ContractEvent>? _usedEvents;

  @override
  Future<VaultXirrFigures?> build(FinancialYear fy) async {
    ref.onDispose(() => _debounce?.cancel());
    if (!ref.watch(vaultReadableProvider)) return null;
    final cid = ref.watch(
      activeCompanyIdProvider.select((AsyncValue<String?> v) => v.value),
    );
    final settings = ref.watch(
      vaultSettingsProvider.select(
        (AsyncValue<VaultSettings?> s) =>
            (ready: s.hasValue && !s.isLoading, startOn: s.value?.startOn),
      ),
    );
    final today = ref.watch(todayProvider);
    if (cid == null) return null;
    if (!settings.ready) return _never();
    final startOn = settings.startOn;
    if (startOn == null) return null;

    void poke(Object? previous, Object? next) => _changed();
    // Promises / contract events: only a later delivery that differs from
    // the last one re-solves (not the first load, not an error).
    void pokeOnUpdate(AsyncValue<Object?>? previous, AsyncValue<Object?> next) {
      if (previous == null || !previous.hasValue || !next.hasValue) return;
      if (identical(previous.value, next.value)) return;
      _changed(ledgerChanged: true);
    }

    ref
      ..listen<Object?>(vaultFlowsProvider, poke)
      ..listen<Object?>(vaultLendersProvider, poke)
      ..listen<Object?>(vaultLoanTransactionsProvider, poke)
      ..listen<AsyncValue<List<Promise>>>(companyPromisesProvider, pokeOnUpdate)
      ..listen<AsyncValue<List<ContractEvent>>>(
        companyContractEventsProvider,
        pokeOnUpdate,
      );

    final generation = ++_generation;
    final inputs = await _inputs();
    if (!ref.mounted || generation != _generation) return _never();
    return _solve(cid, fy, startOn, today, inputs);
  }

  /// A future that never completes: the provider stays loading until a
  /// dependency rebuilds it.
  Future<VaultXirrFigures?> _never() => Completer<VaultXirrFigures?>().future;

  /// Re-solve after the debounce, if the inputs really changed and the
  /// first solve (the build's own) has finished: with a result, or with an
  /// error, which the next Vault change retries. [ledgerChanged]: a new
  /// promise / contract event delivery, which re-solves unless the last
  /// solve already used exactly those docs.
  void _changed({bool ledgerChanged = false}) {
    if (!state.hasValue && !state.hasError) return;
    final flows = ref.read(vaultFlowsProvider);
    final lenders = ref.read(vaultLendersProvider);
    final loanTxs = ref.read(vaultLoanTransactionsProvider);
    if (!_ready(flows) || !_ready(lenders) || !_ready(loanTxs)) return;
    final ledgerSame =
        !ledgerChanged ||
        (identical(ref.read(companyPromisesProvider).value, _usedPromises) &&
            identical(
              ref.read(companyContractEventsProvider).value,
              _usedEvents,
            ));
    if (identical(flows.requireValue, _usedFlows) &&
        identical(lenders.requireValue, _usedLenders) &&
        identical(loanTxs.requireValue, _usedLoanTxs) &&
        ledgerSame) {
      return;
    }
    _schedule();
  }

  void _schedule() {
    _debounce?.cancel();
    final wait = ref.read(vaultXirrDebounceProvider);
    if (wait == Duration.zero) {
      if (_microtaskQueued) return;
      _microtaskQueued = true;
      scheduleMicrotask(() {
        _microtaskQueued = false;
        unawaited(_refresh());
      });
      return;
    }
    _debounce = Timer(wait, () => unawaited(_refresh()));
  }

  Future<void> _refresh() async {
    if (!ref.mounted) return;
    final cid = ref.read(activeCompanyIdProvider).value;
    final startOn = ref.read(vaultSettingsProvider).value?.startOn;
    if (cid == null || startOn == null) return;
    final today = ref.read(todayProvider);
    final generation = ++_generation;
    try {
      final inputs = await _inputs();
      if (!ref.mounted || generation != _generation) return;
      final figures = await _solve(cid, fy, startOn, today, inputs);
      if (!ref.mounted || generation != _generation) return;
      state = AsyncData<VaultXirrFigures?>(figures);
    } on Object catch (e, st) {
      // Keep the figures on screen; the next change tries again.
      developer.log('XIRR refresh failed', name: 'vault', error: e);
      if (ref.mounted && generation == _generation && !state.hasValue) {
        state = AsyncError<VaultXirrFigures?>(e, st);
      }
    }
  }

  static bool _ready(AsyncValue<Object?> v) => v.hasValue && !v.isLoading;

  /// Waits for the live Vault inputs (flows, lenders, loan money).
  Future<_Inputs> _inputs() async {
    final flows = await _settled(vaultFlowsProvider);
    final lenders = await _settled(vaultLendersProvider);
    final loanTxs = await _settled(vaultLoanTransactionsProvider);
    final entries = await _settled(vaultEntriesProvider);
    // Not awaited: the FY load has the server's promises and events; the
    // live lists only add what was recorded since (or offline).
    return (
      flows: flows,
      lenders: lenders,
      loanTxs: loanTxs,
      entries: entries,
      promises: ref.read(companyPromisesProvider).value,
      events: ref.read(companyContractEventsProvider).value,
    );
  }

  /// [p]'s value once it has delivered (its error is thrown).
  Future<T> _settled<T>(ProviderListenable<AsyncValue<T>> p) {
    final now = ref.read(p);
    if (now.hasError) {
      return Future<T>.error(now.error!, now.stackTrace);
    }
    if (_ready(now)) return Future<T>.value(now.requireValue);
    final done = Completer<T>();
    late final ProviderSubscription<AsyncValue<T>> sub;
    sub = ref.listen<AsyncValue<T>>(p, (_, AsyncValue<T> next) {
      if (done.isCompleted) return;
      if (next.hasError) {
        done.completeError(next.error!, next.stackTrace);
      } else if (_ready(next)) {
        done.complete(next.requireValue);
      } else {
        return;
      }
      sub.close();
    });
    return done.future;
  }

  Future<VaultXirrFigures> _solve(
    String cid,
    FinancialYear fy,
    CivilDate startOn,
    CivilDate today,
    _Inputs inputs,
  ) async {
    final loaded = await ref
        .read(vaultLedgerRepositoryProvider)
        .load(cid, fy, startOn: startOn, today: today);
    // The live loan money (cache first) may hold a payment the one-shot
    // load has not seen yet (recorded offline, or since the load): merge it
    // in for the loaded loans so their valuations move at once.
    final ids = <String>{for (final c in loaded.contracts) c.id};
    final byId = <String, LedgerTransaction>{
      for (final t in loaded.transactions) t.id: t,
      for (final t in inputs.loanTxs)
        if (ids.contains(t.contractId)) t.id: t,
    };
    // The same for promises and contract events recorded since the load.
    final promises = <String, Promise>{
      for (final p in loaded.promises) p.id: p,
      for (final p in inputs.promises ?? const <Promise>[])
        if (ids.contains(p.contractId)) p.id: p,
    };
    final events = <String, ContractEvent>{
      for (final e in loaded.events) e.id: e,
      for (final e in inputs.events ?? const <ContractEvent>[])
        if (ids.contains(e.contractId)) e.id: e,
    };
    final ledger = VaultLedgerData(
      contracts: loaded.contracts,
      installments: loaded.installments,
      transactions: byId.values.toList(),
      events: events.values.toList(),
      promises: promises.values.toList(),
      skippedContractIds: loaded.skippedContractIds,
      complete: loaded.complete,
    );
    final result = await ref.read(vaultXirrRunnerProvider)(
      VaultXirrJob(
        fy: fy,
        startOn: startOn,
        today: today,
        flows: inputs.flows,
        ledger: ledger,
        lenders: inputs.lenders,
        entries: inputs.entries,
      ),
    );
    _usedFlows = inputs.flows;
    _usedLenders = inputs.lenders;
    _usedLoanTxs = inputs.loanTxs;
    _usedPromises = inputs.promises;
    _usedEvents = inputs.events;
    return VaultXirrFigures(
      xirr: result,
      complete: loaded.complete,
      skippedLoans: loaded.skippedContractIds.length,
    );
  }
}

typedef _Inputs = ({
  List<VaultFlow> flows,
  List<VaultLender> lenders,
  List<LedgerTransaction> loanTxs,
  List<VaultEntry> entries,
  List<Promise>? promises,
  List<ContractEvent>? events,
});

/// A rate as a percentage with one decimal: "14.1%", "−63.9%". Null when
/// [r] has no rate (the UI then says "Not enough data", never 0%). The
/// whole part is grouped the Indian way (en_IN): "1,23,456.7%".
String? formatXirrRate(XirrResult r) {
  final rate = r.rate;
  if (!r.isOk || rate == null || !rate.isFinite) return null;
  final text = (rate * 100).abs().toStringAsFixed(1);
  final negative = rate < 0 && text != '0.0';
  return '${negative ? minusSign : ''}${groupIndianDecimal(text)}%';
}

/// The explainer's label for one flow (G-5).
String xirrFlowLabel(XirrExplainerRow r) {
  final loan = r.loanNo == null
      ? (r.borrowerName ?? 'Loan')
      : '#${r.loanNo}${r.borrowerName == null ? '' : ' ${r.borrowerName}'}';
  final lender = r.lenderName ?? 'lender';
  return switch (r.kind) {
    XirrFlowKind.loanDisbursement => 'Loan paid out · $loan',
    XirrFlowKind.loanCollection => 'Collection · $loan',
    XirrFlowKind.loanReversal => 'Reversal · $loan',
    XirrFlowKind.loanOpeningValue => 'Open at the start · $loan',
    XirrFlowKind.loanClosingValue => 'Still open at the end · $loan',
    XirrFlowKind.lenderReceived => 'Received from $lender',
    XirrFlowKind.lenderPrincipalRepaid => 'Principal repaid to $lender',
    XirrFlowKind.lenderInterestPaid => 'Interest paid to $lender',
    XirrFlowKind.lenderReversal => 'Reversal · $lender',
    XirrFlowKind.lenderOpeningBalance => 'Owed to $lender at the start',
    XirrFlowKind.lenderClosingBalance => 'Owed to $lender at the end',
  };
}
