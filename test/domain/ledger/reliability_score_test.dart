import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart';
import 'ledger_fixtures.dart';
import 'promise_fixtures.dart';

/// Sprint 6 Task 12: `scoreBorrower` (D-1, D-2, G-2).
void main() {
  ScoredDue due(CivilDate on, [CivilDate? cleared]) =>
      ScoredDue(dueDate: on, due: rs(100), clearedOn: cleared);

  ScoredLoan loan(List<ScoredDue> dues, {String id = 'c1'}) =>
      ScoredLoan(contractId: id, kind: ContractKind.upfront, dues: dues);

  ScoredPromise broken(CivilDate on) =>
      ScoredPromise(promisedOn: on, outcome: PromiseOutcome.broken);

  final today = d(2026, 12, 14);

  ReliabilityScore score(
    List<ScoredDue> dues, {
    List<ScoredPromise> promises = const <ScoredPromise>[],
    CivilDate? on,
  }) => scoreBorrower(
    loans: <ScoredLoan>[loan(dues)],
    promises: promises,
    today: on ?? today,
  );

  /// [onTime] / [late] / [missed] dues on the 5th of January onward.
  List<ScoredDue> mix(int onTime, int late, int missed) => <ScoredDue>[
    for (var i = 0; i < onTime; i++) due(d(2026, 1, 5), d(2026, 1, 5)),
    for (var i = 0; i < late; i++) due(d(2026, 1, 5), d(2026, 1, 6)),
    for (var i = 0; i < missed; i++) due(d(2026, 1, 5)),
  ];

  void expectMonthlySumsMatch(ReliabilityScore s) {
    expect(s.monthly, hasLength(12));
    int sum(int Function(MonthOutcome) f) =>
        s.monthly.fold(0, (int a, MonthOutcome m) => a + f(m));
    expect(sum((MonthOutcome m) => m.onTime), s.onTime);
    expect(sum((MonthOutcome m) => m.late), s.late);
    expect(sum((MonthOutcome m) => m.missed), s.missed);
    expect(sum((MonthOutcome m) => m.brokenPromises), s.brokenPromises);
    expect(sum((MonthOutcome m) => m.dues), s.duesCounted);
  }

  group('scoreBorrower', () {
    test('golden: 19 on time, 2 late, 1 missed, 1 broken → 86% Fair', () {
      final dues = <ScoredDue>[
        for (var m = 1; m <= 12; m++) due(d(2026, m, 5), d(2026, m, 5)),
        // Paid early counts as on time.
        for (var m = 1; m <= 7; m++) due(d(2026, m, 10), d(2026, m, 8)),
        due(d(2026, 3, 20), d(2026, 3, 23)),
        due(d(2026, 9, 20), d(2026, 9, 27)),
        due(d(2026, 7, 20)),
      ];
      final s = score(dues, promises: <ScoredPromise>[broken(d(2026, 7, 25))]);
      expect(s.onTime, 19);
      expect(s.late, 2);
      expect(s.missed, 1);
      expect(s.brokenPromises, 1);
      expect(s.duesCounted, 22);
      expect(s.percent, 86);
      expect(s.band, ReliabilityBand.fair);
      expect(s.monthly.first.month, '2026-01');
      expect(s.monthly.last.month, '2026-12');
      final jul = s.monthly[6];
      expect(jul.month, '2026-07');
      expect(
        <int>[jul.onTime, jul.late, jul.missed, jul.brokenPromises],
        <int>[2, 0, 1, 1],
      );
      expect(s.monthly[2].late, 1);
      expect(s.monthly[8].late, 1);
      expectMonthlySumsMatch(s);
    });

    test('bands: exactly 90 → Reliable, 89.5 rounds up to 90', () {
      final ninety = score(mix(9, 0, 1));
      expect(ninety.percent, 90);
      expect(ninety.band, ReliabilityBand.reliable);

      // (94 + 0.5) / 100 = 94.5% − 5 = 89.5 → 90.
      final half = score(
        mix(94, 1, 5),
        promises: <ScoredPromise>[broken(d(2026, 2, 1))],
      );
      expect(half.percent, 90);
      expect(half.band, ReliabilityBand.reliable);

      final all = score(mix(3, 0, 0));
      expect(all.percent, 100);
      expect(all.band, ReliabilityBand.reliable);
    });

    test('bands: 89 → Fair, 70 → Fair, 69.5 → 70, 67 → Risky', () {
      expect(score(mix(8, 0, 1)).percent, 89);
      expect(score(mix(8, 0, 1)).band, ReliabilityBand.fair);

      final seventy = score(mix(7, 0, 3));
      expect(seventy.percent, 70);
      expect(seventy.band, ReliabilityBand.fair);

      // (69 + 0.5) / 100 = 69.5% → 70.
      final rounded = score(mix(69, 1, 30));
      expect(rounded.percent, 70);
      expect(rounded.band, ReliabilityBand.fair);

      final risky = score(mix(2, 0, 1));
      expect(risky.percent, 67);
      expect(risky.band, ReliabilityBand.risky);
    });

    test('floored at 0', () {
      final allMissed = score(mix(0, 0, 3));
      expect(allMissed.percent, 0);
      expect(allMissed.band, ReliabilityBand.risky);

      final penalised = score(
        mix(3, 0, 0),
        promises: <ScoredPromise>[
          for (var i = 0; i < 21; i++) broken(d(2026, 6, 1)),
        ],
      );
      expect(penalised.brokenPromises, 21);
      expect(penalised.percent, 0);
    });

    test('fewer than 3 dues → new borrower, no percent', () {
      final s = score(
        mix(2, 0, 0),
        promises: <ScoredPromise>[broken(d(2026, 6, 1))],
      );
      expect(s.percent, isNull);
      expect(s.band, ReliabilityBand.newBorrower);
      expect(s.duesCounted, 2);
      expect(s.brokenPromises, 1);

      final none = scoreBorrower(
        loans: const <ScoredLoan>[],
        promises: const <ScoredPromise>[],
        today: today,
      );
      expect(none.band, ReliabilityBand.newBorrower);
      expect(none.monthly, hasLength(12));
      expect(none.monthly.every((MonthOutcome m) => m.dues == 0), isTrue);
    });

    test('12-month window: 1st of today − 11 months .. today', () {
      final on = d(2026, 3, 31);
      expect(reliabilityWindowStart(on), d(2025, 4, 1));
      expect(reliabilityWindowStart(today), d(2026, 1, 1));
      final s = score(<ScoredDue>[
        due(d(2025, 3, 31), d(2025, 3, 31)), // before the window
        due(d(2025, 4, 1), d(2025, 4, 1)), // first day
        due(d(2025, 12, 31), d(2026, 1, 1)), // late across the year
        due(d(2026, 3, 30)),
        due(d(2026, 4, 1)), // future
      ], on: on);
      expect(<int>[s.onTime, s.late, s.missed], <int>[1, 1, 1]);
      expect(s.monthly.first.month, '2025-04');
      expect(s.monthly.first.onTime, 1);
      expect(s.monthly[8].month, '2025-12');
      expect(s.monthly[8].late, 1);
      expect(s.monthly.last.month, '2026-03');
      expect(s.monthly.last.missed, 1);
      expectMonthlySumsMatch(s);
    });

    test('a due today counts only once cleared', () {
      final open = score(<ScoredDue>[...mix(3, 0, 0), due(today)]);
      expect(open.duesCounted, 3);
      expect(open.percent, 100);

      final paid = score(<ScoredDue>[...mix(2, 0, 0), due(today, today)]);
      expect(paid.onTime, 3);
      expect(paid.monthly.last.onTime, 1);
    });

    test('late: 1 and 7 days score 0.5, 8 days 0, unpaid past due 0', () {
      final s = score(<ScoredDue>[
        due(d(2026, 5, 1), d(2026, 5, 2)),
        due(d(2026, 5, 1), d(2026, 5, 8)),
        due(d(2026, 5, 1), d(2026, 5, 9)),
        due(d(2026, 12, 13)),
      ]);
      expect(<int>[s.onTime, s.late, s.missed], <int>[0, 2, 2]);
      expect(s.percent, 25);
      expect(s.band, ReliabilityBand.risky);
    });

    test('broken promises outside the window and other outcomes ignored', () {
      final s = score(
        mix(3, 0, 0),
        promises: <ScoredPromise>[
          broken(d(2025, 12, 31)),
          broken(d(2026, 12, 15)),
          ScoredPromise(
            promisedOn: d(2026, 6, 1),
            outcome: PromiseOutcome.kept,
          ),
          ScoredPromise(
            promisedOn: d(2026, 6, 1),
            outcome: PromiseOutcome.open,
          ),
          broken(d(2026, 1, 1)),
        ],
      );
      expect(s.brokenPromises, 1);
      expect(s.monthly.first.brokenPromises, 1);
      expect(s.percent, 95);
    });

    test('multiple loans are pooled', () {
      final s = scoreBorrower(
        loans: <ScoredLoan>[
          loan(mix(2, 0, 0)),
          loan(mix(0, 1, 1), id: 'c2'),
        ],
        promises: const <ScoredPromise>[],
        today: today,
      );
      expect(<int>[s.onTime, s.late, s.missed], <int>[2, 1, 1]);
      expect(s.percent, 63); // 2.5 / 4 = 62.5 → 63
    });
  });

  group('scoredLoanFrom (upfront)', () {
    // 10 × ₹10,000 weekly, Tuesdays from 31 Oct 2023.
    final c = makeContract();
    LedgerTransaction pay(
      String id,
      int rupees,
      CivilDate on, {
      TxType type = TxType.payment,
    }) => tx('c1', rs(rupees), on, type: type, id: id);

    ReliabilityScore scoreOf(List<ScoredLoan> loans, CivilDate on) =>
        scoreBorrower(
          loans: loans,
          promises: const <ScoredPromise>[],
          today: on,
        );

    test('rowSettlements dates; extensions excluded; open due today', () {
      final txs = <LedgerTransaction>[
        pay('a', 10000, d(2023, 10, 31)),
        pay('b', 10000, d(2023, 11, 8)),
        pay('c', 10000, d(2023, 11, 22)),
      ];
      final p = project(c, txs, d(2023, 11, 28));
      expect(p.extensionRows, isNotEmpty);
      final l = scoredLoanFrom(p, txs);
      expect(l.contractId, 'c1');
      expect(l.kind, ContractKind.upfront);
      expect(l.dues, hasLength(10));
      expect(l.dues.first.due, rs(10000));
      expect(
        l.dues.take(4).map((ScoredDue x) => x.clearedOn).toList(),
        <CivilDate?>[d(2023, 10, 31), d(2023, 11, 8), d(2023, 11, 22), null],
      );
      // Row 5 is due today and open: not counted.
      final s = scoreOf(<ScoredLoan>[l], d(2023, 11, 28));
      expect(<int>[s.onTime, s.late, s.missed], <int>[1, 1, 2]);
      expect(s.percent, 38); // 3 / 8 = 37.5 → 38
    });

    test('a reversed payment un-clears until paid again', () {
      final reversed = <LedgerTransaction>[
        pay('a', 10000, d(2023, 10, 31)),
        tx(
          'c1',
          rs(10000),
          d(2023, 11, 1),
          type: TxType.reversal,
          id: 'rev',
          reversesTxId: 'a',
        ),
      ];
      final on = d(2023, 11, 10);
      final open = scoredLoanFrom(project(c, reversed, on), reversed);
      expect(open.dues.first.clearedOn, isNull);
      expect(scoreOf(<ScoredLoan>[open], on).missed, 2);

      final repaid = <LedgerTransaction>[
        ...reversed,
        pay('c', 10000, d(2023, 11, 3)),
      ];
      final again = scoredLoanFrom(project(c, repaid, on), repaid);
      expect(again.dues.first.clearedOn, d(2023, 11, 3));
      final s = scoreOf(<ScoredLoan>[again], on);
      expect(<int>[s.onTime, s.late, s.missed], <int>[0, 1, 1]);
    });

    test('a waiver counts as paid on the waive date', () {
      final txs = <LedgerTransaction>[
        pay('w', 10000, d(2023, 11, 7), type: TxType.waiver),
      ];
      final l = scoredLoanFrom(project(c, txs, d(2023, 11, 7)), txs);
      expect(l.dues.first.clearedOn, d(2023, 11, 7));
      final s = scoreOf(<ScoredLoan>[l], d(2023, 11, 7));
      // Row 1 7 days late (0.5); row 2 due today, open, not counted.
      expect(<int>[s.onTime, s.late, s.missed], <int>[0, 1, 0]);
    });

    test('a back-dated payment counts by its paidOn', () {
      final txs = <LedgerTransaction>[
        pay(
          'late-entry',
          10000,
          d(2023, 10, 31),
        ).copyWith(clientRecordedAt: DateTime.utc(2023, 11, 20)),
      ];
      final l = scoredLoanFrom(project(c, txs, d(2023, 11, 20)), txs);
      expect(l.dues.first.clearedOn, d(2023, 10, 31));
      final s = scoreOf(<ScoredLoan>[l], d(2023, 11, 20));
      expect(<int>[s.onTime, s.late, s.missed], <int>[1, 0, 2]);
    });

    test('rescheduled-away rows are excluded, the target row counts', () {
      final installments = <Installment>[
        for (final i in scheduleFor(c))
          if (i.seq == 2) i.copyWith(rescheduledOut: rs(10000)) else i,
        installment(
          c,
          11,
          d(2024, 1, 9),
          rs(10000),
          kind: InstallmentKind.rescheduled,
          rescheduledFromId: 'c1-i2',
        ),
      ];
      final p = project(
        c,
        const <LedgerTransaction>[],
        d(2023, 11, 1),
        installments: installments,
      );
      final l = scoredLoanFrom(p, const <LedgerTransaction>[]);
      expect(l.dues, hasLength(10));
      expect(
        l.dues.map((ScoredDue x) => x.dueDate),
        isNot(contains(d(2023, 11, 7))),
      );
      expect(l.dues.map((ScoredDue x) => x.dueDate), contains(d(2024, 1, 9)));
    });

    test('a cancelled loan contributes no dues', () {
      final cancelled = makeContract(status: ContractStatus.cancelled);
      final l = scoredLoanFrom(
        project(cancelled, const <LedgerTransaction>[], d(2023, 12, 31)),
        const <LedgerTransaction>[],
      );
      expect(l.dues, isEmpty);
    });

    test('closed and active loans are scored together', () {
      final closed = makeContract(
        id: 'c0',
        status: ContractStatus.closed,
        sanctioned: rs(30000),
        firstDue: d(2023, 1, 3),
        disbursedOn: d(2022, 12, 27),
      );
      final closedTxs = <LedgerTransaction>[
        tx('c0', rs(30000), d(2023, 1, 3), id: 'c0-pay'),
      ];
      final activeTxs = <LedgerTransaction>[pay('a', 10000, d(2023, 10, 31))];
      final on = d(2023, 11, 1);
      final s = scoreOf(<ScoredLoan>[
        scoredLoanFrom(project(closed, closedTxs, on), closedTxs),
        scoredLoanFrom(project(c, activeTxs, on), activeTxs),
      ], on);
      // c0: 3 Jan on time, 10 / 17 Jan paid early (on time); c1: 31 Oct.
      expect(<int>[s.onTime, s.late, s.missed], <int>[4, 0, 0]);
      expect(s.band, ReliabilityBand.reliable);
    });
  });

  group('scoredLoanFrom (interest)', () {
    final c = interestLoan();
    ContractProjection projectOf(
      Contract contract,
      List<LedgerTransaction> txs,
      CivilDate on, [
      List<ContractEvent> events = const <ContractEvent>[],
    ]) => projectAny(
      contract: contract,
      installments: const <Installment>[],
      transactions: txs,
      events: events,
      today: on,
    );

    test('capitalised period counts as paid on the event date', () {
      final txs = <LedgerTransaction>[
        ...referencePayments(withLast: false),
        itx('p4', 200, day(2026, 12, 28)),
      ];
      final on = day(2026, 12, 28);
      final l = scoredLoanFrom(
        projectOf(c, txs, on, <ContractEvent>[
          iev(
            'k',
            ContractEventType.interestCapitalise,
            noonIst(day(2026, 12, 23)),
            period: day(2026, 12, 21),
          ),
        ]),
        txs,
      );
      expect(l.kind, ContractKind.interest);
      final dec21 = l.dues.firstWhere(
        (ScoredDue x) => x.dueDate == day(2026, 12, 21),
      );
      // The capitalised period's row due is 0 but it still counts.
      expect(dec21.due, Money.zero);
      expect(dec21.clearedOn, day(2026, 12, 23));
      final s = scoreBorrower(
        loans: <ScoredLoan>[l],
        promises: const <ScoredPromise>[],
        today: on,
      );
      expect(<int>[s.onTime, s.late, s.missed], <int>[3, 1, 0]);
      expect(s.percent, 88);
    });

    test('deferred period counts as paid on the event date', () {
      final txs = referencePayments(withLast: false);
      final on = day(2026, 12, 24);
      final l = scoredLoanFrom(
        projectOf(c, txs, on, <ContractEvent>[
          iev(
            'd',
            ContractEventType.interestDefer,
            noonIst(day(2026, 12, 23)),
            period: day(2026, 12, 21),
          ),
        ]),
        txs,
      );
      final s = scoreBorrower(
        loans: <ScoredLoan>[l],
        promises: const <ScoredPromise>[],
        today: on,
      );
      expect(<int>[s.onTime, s.late, s.missed], <int>[2, 1, 0]);
    });

    test('unpaid interest period is missed', () {
      final txs = referencePayments(withLast: false);
      final on = day(2026, 12, 31);
      final l = scoredLoanFrom(projectOf(c, txs, on), txs);
      final s = scoreBorrower(
        loans: <ScoredLoan>[l],
        promises: const <ScoredPromise>[],
        today: on,
      );
      expect(<int>[s.onTime, s.late, s.missed], <int>[2, 0, 2]);
    });

    test('a period with nothing due (0% rate) is not a due', () {
      final free = interestLoan(rateBps: 0);
      final on = day(2026, 12, 31);
      final p = projectOf(free, const <LedgerTransaction>[], on);
      expect(
        p.rows.where((ProjectedRow r) => !r.dueDate.isAfter(on)),
        isNotEmpty,
      );
      final l = scoredLoanFrom(p, const <LedgerTransaction>[]);
      expect(l.dues, isEmpty);
    });
  });

  group('scoredPromisesFrom', () {
    test('keeps dated promises with an outcome, skips the rest', () {
      final a = promiseDoc(
        'a',
        contractId: 'c1',
        amount: rs(100),
        recordedOn: d(2026, 6, 1),
        promisedOn: d(2026, 6, 3),
      );
      final b = promiseDoc(
        'b',
        contractId: 'c1',
        amount: rs(100),
        recordedOn: d(2026, 6, 1),
        noDate: true,
      );
      final c = promiseDoc(
        'c',
        contractId: 'c1',
        amount: rs(100),
        recordedOn: d(2026, 6, 1),
      );
      final w = promiseDoc(
        'w',
        contractId: 'c1',
        amount: rs(100),
        recordedOn: d(2026, 6, 2),
      ).copyWith(type: PromiseType.withdrawal, withdrawsId: 'a');
      final out = scoredPromisesFrom(
        <Promise>[a, b, c, w],
        <String, PromiseOutcome>{
          'a': PromiseOutcome.broken,
          'b': PromiseOutcome.broken,
          'w': PromiseOutcome.broken,
        },
      );
      expect(out, hasLength(1));
      expect(out.single.promisedOn, d(2026, 6, 3));
      expect(out.single.outcome, PromiseOutcome.broken);
    });
  });
}
