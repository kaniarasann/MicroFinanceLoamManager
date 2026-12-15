import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/clock_provider.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/contracts/application/ledger_providers.dart';
import 'package:nordic_ledger/features/promises/application/promise_providers.dart';

import '../../domain/ledger/ledger_fixtures.dart';

// Upfront reference loan: on 14 Nov 2023 ₹20,000 overdue + ₹10,000 due today.
final _today = d(2023, 11, 14);

Promise _promise(String id, {String contractId = 'c1', int rupees = 30000}) =>
    Promise(
      id: id,
      type: PromiseType.promise,
      contractId: contractId,
      borrowerId: 'b-$contractId',
      loanNo: 1,
      promisedOn: d(2023, 11, 16),
      amount: rs(rupees),
      reasonCode: PromiseReason.notHome,
      recordedOnDate: _today,
      activityId: 'a-$id',
      recordedBy: 'uid-col',
      recordedByName: 'Suresh',
      clientRecordedAt: DateTime.utc(2023, 11, 14, 6),
    );

void main() {
  final c1 = makeContract();
  final c2 = makeContract(id: 'c2', loanNo: 2);
  final p1 = project(c1, const <LedgerTransaction>[], _today);
  final p2 = project(c2, const <LedgerTransaction>[], _today);

  group('PromiseViewMemo', () {
    test('one view per active contract; same inputs → same instance', () {
      final memo = PromiseViewMemo();
      final promises = <Promise>[_promise('pr-1')];
      final a = memo.views(
        projections: <String, ContractProjection>{'c1': p1, 'c2': p2},
        promises: promises,
        transactions: const <LedgerTransaction>[],
        today: _today,
      );
      expect(a.keys.toSet(), <String>{'c1', 'c2'});
      expect(a['c1']!.open!.id, 'pr-1');
      expect(a['c1']!.effectiveOverdue.isPositive, isFalse);
      expect(a['c2']!.open, isNull);
      expect(a['c2']!.effectiveOverdue, p2.overdueAmount);
      expect(memo.computeCount, 2);

      // A fresh list with equal contents (a new snapshot) is a cache hit.
      final b = memo.views(
        projections: <String, ContractProjection>{'c1': p1, 'c2': p2},
        promises: <Promise>[_promise('pr-1')],
        transactions: const <LedgerTransaction>[],
        today: _today,
      );
      expect(b['c1'], same(a['c1']));
      expect(b['c2'], same(a['c2']));
      expect(memo.computeCount, 2);
      expect(() => b['c3'] = b['c1']!, throwsUnsupportedError);
    });

    test('only the contract whose promises changed is recomputed', () {
      final memo = PromiseViewMemo();
      final first = memo.views(
        projections: <String, ContractProjection>{'c1': p1, 'c2': p2},
        promises: <Promise>[_promise('pr-1')],
        transactions: const <LedgerTransaction>[],
        today: _today,
      );
      final next = memo.views(
        projections: <String, ContractProjection>{'c1': p1, 'c2': p2},
        promises: <Promise>[
          _promise('pr-1'),
          _promise('pr-2', contractId: 'c2', rupees: 100),
        ],
        transactions: const <LedgerTransaction>[],
        today: _today,
      );
      expect(next['c1'], same(first['c1']));
      expect(next['c2'], isNot(same(first['c2'])));
      expect(next['c2']!.open!.id, 'pr-2');
      expect(memo.computeCount, 3);
    });

    test('promise order does not matter (sorted by id)', () {
      final memo = PromiseViewMemo();
      final a = _promise('pr-a', rupees: 10);
      final b = _promise('pr-b', rupees: 20);
      final first = memo.views(
        projections: <String, ContractProjection>{'c1': p1},
        promises: <Promise>[a, b],
        transactions: const <LedgerTransaction>[],
        today: _today,
      );
      final again = memo.views(
        projections: <String, ContractProjection>{'c1': p1},
        promises: <Promise>[b, a],
        transactions: const <LedgerTransaction>[],
        today: _today,
      );
      expect(again['c1'], same(first['c1']));
      expect(memo.computeCount, 1);
    });

    test('a new projection instance or a new day recomputes', () {
      final memo = PromiseViewMemo();
      final promises = <Promise>[_promise('pr-1')];
      final first = memo.views(
        projections: <String, ContractProjection>{'c1': p1},
        promises: promises,
        transactions: const <LedgerTransaction>[],
        today: _today,
      );
      final reprojected = project(c1, const <LedgerTransaction>[], _today);
      final second = memo.views(
        projections: <String, ContractProjection>{'c1': reprojected},
        promises: promises,
        transactions: const <LedgerTransaction>[],
        today: _today,
      );
      expect(second['c1'], isNot(same(first['c1'])));
      final tomorrow = _today.addDays(1);
      final third = memo.views(
        projections: <String, ContractProjection>{'c1': reprojected},
        promises: promises,
        transactions: const <LedgerTransaction>[],
        today: tomorrow,
      );
      expect(third['c1'], isNot(same(second['c1'])));
      expect(memo.computeCount, 3);
    });

    test('a contract that left the active set is pruned', () {
      final memo = PromiseViewMemo();
      final first = memo.views(
        projections: <String, ContractProjection>{'c1': p1, 'c2': p2},
        promises: const <Promise>[],
        transactions: const <LedgerTransaction>[],
        today: _today,
      );
      memo.views(
        projections: <String, ContractProjection>{'c1': p1},
        promises: const <Promise>[],
        transactions: const <LedgerTransaction>[],
        today: _today,
      );
      final back = memo.views(
        projections: <String, ContractProjection>{'c1': p1, 'c2': p2},
        promises: const <Promise>[],
        transactions: const <LedgerTransaction>[],
        today: _today,
      );
      expect(back['c2'], isNot(same(first['c2'])));
      expect(memo.computeCount, 3);
    });

    test("each contract's transactions feed its promise window", () {
      final pay = LedgerTransaction(
        id: 'tx-1',
        contractId: 'c1',
        borrowerId: 'b-c1',
        borrowerName: 'Anita Sharma',
        loanNo: 1,
        type: TxType.payment,
        amount: rs(30000),
        mode: PaymentMode.cash,
        paidOn: _today,
        recordedBy: 'uid-col',
        recordedByName: 'Suresh',
        clientRecordedAt: DateTime.utc(2023, 11, 14, 7),
        deviceId: 'dev',
      );
      final memo = PromiseViewMemo();
      final v = memo.views(
        projections: <String, ContractProjection>{
          'c1': project(c1, <LedgerTransaction>[pay], _today),
          'c2': p2,
        },
        promises: <Promise>[
          _promise('pr-1'),
          _promise('pr-2', contractId: 'c2', rupees: 100),
        ],
        transactions: <LedgerTransaction>[pay],
        today: _today,
      );
      expect(v['c1']!.outcomes['pr-1'], PromiseOutcome.kept);
      expect(v['c2']!.outcomes['pr-2'], PromiseOutcome.open);
    });
  });

  group('activePromiseViewsProvider', () {
    List<Override> overrides({
      AsyncValue<Map<String, ContractProjection>>? projections,
      AsyncValue<List<Promise>>? promises,
    }) => <Override>[
      clockProvider.overrideWithValue(FixedClock.ist(2023, 11, 14, 10)),
      activeCompanyIdProvider.overrideWithValue(
        const AsyncData<String?>('co1'),
      ),
      activeProjectionsProvider.overrideWithValue(
        projections ??
            AsyncData<Map<String, ContractProjection>>(
              <String, ContractProjection>{'c1': p1, 'c2': p2},
            ),
      ),
      activeTransactionsProvider.overrideWithValue(
        const AsyncData<List<LedgerTransaction>>(<LedgerTransaction>[]),
      ),
      companyPromisesProvider.overrideWithValue(
        promises ?? AsyncData<List<Promise>>(<Promise>[_promise('pr-1')]),
      ),
    ];

    test('a view per active contract, memoised across reads', () async {
      final container = ProviderContainer(overrides: overrides());
      addTearDown(container.dispose);
      final sub = container.listen(activePromiseViewsProvider, (_, _) {});
      addTearDown(sub.close);
      final v = container.read(activePromiseViewsProvider).requireValue;
      expect(v.keys.toSet(), <String>{'c1', 'c2'});
      expect(v['c1']!.open!.id, 'pr-1');
      expect(v['c2']!.hasOpen, isFalse);

      container.updateOverrides(overrides());
      final again = container.read(activePromiseViewsProvider).requireValue;
      expect(again['c1'], same(v['c1']));
      expect(container.read(promiseViewMemoProvider).computeCount, 2);
    });

    test('projections loading → loading; projections error → error', () {
      final loading = ProviderContainer(
        overrides: overrides(
          projections: const AsyncLoading<Map<String, ContractProjection>>(),
        ),
      );
      addTearDown(loading.dispose);
      expect(
        loading.read(activePromiseViewsProvider),
        isA<AsyncLoading<Map<String, PromiseView>>>(),
      );

      final failed = ProviderContainer(
        overrides: overrides(
          projections: AsyncError<Map<String, ContractProjection>>(
            StateError('boom'),
            StackTrace.empty,
          ),
        ),
      );
      addTearDown(failed.dispose);
      expect(
        failed.read(activePromiseViewsProvider),
        isA<AsyncError<Map<String, PromiseView>>>(),
      );
    });

    void expectNoPromiseViews(Map<String, PromiseView> v) {
      expect(v.keys.toSet(), <String>{'c1', 'c2'});
      for (final e in <String, ContractProjection>{
        'c1': p1,
        'c2': p2,
      }.entries) {
        final view = v[e.key]!;
        expect(view.hasOpen, isFalse);
        expect(view.held, rs(0));
        expect(view.effectiveOverdue, e.value.overdueAmount);
        expect(view.outcomes, isEmpty);
      }
    }

    test('a promises error never blocks: views with no promises, then the '
        'real views once the listener recovers', () {
      final container = ProviderContainer(
        overrides: overrides(
          promises: AsyncError<List<Promise>>(
            StateError('permission-denied'),
            StackTrace.empty,
          ),
        ),
      );
      addTearDown(container.dispose);
      final sub = container.listen(activePromiseViewsProvider, (_, _) {});
      addTearDown(sub.close);
      final degraded = container.read(activePromiseViewsProvider);
      expect(degraded, isA<AsyncData<Map<String, PromiseView>>>());
      expectNoPromiseViews(degraded.requireValue);
      expect(degraded.requireValue['c1']!.effectiveOverdue, rs(20000));

      container.updateOverrides(overrides());
      final recovered = container.read(activePromiseViewsProvider);
      expect(recovered.requireValue['c1']!.open!.id, 'pr-1');
      expect(recovered.requireValue['c1']!.effectiveOverdue, rs(0));
      expect(recovered.requireValue['c2']!.hasOpen, isFalse);
    });

    test('promises still loading (first start): views with no promises', () {
      final container = ProviderContainer(
        overrides: overrides(promises: const AsyncLoading<List<Promise>>()),
      );
      addTearDown(container.dispose);
      final v = container.read(activePromiseViewsProvider);
      expect(v, isA<AsyncData<Map<String, PromiseView>>>());
      expectNoPromiseViews(v.requireValue);
    });
  });
}
