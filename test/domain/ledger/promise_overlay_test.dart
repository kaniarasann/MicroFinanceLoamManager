import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart' as ifx;
import 'ledger_fixtures.dart';

// Upfront reference loan (ledger_fixtures): ₹1,00,000, ₹10,000 weekly from
// Tue 31 Oct 2023. On Tue 14 Nov: rows 31 Oct + 7 Nov overdue (₹20,000),
// 14 Nov due today (₹10,000).
final CivilDate _today = d(2023, 11, 14);

Promise promise(
  String id, {
  String contractId = 'c1',
  Money? amount,
  CivilDate? recordedOn,
  CivilDate? promisedOn,
  DateTime? at,
  bool noAmount = false,
  bool noDate = false,
}) => Promise(
  id: id,
  type: PromiseType.promise,
  contractId: contractId,
  borrowerId: 'b-$contractId',
  loanNo: 1,
  promisedOn: noDate ? null : promisedOn ?? d(2023, 11, 16),
  amount: noAmount ? null : amount ?? rs(30000),
  reasonCode: PromiseReason.notHome,
  recordedOnDate: recordedOn ?? _today,
  activityId: 'a-$id',
  recordedBy: 'uid-col',
  recordedByName: 'Suresh',
  clientRecordedAt: at ?? DateTime.utc(2023, 11, 14, 6),
);

Promise withdrawal(String id, String? target, {String contractId = 'c1'}) =>
    Promise(
      id: id,
      type: PromiseType.withdrawal,
      contractId: contractId,
      borrowerId: 'b-$contractId',
      loanNo: 1,
      recordedOnDate: _today,
      withdrawsId: target,
      note: 'Paid elsewhere',
      activityId: 'a-$id',
      recordedBy: 'uid-col',
      recordedByName: 'Suresh',
      clientRecordedAt: DateTime.utc(2023, 11, 14, 7),
    );

PromiseView view(
  List<Promise> promises, {
  List<LedgerTransaction> txs = const <LedgerTransaction>[],
  CivilDate? today,
}) {
  final c = makeContract();
  final t = today ?? _today;
  return promiseViewFor(project(c, txs, t), promises, txs, t);
}

void main() {
  group('no promises', () {
    test('upfront: figures unchanged (F-4)', () {
      final c = makeContract();
      final p = project(c, const <LedgerTransaction>[], _today);
      final v = promiseViewFor(p, const <Promise>[], const [], _today);
      expect(p.overdueAmount, rs(20000));
      expect(v.effectiveOverdue, p.overdueAmount);
      expect(v.hasEffectiveOverdue, isTrue);
      expect(v.open, isNull);
      expect(v.hasOpen, isFalse);
      expect(v.held, Money.zero);
      expect(v.heldOverdue, Money.zero);
      expect(v.heldRowKeys, isEmpty);
      expect(v.heldByRow, isEmpty);
      expect(v.outcomes, isEmpty);
      expect(v.collectedAgainst, isEmpty);
    });

    test('interest: figures unchanged', () {
      final c = ifx.interestLoan();
      final t = ifx.day(2026, 12, 21);
      final p = projectAny(
        contract: c,
        installments: const <Installment>[],
        transactions: const <LedgerTransaction>[],
        today: t,
      );
      final v = promiseViewFor(p, const <Promise>[], const [], t);
      expect(v.effectiveOverdue, p.overdueAmount);
      expect(v.effectiveOverdue, ifx.r(400));
    });

    test('nothing overdue → hasEffectiveOverdue false', () {
      final v = view(const <Promise>[], today: d(2023, 10, 30));
      expect(v.effectiveOverdue, Money.zero);
      expect(v.hasEffectiveOverdue, isFalse);
    });
  });

  group('held', () {
    test('covers overdue then due today, oldest first', () {
      final v = view(<Promise>[promise('p1')]);
      expect(v.outcomes, <String, PromiseOutcome>{'p1': PromiseOutcome.open});
      expect(v.open!.id, 'p1');
      expect(v.held, rs(30000));
      expect(v.heldOverdue, rs(20000));
      expect(v.effectiveOverdue, Money.zero);
      expect(v.hasEffectiveOverdue, isFalse);
      expect(v.heldRowKeys, <String>['c1-i1', 'c1-i2', 'c1-i3']);
      expect(v.collectedAgainst['p1'], Money.zero);
    });

    test('capped by the amount, oldest row first', () {
      final v = view(<Promise>[promise('p1', amount: rs(15000))]);
      expect(v.held, rs(15000));
      expect(v.heldOverdue, rs(15000));
      expect(v.effectiveOverdue, rs(5000));
      expect(v.hasEffectiveOverdue, isTrue);
      expect(v.heldRowKeys, <String>['c1-i1', 'c1-i2']);
      expect(v.heldByRow['c1-i1'], rs(10000));
      expect(v.heldByRow['c1-i2'], rs(5000));
    });

    test('capped by what is due (amount above overdue + due today)', () {
      final v = view(<Promise>[promise('p1', amount: rs(50000))]);
      expect(v.held, rs(30000));
    });

    test('due-today part included after the overdue part', () {
      final v = view(<Promise>[promise('p1', amount: rs(25000))]);
      expect(v.heldOverdue, rs(20000));
      expect(v.held, rs(25000));
      expect(v.effectiveOverdue, Money.zero);
      expect(v.heldByRow['c1-i3'], rs(5000));
      expect(v.heldRowKeys.last, 'c1-i3');
    });

    test('only due today (nothing overdue)', () {
      final t = d(2023, 10, 31);
      final v = view(<Promise>[
        promise('p1', amount: rs(10000), recordedOn: t),
      ], today: t);
      expect(v.heldOverdue, Money.zero);
      expect(v.held, rs(10000));
      expect(v.heldRowKeys, <String>['c1-i1']);
      expect(v.effectiveOverdue, Money.zero);
    });

    test('partial payment: open, held = amount − collected', () {
      // ₹8,000 paid today settles most of row 1 (FIFO).
      final txs = <LedgerTransaction>[tx('c1', rs(8000), _today)];
      final v = view(<Promise>[promise('p1')], txs: txs);
      expect(v.outcomes['p1'], PromiseOutcome.open);
      expect(v.collectedAgainst['p1'], rs(8000));
      // Overdue 12,000 + due today 10,000 = 22,000 = 30,000 − 8,000.
      expect(v.held, rs(22000));
      expect(v.heldOverdue, rs(12000));
      expect(v.effectiveOverdue, Money.zero);
      expect(v.heldByRow['c1-i1'], rs(2000));
    });
  });

  group('outcomes', () {
    test('kept early, before the promised date', () {
      final txs = <LedgerTransaction>[tx('c1', rs(30000), _today)];
      final v = view(<Promise>[promise('p1')], txs: txs);
      expect(v.outcomes['p1'], PromiseOutcome.kept);
      expect(v.open, isNull);
      expect(v.held, Money.zero);
    });

    test('kept on the date', () {
      final on = d(2023, 11, 16);
      final txs = <LedgerTransaction>[tx('c1', rs(30000), on)];
      final v = view(<Promise>[promise('p1')], txs: txs, today: on);
      expect(v.outcomes['p1'], PromiseOutcome.kept);
    });

    test('kept by the last-minute payment, seen days later', () {
      final txs = <LedgerTransaction>[
        tx('c1', rs(20000), d(2023, 11, 15)),
        tx('c1', rs(10000), d(2023, 11, 16)),
      ];
      final v = view(
        <Promise>[promise('p1')],
        txs: txs,
        today: d(2023, 11, 20),
      );
      expect(v.outcomes['p1'], PromiseOutcome.kept);
      expect(v.collectedAgainst['p1'], rs(30000));
    });

    test('open through the promised date, broken the day after', () {
      final txs = <LedgerTransaction>[tx('c1', rs(20000), d(2023, 11, 15))];
      final onDay = view(
        <Promise>[promise('p1')],
        txs: txs,
        today: d(2023, 11, 16),
      );
      expect(onDay.outcomes['p1'], PromiseOutcome.open);
      final after = view(
        <Promise>[promise('p1')],
        txs: txs,
        today: d(2023, 11, 17),
      );
      expect(after.outcomes['p1'], PromiseOutcome.broken);
      expect(after.open, isNull);
      expect(
        after.effectiveOverdue,
        project(makeContract(), txs, d(2023, 11, 17)).overdueAmount,
      );
      expect(after.hasEffectiveOverdue, isTrue);
    });

    test('payments outside the window do not count', () {
      final txs = <LedgerTransaction>[
        tx('c1', rs(10000), d(2023, 11, 13)), // before recordedOnDate
        tx('c1', rs(20000), d(2023, 11, 17)), // after promisedOn
      ];
      final v = view(
        <Promise>[promise('p1')],
        txs: txs,
        today: d(2023, 11, 17),
      );
      expect(v.collectedAgainst['p1'], Money.zero);
      expect(v.outcomes['p1'], PromiseOutcome.broken);
    });

    test('a later reversal of a window payment un-keeps the promise', () {
      final txs = <LedgerTransaction>[
        tx('c1', rs(30000), _today, id: 'pay'),
        tx(
          'c1',
          rs(30000),
          d(2023, 11, 20),
          type: TxType.reversal,
          reversesTxId: 'pay',
        ),
      ];
      final kept = view(
        <Promise>[promise('p1')],
        txs: txs.sublist(0, 1),
        today: d(2023, 11, 20),
      );
      expect(kept.outcomes['p1'], PromiseOutcome.kept);
      final v = view(
        <Promise>[promise('p1')],
        txs: txs,
        today: d(2023, 11, 20),
      );
      expect(v.collectedAgainst['p1'], Money.zero);
      expect(v.outcomes['p1'], PromiseOutcome.broken);
    });

    test('non-cash transactions do not count; unknown reversals by mode', () {
      final txs = <LedgerTransaction>[
        tx('c1', rs(5000), _today, type: TxType.waiver, id: 'w'),
        // Reversal of a known waiver: not cash.
        tx('c1', rs(5000), _today, type: TxType.reversal, reversesTxId: 'w'),
        // Unknown original, no mode: a waiver reversal, not cash.
        tx(
          'c1',
          rs(1000),
          _today,
          type: TxType.reversal,
          reversesTxId: 'gone',
          noMode: true,
        ),
        // Unknown original with a mode: a payment reversal.
        tx('c1', rs(2000), _today, type: TxType.reversal, reversesTxId: 'x'),
        // No original id at all, with a mode: counts as a payment reversal.
        tx('c1', rs(500), _today, type: TxType.reversal),
        tx('c1', rs(9000), _today, type: TxType.rolloverSettlement),
        tx('c1', rs(1), _today, type: TxType.disbursement),
        tx('c1', Money.zero, _today, type: TxType.reschedule),
        tx('c1', rs(10000), _today),
      ];
      final v = view(<Promise>[promise('p1')], txs: txs);
      expect(v.collectedAgainst['p1'], rs(7500));
      expect(v.outcomes['p1'], PromiseOutcome.open);
    });

    test('withdrawn returns the dues to overdue immediately', () {
      final v = view(<Promise>[promise('p1'), withdrawal('w1', 'p1')]);
      expect(v.outcomes, <String, PromiseOutcome>{
        'p1': PromiseOutcome.withdrawn,
      });
      expect(v.open, isNull);
      expect(v.effectiveOverdue, rs(20000));
    });

    test('a withdrawal naming nothing has no effect', () {
      final v = view(<Promise>[promise('p1'), withdrawal('w1', null)]);
      expect(v.outcomes['p1'], PromiseOutcome.open);
    });

    test('other contracts are ignored', () {
      final v = view(
        <Promise>[
          promise('p1'),
          promise('p2', contractId: 'c2'),
          withdrawal('w2', 'p1', contractId: 'c2'),
        ],
        txs: <LedgerTransaction>[tx('c2', rs(30000), _today)],
      );
      expect(v.outcomes.keys, <String>['p1']);
      expect(v.outcomes['p1'], PromiseOutcome.open);
      expect(v.collectedAgainst['p1'], Money.zero);
    });

    test('a promise without a date or amount uses safe defaults', () {
      final v = view(<Promise>[promise('p1', noAmount: true, noDate: true)]);
      // Window = the recorded day; ₹0 is reached at once.
      expect(v.outcomes['p1'], PromiseOutcome.kept);
      final open = promiseViewFor(
        project(makeContract(), const [], _today),
        <Promise>[promise('p2', noDate: true)],
        const [],
        _today,
      );
      expect(open.outcomes['p2'], PromiseOutcome.open);
    });
  });

  group('two-open race (offline)', () {
    test('newest recordedOnDate stays open; older is withdrawn', () {
      final v = view(<Promise>[
        promise('p-new', amount: rs(10000), recordedOn: _today),
        promise('p-old', recordedOn: d(2023, 11, 13)),
      ]);
      expect(v.open!.id, 'p-new');
      expect(v.outcomes['p-old'], PromiseOutcome.withdrawn);
      expect(v.held, rs(10000));
    });

    test('same day: newest recorded time wins', () {
      final v = view(<Promise>[
        promise('a', at: DateTime.utc(2023, 11, 14, 5)),
        promise('b', at: DateTime.utc(2023, 11, 14, 9)),
      ]);
      expect(v.open!.id, 'b');
      expect(v.outcomes['a'], PromiseOutcome.withdrawn);
    });

    test('same day and time: highest id wins', () {
      final v = view(<Promise>[promise('b'), promise('a'), promise('c')]);
      expect(v.open!.id, 'c');
      expect(v.outcomes['a'], PromiseOutcome.withdrawn);
      expect(v.outcomes['b'], PromiseOutcome.withdrawn);
    });
  });

  group('interest loans', () {
    // ₹10,000 at 2% a week from 7 Dec 2026, nothing paid. On 21 Dec:
    // 7 + 14 Dec overdue (₹400), 21 Dec due today (₹200).
    final t = ifx.day(2026, 12, 21);

    PromiseView iview(Contract c, Money amount) {
      final p = projectAny(
        contract: c,
        installments: const <Installment>[],
        transactions: const <LedgerTransaction>[],
        today: t,
      );
      final pr = promise(
        'p1',
        amount: amount,
        recordedOn: t,
        promisedOn: ifx.day(2026, 12, 23),
      );
      return promiseViewFor(p, <Promise>[pr], const [], t);
    }

    test('open-ended: held over periods keyed seq@dueDate', () {
      final v = iview(ifx.interestLoan(), ifx.r(500));
      expect(v.held, ifx.r(500));
      expect(v.heldOverdue, ifx.r(400));
      expect(v.effectiveOverdue, Money.zero);
      expect(v.heldRowKeys, <String>[
        '1@2026-12-07',
        '2@2026-12-14',
        '3@2026-12-21',
      ]);
      expect(v.heldByRow['3@2026-12-21'], ifx.r(100));
    });

    test('fixed principal: covers interest + principal parts', () {
      final c = ifx.interestLoan(
        style: RepaymentStyle.fixedPrincipal,
        principalPerPeriodRs: 1000,
      );
      final p = projectAny(
        contract: c,
        installments: const <Installment>[],
        transactions: const <LedgerTransaction>[],
        today: t,
      );
      final v = iview(c, ifx.r(100000));
      final dueToday = p.rows
          .where((ProjectedRow r) => r.status == RowStatus.dueToday)
          .fold(Money.zero, (Money a, ProjectedRow r) => a + r.remaining);
      expect(p.overdueAmount, greaterThan(ifx.r(2000)));
      expect(v.heldOverdue, p.overdueAmount);
      expect(v.held, p.overdueAmount + dueToday);
      expect(v.effectiveOverdue, Money.zero);
    });
  });

  test('promiseRowKey: installment id, else seq@dueDate', () {
    final p = project(makeContract(), const [], _today);
    expect(promiseRowKey(p.rows.first), 'c1-i1');
    final ip = projectAny(
      contract: ifx.interestLoan(),
      installments: const <Installment>[],
      transactions: const <LedgerTransaction>[],
      today: ifx.day(2026, 12, 21),
    );
    expect(promiseRowKey(ip.rows.first), '1@2026-12-07');
  });

  group('promisableAmount (Task 6)', () {
    test('upfront: overdue + still open due today', () {
      final c = makeContract();
      expect(promisableAmount(project(c, const [], _today)), rs(30000));
      expect(promisableAmount(project(c, const [], d(2023, 10, 30))), rs(0));
    });

    test('interest: overdue + the current period due today', () {
      final c = ifx.interestLoan();
      final t = ifx.day(2026, 12, 14);
      final p = projectAny(
        contract: c,
        installments: const <Installment>[],
        transactions: const <LedgerTransaction>[],
        today: t,
      );
      expect(promisableAmount(p), p.overdueAmount + ifx.r(200));
    });
  });
}
