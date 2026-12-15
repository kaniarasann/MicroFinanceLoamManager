import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'ledger_fixtures.dart';
import 'promise_fixtures.dart';

// Reference loan (ledger_fixtures): ₹10,000 weekly from Tue 31 Oct 2023.
// Today is Thu 16 Nov 2023, so "this month" is November 2023.
final CivilDate _today = d(2023, 11, 16);

Promise _withdrawal(
  String id,
  String? target, {
  String contractId = 'c1',
  CivilDate? on,
}) => Promise(
  id: id,
  type: PromiseType.withdrawal,
  contractId: contractId,
  borrowerId: 'b-$contractId',
  loanNo: 1,
  recordedOnDate: on ?? _today,
  withdrawsId: target,
  activityId: 'a-$id',
  recordedBy: 'uid-col',
  recordedByName: 'Suresh',
  clientRecordedAt: DateTime.utc(2023, 11, 14, 7),
);

Map<String, ContractProjection> _active(
  List<Contract> contracts,
  List<LedgerTransaction> txs,
) => <String, ContractProjection>{
  for (final c in contracts)
    c.id: project(
      c,
      txs.where((LedgerTransaction t) => t.contractId == c.id).toList(),
      _today,
    ),
};

PromiseDashboardStats _stats({
  required List<Promise> promises,
  List<Contract>? active,
  List<Contract> history = const <Contract>[],
  List<LedgerTransaction> txs = const <LedgerTransaction>[],
  bool withViews = false,
  CivilDate? today,
}) {
  final projections = _active(active ?? <Contract>[makeContract()], txs);
  final t = today ?? _today;
  return promiseDashboardStats(
    promises: promises,
    projections: projections,
    views: withViews
        ? <String, PromiseView>{
            for (final MapEntry<String, ContractProjection>(:key, :value)
                in projections.entries)
              key: promiseViewFor(value, promises, txs, t),
          }
        : const <String, PromiseView>{},
    historyContracts: history,
    txs: txs,
    today: t,
  );
}

void main() {
  group('empty', () {
    test('no promises: the empty state, no percentages', () {
      final s = _stats(promises: const <Promise>[]);
      expect(s.isEmpty, isTrue);
      expect(s.hasMonthActivity, isFalse);
      expect(s.monthStart, d(2023, 11, 1));
      expect(s.dueTodayCount, 0);
      expect(s.dueTodayAmount, Money.zero);
      expect(s.dueTodayContractIds, isEmpty);
      expect(s.resolved, 0);
      expect(s.keptPercent, isNull);
      expect(s.brokenPercent, isNull);
      expect(s.collectedBps, 0);
      expect(s.promisedThisMonth, Money.zero);
    });

    test('promises of a cancelled / unknown loan are ignored', () {
      final s = _stats(
        promises: <Promise>[
          promiseDoc(
            'px',
            contractId: 'gone',
            amount: rs(5000),
            recordedOn: d(2023, 11, 14),
            promisedOn: _today,
          ),
        ],
      );
      expect(s.isEmpty, isTrue);
    });
  });

  group('due today', () {
    final p1 = promiseDoc(
      'p1',
      contractId: 'c1',
      amount: rs(30000),
      recordedOn: d(2023, 11, 14),
      promisedOn: _today,
    );
    final part = <LedgerTransaction>[tx('c1', rs(8000), d(2023, 11, 15))];

    for (final withViews in <bool>[true, false]) {
      test('count, amount still to collect and loan (views: $withViews)', () {
        final s = _stats(
          promises: <Promise>[p1],
          txs: part,
          withViews: withViews,
        );
        expect(s.dueTodayCount, 1);
        expect(s.dueTodayAmount, rs(22000));
        expect(s.dueTodayContractIds, <String>['c1']);
        final item = s.dueToday.single;
        expect(item.promiseId, 'p1');
        expect(item.borrowerName, 'Anita Sharma');
        expect(item.loanNo, 1);
        expect(item.remaining, rs(22000));
        expect(item.reasonCode, PromiseReason.notHome);
        expect(item.reasonText, isNull);
        // Recorded this month, still open: promised vs collected so far.
        expect(s.recordedThisMonth, 1);
        expect(s.promisedThisMonth, rs(30000));
        expect(s.collectedThisMonth, rs(8000));
        expect(s.collectedBps, 2666);
        expect(s.resolved, 0);
        expect(s.isEmpty, isFalse);
      });
    }

    test('an open promise for a later date is not due today', () {
      final s = _stats(
        promises: <Promise>[
          promiseDoc(
            'p1',
            contractId: 'c1',
            amount: rs(30000),
            recordedOn: d(2023, 11, 14),
            promisedOn: d(2023, 11, 18),
          ),
        ],
      );
      expect(s.dueTodayCount, 0);
      expect(s.recordedThisMonth, 1);
      expect(s.isEmpty, isFalse);
    });

    test('several loans are listed by loan number', () {
      final c1 = makeContract();
      final c2 = makeContract(id: 'c2', loanNo: 2);
      final s = _stats(
        active: <Contract>[c1, c2],
        promises: <Promise>[
          promiseDoc(
            'p2',
            contractId: 'c2',
            loanNo: 2,
            amount: rs(5000),
            recordedOn: d(2023, 11, 15),
            promisedOn: _today,
          ),
          promiseDoc(
            'p1',
            contractId: 'c1',
            amount: rs(3000),
            recordedOn: d(2023, 11, 15),
            promisedOn: _today,
          ),
        ],
      );
      expect(s.dueTodayContractIds, <String>['c1', 'c2']);
      expect(s.dueTodayAmount, rs(8000));
    });

    test('a closed loan never has a promise due today', () {
      final closed = makeContract(id: 'c9', status: ContractStatus.closed);
      final s = _stats(
        history: <Contract>[closed],
        promises: <Promise>[
          promiseDoc(
            'p9',
            contractId: 'c9',
            amount: rs(3000),
            recordedOn: d(2023, 11, 15),
            promisedOn: _today,
          ),
        ],
      );
      expect(s.dueTodayCount, 0);
      expect(s.recordedThisMonth, 1);
    });
  });

  group('this month: kept', () {
    test('kept early counts on the day the amount was reached', () {
      final s = _stats(
        promises: <Promise>[
          promiseDoc(
            'p1',
            contractId: 'c1',
            amount: rs(30000),
            recordedOn: d(2023, 11, 1),
            promisedOn: d(2023, 11, 3),
          ),
        ],
        txs: <LedgerTransaction>[tx('c1', rs(40000), d(2023, 11, 2))],
      );
      expect(s.kept, 1);
      expect(s.broken, 0);
      expect(s.keptPercent, 100);
      expect(s.brokenPercent, 0);
      // Over-collection is capped at the promised amount.
      expect(s.collectedThisMonth, rs(30000));
      expect(s.collectedBps, 10000);
    });

    test('kept only by the last day of the window', () {
      final s = _stats(
        promises: <Promise>[
          promiseDoc(
            'p1',
            contractId: 'c1',
            amount: rs(30000),
            recordedOn: d(2023, 11, 1),
            promisedOn: d(2023, 11, 3),
          ),
        ],
        txs: <LedgerTransaction>[
          tx('c1', rs(20000), d(2023, 11, 2)),
          tx('c1', rs(10000), d(2023, 11, 3)),
        ],
      );
      expect(s.kept, 1);
    });

    test('kept last month is not this month', () {
      final s = _stats(
        promises: <Promise>[
          promiseDoc(
            'p1',
            contractId: 'c1',
            amount: rs(10000),
            recordedOn: d(2023, 10, 28),
            promisedOn: d(2023, 11, 2),
          ),
        ],
        txs: <LedgerTransaction>[tx('c1', rs(10000), d(2023, 10, 30))],
      );
      expect(s.kept, 0);
      expect(s.recordedThisMonth, 0);
      expect(s.isEmpty, isTrue);
    });

    test(
      'a promise with no amount and no date is kept the day it was made',
      () {
        final x = promiseDoc(
          'p1',
          contractId: 'c1',
          amount: rs(1),
          recordedOn: d(2023, 11, 10),
          noDate: true,
        ).copyWith(amount: null);
        final s = _stats(promises: <Promise>[x]);
        expect(s.kept, 1);
        expect(s.recordedThisMonth, 1);
        expect(s.promisedThisMonth, Money.zero);
        expect(s.collectedBps, 0);
      },
    );

    test('a closed loan still counts (history contract)', () {
      final closed = makeContract(id: 'c9', status: ContractStatus.closed);
      final s = _stats(
        history: <Contract>[closed],
        promises: <Promise>[
          promiseDoc(
            'p9',
            contractId: 'c9',
            amount: rs(5000),
            recordedOn: d(2023, 11, 6),
            promisedOn: d(2023, 11, 8),
          ),
        ],
        txs: <LedgerTransaction>[tx('c9', rs(5000), d(2023, 11, 7))],
      );
      expect(s.kept, 1);
      expect(s.collectedThisMonth, rs(5000));
    });

    test('an active projection wins over a stale history doc', () {
      final s = _stats(
        history: <Contract>[makeContract(status: ContractStatus.closed)],
        promises: <Promise>[
          promiseDoc(
            'p1',
            contractId: 'c1',
            amount: rs(3000),
            recordedOn: d(2023, 11, 15),
            promisedOn: _today,
          ),
        ],
      );
      // Still active, so it is due today.
      expect(s.dueTodayCount, 1);
    });
  });

  group('this month: broken and withdrawn', () {
    test('broken the day after the promised date', () {
      final s = _stats(
        promises: <Promise>[
          // Broken on 8 Nov (this month).
          promiseDoc(
            'p1',
            contractId: 'c1',
            amount: rs(30000),
            recordedOn: d(2023, 11, 5),
            promisedOn: d(2023, 11, 7),
          ),
          // Promised 31 Oct, broken on 1 Nov: this month.
          promiseDoc(
            'p2',
            contractId: 'c1',
            amount: rs(10000),
            recordedOn: d(2023, 10, 29),
            promisedOn: d(2023, 10, 31),
          ),
          // Promised 29 Oct, broken on 30 Oct: last month.
          promiseDoc(
            'p3',
            contractId: 'c1',
            amount: rs(10000),
            recordedOn: d(2023, 10, 27),
            promisedOn: d(2023, 10, 29),
          ),
        ],
        txs: <LedgerTransaction>[tx('c1', rs(1000), d(2023, 11, 6))],
      );
      expect(s.broken, 2);
      expect(s.kept, 0);
      expect(s.keptPercent, 0);
      expect(s.brokenPercent, 100);
      expect(s.recordedThisMonth, 1);
      expect(s.promisedThisMonth, rs(30000));
      expect(s.collectedThisMonth, rs(1000));
    });

    test('withdrawn: counted by the withdrawal date, never in the %', () {
      final s = _stats(
        promises: <Promise>[
          promiseDoc(
            'p1',
            contractId: 'c1',
            amount: rs(30000),
            recordedOn: d(2023, 11, 14),
            promisedOn: d(2023, 11, 18),
          ),
          _withdrawal('w1', 'p1', on: d(2023, 11, 15)),
          promiseDoc(
            'p2',
            contractId: 'c1',
            amount: rs(30000),
            recordedOn: d(2023, 10, 20),
            promisedOn: d(2023, 10, 22),
          ),
          _withdrawal('w2', 'p2', on: d(2023, 10, 21)),
          // A withdrawal naming nothing is ignored.
          _withdrawal('w3', null),
        ],
      );
      expect(s.withdrawn, 1);
      expect(s.resolved, 0);
      expect(s.keptPercent, isNull);
      // Withdrawn promises leave promised vs collected.
      expect(s.recordedThisMonth, 0);
      expect(s.promisedThisMonth, Money.zero);
      expect(s.hasMonthActivity, isTrue);
      expect(s.isEmpty, isFalse);
    });

    test('a superseded promise (offline race) has no withdrawal date', () {
      final s = _stats(
        promises: <Promise>[
          promiseDoc(
            'old',
            contractId: 'c1',
            amount: rs(30000),
            recordedOn: d(2023, 11, 14),
            promisedOn: d(2023, 11, 18),
          ),
          promiseDoc(
            'new',
            contractId: 'c1',
            amount: rs(20000),
            recordedOn: d(2023, 11, 15),
            promisedOn: d(2023, 11, 18),
          ),
        ],
      );
      expect(s.withdrawn, 0);
      expect(s.recordedThisMonth, 1);
      expect(s.promisedThisMonth, rs(20000));
    });
  });

  group('percentages', () {
    PromiseDashboardStats of(int kept, int broken) => PromiseDashboardStats(
      monthStart: d(2023, 11, 1),
      dueToday: const <DueTodayPromise>[],
      kept: kept,
      broken: broken,
      withdrawn: 0,
      recordedThisMonth: 0,
      promisedThisMonth: Money.zero,
      collectedThisMonth: Money.zero,
    );

    test('whole %, half up, always adding up to 100', () {
      expect(of(3, 1).keptPercent, 75);
      expect(of(3, 1).brokenPercent, 25);
      expect(of(1, 2).keptPercent, 33);
      expect(of(1, 2).brokenPercent, 67);
      expect(of(2, 1).keptPercent, 67);
      expect(of(1, 7).keptPercent, 13);
      expect(of(1, 7).brokenPercent, 87);
    });
  });
}
