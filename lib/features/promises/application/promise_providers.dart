import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/time/clock_provider.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart';
import '../../../core/money/money.dart';
import '../../contracts/application/contract_providers.dart'
    show ContractView, contractViewProvider, readLedgerActor, requireActiveCid;
import '../../contracts/application/ledger_providers.dart';
import '../data/promise_repository.dart';

part 'promise_providers.g.dart';

@Riverpod(keepAlive: true)
PromiseRepository promiseRepository(Ref ref) => PromiseRepository(
  firestore: ref.watch(firestoreProvider),
  clock: ref.watch(clockProvider),
);

/// The active company's promise and withdrawal docs of the last
/// [PromiseRepository.listenDays] days (live; see [watchCompanyScoped]).
/// The window start is read once per attach, so the listener is not
/// re-attached at midnight (the margin covers the drift).
@Riverpod(keepAlive: true)
Stream<List<Promise>> companyPromises(Ref ref) {
  final repo = ref.watch(promiseRepositoryProvider);
  final since = ref.read(todayProvider).addDays(-PromiseRepository.listenDays);
  return watchCompanyScoped<List<Promise>>(
    ref,
    label: 'promises',
    none: const <Promise>[],
    attach: (String cid) => repo.watchCompanyPromises(cid, since),
  );
}

/// Per-contract memo for [activePromiseViewsProvider]: the same projection
/// instance (which already stands for the same contract, installments,
/// transactions and events), the same promise docs of the contract and the
/// same today give back the previous [PromiseView] instance.
final class PromiseViewMemo {
  final Map<String, _ViewEntry> _entries = <String, _ViewEntry>{};

  /// How many views were computed (for tests and diagnostics).
  int computeCount = 0;

  Map<String, PromiseView> views({
    required Map<String, ContractProjection> projections,
    required List<Promise> promises,
    required List<LedgerTransaction> transactions,
    required CivilDate today,
  }) {
    final byContract = <String, List<Promise>>{};
    for (final p in promises) {
      (byContract[p.contractId] ??= <Promise>[]).add(p);
    }
    final txBy = <String, List<LedgerTransaction>>{};
    for (final t in transactions) {
      (txBy[t.contractId] ??= <LedgerTransaction>[]).add(t);
    }
    final out = <String, PromiseView>{};
    for (final MapEntry<String, ContractProjection>(:key, :value)
        in projections.entries) {
      final own = (byContract[key] ?? <Promise>[])
        ..sort((Promise a, Promise b) => a.id.compareTo(b.id));
      final cached = _entries[key];
      if (cached != null &&
          identical(cached.projection, value) &&
          cached.today == today &&
          _sameList(cached.promises, own)) {
        out[key] = cached.view;
        continue;
      }
      computeCount++;
      final view = promiseViewFor(
        value,
        own,
        txBy[key] ?? const <LedgerTransaction>[],
        today,
      );
      _entries[key] = _ViewEntry(value, own, today, view);
      out[key] = view;
    }
    _entries.removeWhere(
      (String id, _ViewEntry _) => !projections.containsKey(id),
    );
    return Map<String, PromiseView>.unmodifiable(out);
  }

  static bool _sameList(List<Promise> a, List<Promise> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

final class _ViewEntry {
  const _ViewEntry(this.projection, this.promises, this.today, this.view);

  final ContractProjection projection;
  final List<Promise> promises;
  final CivilDate today;
  final PromiseView view;
}

/// One memo per active company.
@Riverpod(keepAlive: true)
PromiseViewMemo promiseViewMemo(Ref ref) {
  ref.watch(activeCompanyIdProvider.select((AsyncValue<String?> v) => v.value));
  return PromiseViewMemo();
}

/// The promise overlay of every active contract, keyed by contract id
/// (Section 2, Architecture Decision 1): every overdue consumer reads
/// [PromiseView.effectiveOverdue] from here.
///
/// It follows the projections only: loading / error while they are, data
/// once they have a value. The promises listener can never block or fail
/// it. While that listener is loading with no value yet, or in error
/// (e.g. denied before the rules are deployed; logged), the views are
/// computed with NO promises, so `effectiveOverdue == overdueAmount` and
/// every figure is the pre-promise one. When the listener delivers (or
/// recovers), the real views follow.
@Riverpod(keepAlive: true)
AsyncValue<Map<String, PromiseView>> activePromiseViews(Ref ref) {
  final projections = ref.watch(activeProjectionsProvider);
  final promises = ref.watch(companyPromisesProvider);
  final transactions = ref.watch(activeTransactionsProvider);
  final today = ref.watch(todayProvider);
  final memo = ref.watch(promiseViewMemoProvider);
  if (projections.hasError) {
    return AsyncError<Map<String, PromiseView>>(
      projections.error!,
      projections.stackTrace ?? StackTrace.current,
    );
  }
  // isLoading also covers a company switch (previous value still attached).
  if (projections.isLoading || !projections.hasValue) {
    return const AsyncLoading<Map<String, PromiseView>>();
  }
  if (promises.hasError) {
    developer.log(
      'promises unavailable; showing figures without promises',
      name: 'ledger.promises',
      error: promises.error,
    );
  }
  return AsyncData<Map<String, PromiseView>>(
    memo.views(
      projections: projections.requireValue,
      promises: promises.hasError
          ? const <Promise>[]
          : promises.value ?? const <Promise>[],
      // Delivered whenever the projections are.
      transactions: transactions.value ?? const <LedgerTransaction>[],
      today: today,
    ),
  );
}

/// The promise overlay of one loan (any status) for its detail screen,
/// from the loan's own projection and transactions ([contractViewProvider])
/// and the company promises listener. Null until the loan has loaded. While
/// the promises listener is loading or in error the view has no promises,
/// so the figures are the projection's (as [activePromiseViewsProvider]).
@riverpod
PromiseView? contractPromiseView(Ref ref, String contractId) {
  final view = ref.watch(contractViewProvider(contractId)).value;
  if (view == null) return null;
  final promises = ref.watch(companyPromisesProvider);
  final own = <Promise>[
    if (!promises.hasError)
      for (final p in promises.value ?? const <Promise>[])
        if (p.contractId == contractId) p,
  ];
  return promiseViewFor(
    view.projection,
    own,
    view.transactions,
    ref.watch(todayProvider),
  );
}

/// Promise use-cases for the UI (any member records; the owner or the
/// recorder withdraws). The actor and company come from the session, the
/// guards from [PromiseRepository].
@Riverpod(keepAlive: true)
PromiseActions promiseActions(Ref ref) => PromiseActions(ref);

/// The most a promise on [view]'s loan for [promisedOn] may cover:
/// everything unpaid by that date (`promisableThrough`), so the dues that
/// fall due before it are part of the promise. The sheet and
/// [PromiseActions.record] use the same figure.
Money promisableThroughView(ContractView view, CivilDate promisedOn) =>
    promisableThrough(
      contract: view.contract,
      installments: view.installments.values.toList(growable: false),
      transactions: view.transactions,
      events: view.events,
      promisedOn: promisedOn,
    );

class PromiseActions {
  PromiseActions(this._ref);

  final Ref _ref;

  /// Records a promise on [view]'s loan. [openPromise] is the loan's open
  /// promise as the form saw it (must be null, B-3).
  Future<LedgerWriteResult> record({
    required ContractView view,
    required Promise? openPromise,
    required CivilDate promisedOn,
    required Money amount,
    required PromiseReason reasonCode,
    String? reasonText,
  }) async => _ref
      .read(promiseRepositoryProvider)
      .record(
        RecordPromiseCommand(
          cid: requireActiveCid(_ref),
          contract: view.contract,
          projection: view.projection,
          promisedOn: promisedOn,
          amount: amount,
          reasonCode: reasonCode,
          reasonText: reasonText,
          openPromise: openPromise,
          cap: promisableThroughView(view, promisedOn),
          actor: await readLedgerActor(_ref),
        ),
      );

  /// Withdraws [promise] (its derived [outcome] must be open).
  Future<LedgerWriteResult> withdraw({
    required Contract contract,
    required Promise promise,
    required PromiseOutcome outcome,
    String? note,
  }) async => _ref
      .read(promiseRepositoryProvider)
      .withdraw(
        WithdrawPromiseCommand(
          cid: requireActiveCid(_ref),
          contract: contract,
          promise: promise,
          outcome: outcome,
          note: note,
          actor: await readLedgerActor(_ref),
        ),
      );
}
