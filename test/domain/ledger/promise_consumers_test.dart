import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart' as ifx;
import 'ledger_fixtures.dart';
import 'promise_fixtures.dart';

// Sprint 4 Task 7: every overdue consumer reads the promise overlay.
//
// Upfront reference loan (ledger_fixtures): ₹10,000 weekly from Tue 31 Oct
// 2023. On Tue 14 Nov: 31 Oct (14 days) + 7 Nov (7 days) overdue = ₹20,000,
// 14 Nov due today (₹10,000).
final CivilDate _today = d(2023, 11, 14);
final CivilDate _promisedOn = d(2023, 11, 16);

ContractProjection _p([String id = 'c1']) =>
    project(makeContract(id: id), const <LedgerTransaction>[], _today);

PromiseView _view(ContractProjection p, Money amount, {bool noDate = false}) =>
    promiseViewFor(
      p,
      <Promise>[
        promiseDoc(
          'p-${p.contract.id}',
          contractId: p.contract.id,
          amount: amount,
          recordedOn: _today,
          promisedOn: _promisedOn,
          noDate: noDate,
        ),
      ],
      const <LedgerTransaction>[],
      _today,
    );

PromiseView _none(ContractProjection p) =>
    promiseViewFor(p, const <Promise>[], const <LedgerTransaction>[], _today);

PortfolioMetrics _metrics(
  List<ContractProjection> ps, [
  Map<String, PromiseView>? views,
]) => computePortfolio(
  projections: ps,
  allTransactions: const <LedgerTransaction>[],
  today: _today,
  contractsById: <String, Contract>{
    for (final p in ps) p.contract.id: p.contract,
  },
  promiseViews: views,
);

// Interest loan: ₹10,000 at 2% a week from 7 Dec 2026. On 21 Dec: 7 + 14
// Dec overdue (₹400), 21 Dec due today (₹200).
final CivilDate _it = ifx.day(2026, 12, 21);

ContractProjection _ip() => projectAny(
  contract: ifx.interestLoan(),
  installments: const <Installment>[],
  transactions: const <LedgerTransaction>[],
  today: _it,
);

PromiseView _iview(ContractProjection p, Money amount) => promiseViewFor(
  p,
  <Promise>[
    promiseDoc(
      'ip1',
      contractId: p.contract.id,
      amount: amount,
      recordedOn: _it,
      promisedOn: ifx.day(2026, 12, 23),
    ),
  ],
  const <LedgerTransaction>[],
  _it,
);

void main() {
  group('overlay helpers', () {
    test('no promise: nothing held, raw count and days (F-4)', () {
      final p = _p();
      final v = _none(p);
      expect(v.isHolding, isFalse);
      expect(v.heldOn(p.rows.first), Money.zero);
      expect(v.uncoveredOn(p.rows.first), rs(10000));
      expect(v.fullyHolds(p.rows.first), isFalse);
      expect(effectiveOverdueCount(p, v), p.overdueCount);
      expect(effectiveOverdueCount(p, null), 2);
      expect(effectiveMaxDaysOverdue(p, v), p.maxDaysOverdue);
      expect(effectiveMaxDaysOverdue(p, null), 14);
      expect(effectiveOverdueRows(p, null).length, 2);
    });

    test('partial hold: oldest row covered, the rest still overdue', () {
      final p = _p();
      final v = _view(p, rs(15000));
      expect(v.fullyHolds(p.rows[0]), isTrue);
      expect(v.fullyHolds(p.rows[1]), isFalse);
      expect(v.uncoveredOn(p.rows[1]), rs(5000));
      expect(effectiveOverdueRows(p, v).map((ProjectedRow r) => r.seq), <int>[
        2,
      ]);
      expect(effectiveOverdueCount(p, v), 1);
      expect(effectiveMaxDaysOverdue(p, v), 7);
    });

    test('full hold: nothing overdue, 0 days', () {
      final p = _p();
      final v = _view(p, rs(30000));
      expect(effectiveOverdueCount(p, v), 0);
      expect(effectiveMaxDaysOverdue(p, v), 0);
      expect(v.uncoveredOn(p.rows[2]), Money.zero);
    });
  });

  group('contractStanding', () {
    test('no view / no promise: the projection standing', () {
      final p = _p();
      expect(contractStanding(p), Standing.overdue);
      expect(contractStanding(p, _none(p)), Standing.overdue);
    });

    test('promise holds all overdue → promised', () {
      final p = _p();
      expect(contractStanding(p, _view(p, rs(20000))), Standing.promised);
    });

    test('promise holds part of it → still overdue (precedence)', () {
      final p = _p();
      expect(contractStanding(p, _view(p, rs(15000))), Standing.overdue);
    });

    test('promised beats due today', () {
      // On 31 Oct only the first row is due (today).
      final t = d(2023, 10, 31);
      final p = project(makeContract(), const <LedgerTransaction>[], t);
      expect(contractStanding(p), Standing.dueToday);
      final v = promiseViewFor(
        p,
        <Promise>[
          promiseDoc('p', contractId: 'c1', amount: rs(5000), recordedOn: t),
        ],
        const <LedgerTransaction>[],
        t,
      );
      expect(contractStanding(p, v), Standing.promised);
    });

    test('interest loan: fully held → promised; part → overdue', () {
      final p = _ip();
      expect(contractStanding(p), Standing.overdue);
      expect(contractStanding(p, _iview(p, ifx.r(400))), Standing.promised);
      expect(contractStanding(p, _iview(p, ifx.r(300))), Standing.overdue);
    });
  });

  group('borrowerListStats', () {
    test('no views: unchanged', () {
      final s = borrowerListStats(<ContractProjection>[_p()], _today);
      expect(s.standing, Standing.overdue);
      expect(s.maxDaysOverdue, 14);
      expect(s.promisedCount, 0);
      expect(s.promisedOn, isNull);
    });

    test('promised counted apart; earliest date kept', () {
      final a = _p('c1');
      final b = _p('c2');
      final s = borrowerListStats(
        <ContractProjection>[a, b],
        _today,
        views: <String, PromiseView>{
          'c1': _view(a, rs(20000)),
          'c2': promiseViewFor(
            b,
            <Promise>[
              promiseDoc(
                'p2',
                contractId: 'c2',
                amount: rs(20000),
                recordedOn: _today,
                promisedOn: d(2023, 11, 15),
              ),
            ],
            const <LedgerTransaction>[],
            _today,
          ),
        },
      );
      expect(s.standing, Standing.promised);
      expect(s.promisedCount, 2);
      expect(s.promisedOn, d(2023, 11, 15));
      expect(s.maxDaysOverdue, 0);

      // Same loans the other way round: the earlier date still wins.
      final r = borrowerListStats(
        <ContractProjection>[b, a],
        _today,
        views: <String, PromiseView>{
          'c1': _view(a, rs(20000)),
          'c2': _view(b, rs(20000)),
        },
      );
      expect(r.promisedOn, _promisedOn);
    });

    test('a promise with no date counts, without a date', () {
      final a = _p();
      final s = borrowerListStats(
        <ContractProjection>[a],
        _today,
        views: <String, PromiseView>{'c1': _view(a, rs(20000), noDate: true)},
      );
      expect(s.standing, Standing.promised);
      expect(s.promisedOn, isNull);
    });

    test('overdue on another loan wins; days are the effective ones', () {
      final a = _p('c1');
      final b = _p('c2');
      final s = borrowerListStats(
        <ContractProjection>[a, b],
        _today,
        views: <String, PromiseView>{
          'c1': _view(a, rs(20000)),
          'c2': _view(b, rs(15000)),
        },
      );
      expect(s.standing, Standing.overdue);
      expect(s.promisedCount, 1);
      expect(s.maxDaysOverdue, 7);
    });

    test('summarizeBorrower passes the views to its stats', () {
      final a = _p();
      final s = summarizeBorrower(
        active: <ContractProjection>[a],
        contracts: const <Contract>[],
        transactions: const <LedgerTransaction>[],
        today: _today,
        views: <String, PromiseView>{'c1': _view(a, rs(20000))},
      );
      expect(s.stats.standing, Standing.promised);
    });
  });

  group('computePortfolio', () {
    test('no views / no promises: identical figures (F-4)', () {
      final p = _p();
      final raw = _metrics(<ContractProjection>[p]);
      final none = _metrics(
        <ContractProjection>[p],
        <String, PromiseView>{'c1': _none(p)},
      );
      for (final m in <PortfolioMetrics>[raw, none]) {
        expect(m.totalOverdue, rs(20000));
        expect(m.overdueInstallmentCount, 2);
        expect(m.maxDaysOverdue, 14);
        expect(m.overdueList.length, 2);
        expect(m.promisedLoans, isEmpty);
        expect(m.promisedAmount, Money.zero);
        expect(m.promisedCount, 0);
        expect(m.receivableBreakdown.overdue.amount, rs(20000));
      }
      final day = none.calendarBuckets(2023, 10)[30];
      expect(day.overdue, rs(10000));
      expect(day.promised, Money.zero);
      expect(day.hasPromisedDot, isFalse);
    });

    test('full hold: overdue KPI 0, the loan is in the Promised group', () {
      final p = _p();
      final m = _metrics(
        <ContractProjection>[p],
        <String, PromiseView>{'c1': _view(p, rs(30000))},
      );
      expect(m.totalOverdue, Money.zero);
      expect(m.overdueInstallmentCount, 0);
      expect(m.maxDaysOverdue, 0);
      expect(m.overdueList, isEmpty);
      expect(m.overdueLoanCount, 0);
      expect(m.promisedCount, 1);
      expect(m.promisedAmount, rs(30000));
      final l = m.promisedLoans.single;
      expect(l.contractId, 'c1');
      expect(l.promisedOn, _promisedOn);
      expect(l.held, rs(30000));
      expect(l.heldOverdue, rs(20000));
      expect(l.toCollect, rs(30000));
      expect(l.heldOverdueRows, 2);
      expect(l.daysOverdue, 14);
      expect(l.oldestDueDate, d(2023, 10, 31));
      expect(l.isInterest, isFalse);
      expect(l.reasonCode, PromiseReason.notHome);
      expect(l.reasonText, isNull);

      // Calendar: the overdue days show as promised, not overdue.
      final oct31 = m.calendarBuckets(2023, 10)[30];
      expect(oct31.overdueCount, 0);
      expect(oct31.hasOverdueDot, isFalse);
      expect(oct31.promised, rs(10000));
      expect(oct31.hasPromisedDot, isTrue);
      final totals = CalendarTotals.of(m.calendarBuckets(2023, 11));
      expect(totals.promised, rs(10000));
      expect(totals.overdue, Money.zero);

      // Due today: held, shown as promised.
      final today = m.todayDue.items.single;
      expect(today.held, rs(10000));
      expect(today.promisedOn, _promisedOn);
      expect(today.isFullyHeld, isTrue);
      final rows = m.dueItemsBetween(d(2023, 10, 31), d(2023, 10, 31));
      expect(rows.single.isFullyHeld, isTrue);
    });

    test('partial hold: the uncovered part stays overdue', () {
      final p = _p();
      final m = _metrics(
        <ContractProjection>[p],
        <String, PromiseView>{'c1': _view(p, rs(15000))},
      );
      expect(m.totalOverdue, rs(5000));
      expect(m.overdueInstallmentCount, 1);
      expect(m.maxDaysOverdue, 7);
      final item = m.overdueList.single;
      expect(item.seq, 2);
      expect(item.amount, rs(5000));
      final l = m.promisedLoans.single;
      expect(l.heldOverdue, rs(15000));
      // Row 2 is only partly held, so it is in overdueList, not counted here.
      expect(l.heldOverdueRows, 1);
      expect(l.daysOverdue, 14);
      final nov7 = m.calendarBuckets(2023, 11)[6];
      expect(nov7.overdue, rs(5000));
      expect(nov7.overdueCount, 1);
      expect(nov7.promised, rs(5000));
      expect(nov7.promisedCount, 1);
      expect(m.todayDue.items.single.held, Money.zero);
      expect(m.todayDue.items.single.promisedOn, isNull);
    });

    test('promised loans sort by date, then loan number, then id', () {
      final a = project(
        makeContract(id: 'a', loanNo: 2),
        const <LedgerTransaction>[],
        _today,
      );
      final b = project(
        makeContract(id: 'b', loanNo: 1),
        const <LedgerTransaction>[],
        _today,
      );
      final c = project(
        makeContract(id: 'c', loanNo: 1),
        const <LedgerTransaction>[],
        _today,
      );
      final e = project(
        makeContract(id: 'e', loanNo: 3),
        const <LedgerTransaction>[],
        _today,
      );
      PromiseView on(ContractProjection p, CivilDate date) => promiseViewFor(
        p,
        <Promise>[
          promiseDoc(
            'p-${p.contract.id}',
            contractId: p.contract.id,
            amount: rs(20000),
            recordedOn: _today,
            promisedOn: date,
          ),
        ],
        const <LedgerTransaction>[],
        _today,
      );
      final m = _metrics(
        <ContractProjection>[e, c, a, b],
        <String, PromiseView>{
          'a': on(a, _promisedOn),
          'b': on(b, _promisedOn),
          'c': on(c, _promisedOn),
          'e': on(e, d(2023, 11, 15)),
        },
      );
      expect(m.promisedLoans.map((PromisedLoan l) => l.contractId), <String>[
        'e',
        'b',
        'c',
        'a',
      ]);
    });

    test('a promise with no date sorts on its recorded day', () {
      final p = _p();
      final m = _metrics(
        <ContractProjection>[p],
        <String, PromiseView>{'c1': _view(p, rs(20000), noDate: true)},
      );
      expect(m.promisedLoans.single.promisedOn, _today);
    });

    test('an open promise holding nothing is not a promised loan', () {
      // Nothing overdue or due today on 30 Oct: the promise holds ₹0.
      final t = d(2023, 10, 30);
      final p = project(makeContract(), const <LedgerTransaction>[], t);
      final v = promiseViewFor(
        p,
        <Promise>[
          promiseDoc('p', contractId: 'c1', amount: rs(5000), recordedOn: t),
        ],
        const <LedgerTransaction>[],
        t,
      );
      expect(v.hasOpen, isTrue);
      expect(v.isHolding, isFalse);
      final m = computePortfolio(
        projections: <ContractProjection>[p],
        allTransactions: const <LedgerTransaction>[],
        today: t,
        contractsById: <String, Contract>{'c1': p.contract},
        promiseViews: <String, PromiseView>{'c1': v},
      );
      expect(m.promisedLoans, isEmpty);
      expect(contractStanding(p, v), Standing.onTrack);
    });

    test('interest loan: overdue KPI excludes the held interest', () {
      final p = _ip();
      final raw = computePortfolio(
        projections: <ContractProjection>[p],
        allTransactions: const <LedgerTransaction>[],
        today: _it,
        contractsById: <String, Contract>{p.contract.id: p.contract},
      );
      expect(raw.totalOverdue, ifx.r(400));
      final m = computePortfolio(
        projections: <ContractProjection>[p],
        allTransactions: const <LedgerTransaction>[],
        today: _it,
        contractsById: <String, Contract>{p.contract.id: p.contract},
        promiseViews: <String, PromiseView>{
          p.contract.id: _iview(p, ifx.r(500)),
        },
      );
      expect(m.totalOverdue, Money.zero);
      expect(m.overdueList, isEmpty);
      final l = m.promisedLoans.single;
      expect(l.isInterest, isTrue);
      expect(l.held, ifx.r(500));
      expect(l.heldOverdue, ifx.r(400));
      expect(l.heldOverdueRows, 2);
    });
  });

  group('overdue tracker Promised group', () {
    test('keeps loans that hold overdue money; totals heldOverdue', () {
      final a = _p('c1');
      // On 31 Oct the c2 promise only covers money due today.
      final m = _metrics(
        <ContractProjection>[a],
        <String, PromiseView>{'c1': _view(a, rs(25000))},
      );
      final t = d(2023, 10, 31);
      final b = project(makeContract(id: 'c2'), const <LedgerTransaction>[], t);
      final bm = computePortfolio(
        projections: <ContractProjection>[b],
        allTransactions: const <LedgerTransaction>[],
        today: t,
        contractsById: <String, Contract>{'c2': b.contract},
        promiseViews: <String, PromiseView>{
          'c2': promiseViewFor(
            b,
            <Promise>[
              promiseDoc(
                'p',
                contractId: 'c2',
                amount: rs(5000),
                recordedOn: t,
              ),
            ],
            const <LedgerTransaction>[],
            t,
          ),
        },
      );
      final g = PromisedGroup.of(<PromisedLoan>[
        ...m.promisedLoans,
        ...bm.promisedLoans,
      ]);
      expect(g.count, 1);
      expect(g.isEmpty, isFalse);
      expect(g.total, rs(20000));
      expect(g.loans.single.contractId, 'c1');
      expect(PromisedGroup.of(const <PromisedLoan>[]).isEmpty, isTrue);
    });

    test('promiseReasonText', () {
      expect(promiseReasonText(PromiseReason.notHome, null), 'Not at home');
      expect(
        promiseReasonText(PromiseReason.travelling, ' To Pune '),
        'Travelling · To Pune',
      );
      expect(promiseReasonText(PromiseReason.other, 'Shop shut'), 'Shop shut');
      expect(promiseReasonText(PromiseReason.other, '  '), 'Other');
      expect(promiseReasonText(null, null), 'Other');
    });
  });

  group('notification plan', () {
    const prefs = NotificationPrefs();
    List<PlannedNotification> plan(
      PortfolioMetrics m, {
      NotificationPrefs p = prefs,
    }) => planCollectionNotifications(
      prefs: p,
      today: _today,
      nowMinuteOfDay: 0,
      rows: m.dueItemsBetween(_today, _today.addDays(13)),
      overdue: m.overdueList,
      promised: m.promisedLoans,
      companyName: 'Sri Lakshmi Finance',
      companyId: 'co1',
    );

    PlannedNotification? nudgeOn(List<PlannedNotification> n, CivilDate on) {
      for (final x in n) {
        if (x.kind == NotificationKind.overdue && x.date == on) return x;
      }
      return null;
    }

    test('no promises: the nudge counts every overdue row', () {
      final n = plan(_metrics(<ContractProjection>[_p()]));
      expect(nudgeOn(n, _today)!.body, '2 overdue · ₹20,000 · highest 14 days');
      expect(
        n.where((PlannedNotification x) => x.kind == NotificationKind.promise),
        isEmpty,
      );
    });

    test('held money is out of the nudge until the date has passed', () {
      final p = _p();
      final m = _metrics(
        <ContractProjection>[p],
        <String, PromiseView>{'c1': _view(p, rs(30000))},
      );
      final n = plan(m);
      expect(nudgeOn(n, _today), isNull);
      expect(nudgeOn(n, d(2023, 11, 15)), isNull);
      expect(nudgeOn(n, _promisedOn), isNull);
      // 17 Nov: assumed broken: 31 Oct + 7 Nov (held overdue) + 14 Nov.
      expect(
        nudgeOn(n, d(2023, 11, 17))!.body,
        '3 overdue · ₹30,000 · highest 17 days',
      );

      final reminder = n.singleWhere(
        (PlannedNotification x) => x.kind == NotificationKind.promise,
      );
      expect(reminder.date, _promisedOn);
      expect(reminder.id, promiseIdBase);
      expect(reminder.contractId, 'c1');
      expect(reminder.companyId, 'co1');
      expect(reminder.title, 'Sri Lakshmi Finance');
      expect(reminder.body, 'Anita Sharma promised ₹30,000 today · Loan #01');
    });

    test('partial hold: the uncovered part still nudges', () {
      final p = _p();
      final m = _metrics(
        <ContractProjection>[p],
        <String, PromiseView>{'c1': _view(p, rs(15000))},
      );
      expect(
        nudgeOn(plan(m), _today)!.body,
        '1 overdue · ₹5,000 · highest 7 days',
      );
    });

    test('a promise only on money due today adds nothing once broken', () {
      final t = d(2023, 10, 31);
      final b = project(makeContract(), const <LedgerTransaction>[], t);
      final m = computePortfolio(
        projections: <ContractProjection>[b],
        allTransactions: const <LedgerTransaction>[],
        today: t,
        contractsById: <String, Contract>{'c1': b.contract},
        promiseViews: <String, PromiseView>{
          'c1': promiseViewFor(
            b,
            <Promise>[
              promiseDoc(
                'p',
                contractId: 'c1',
                amount: rs(4000),
                recordedOn: t,
              ),
            ],
            const <LedgerTransaction>[],
            t,
          ),
        },
      );
      final n = planCollectionNotifications(
        prefs: prefs,
        today: t,
        nowMinuteOfDay: 0,
        rows: m.dueItemsBetween(t, t.addDays(13)),
        overdue: m.overdueList,
        promised: m.promisedLoans,
        companyName: 'X',
      );
      // 1 Nov: ₹6,000 of the 31 Oct row is not held.
      expect(
        nudgeOn(n, d(2023, 11, 1))!.body,
        '1 overdue · ₹6,000 · highest 1 day',
      );
      // 3 Nov (after the 2 Nov promise): the whole row.
      expect(
        nudgeOn(n, d(2023, 11, 3))!.body,
        '1 overdue · ₹10,000 · highest 3 days',
      );
    });

    test('overdue nudges off: no promise reminder either', () {
      final p = _p();
      final m = _metrics(
        <ContractProjection>[p],
        <String, PromiseView>{'c1': _view(p, rs(30000))},
      );
      final n = plan(m, p: const NotificationPrefs(overdueNudgeEnabled: false));
      expect(
        n.where((PlannedNotification x) => x.kind == NotificationKind.promise),
        isEmpty,
      );
    });
  });
}
