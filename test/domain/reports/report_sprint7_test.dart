import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/overdue_tracker.dart';
import 'package:nordic_ledger/domain/ledger/portfolio_metrics.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_builder.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/domain/reports/report_range.dart';

import '../ledger/interest_fixtures.dart' as il;
import '../ledger/promise_fixtures.dart';
import 'report_fixtures.dart';

// Sprint 7 Task 15: itemised collections, promises, richer loan rows and
// the overdue snapshot (E-1..E-4), the Today range.

const nov5 = CivilDate(2026, 11, 5);
const nov6 = CivilDate(2026, 11, 6);
const nov30 = CivilDate(2026, 11, 30);

const Map<String, ReportBorrower> borrowers = <String, ReportBorrower>{
  'b-c1': ReportBorrower(name: 'Meena S.', phoneE164: '+919845012890'),
  'b-c2': ReportBorrower(name: 'Ravi K.', phoneE164: '+919900011122'),
};

ReportModel build(
  ReportData data, {
  ReportRange? range,
  Set<ReportSection> sections = ReportSection.recommended,
  OverdueSnapshot? overdue,
  CivilDate? today,
  Map<CivilDate, Money> dueByDay = const <CivilDate, Money>{},
}) => buildReport(
  data: data,
  range: range ?? november,
  sections: sections,
  meta: testMeta,
  overdue: overdue,
  today: today,
  dueByDay: dueByDay,
);

/// A payment / reversal recorded at [hour]:[minute] IST on [on].
LedgerTransaction cash(
  String id,
  int amount,
  CivilDate on, {
  int hour = 12,
  int minute = 0,
  String contractId = 'c1',
  int loanNo = 1,
  PaymentMode mode = PaymentMode.cash,
  String? reverses,
  String? reference,
  TxOrigin origin = TxOrigin.live,
}) =>
    tx(
      id,
      type: reverses == null ? TxType.payment : TxType.reversal,
      amount: amount,
      on: on,
      contractId: contractId,
      loanNo: loanNo,
      mode: mode,
      reverses: reverses,
      origin: origin,
    ).copyWith(
      reference: reference,
      clientRecordedAt: DateTime.utc(
        on.year,
        on.month,
        on.day,
        hour,
        minute,
      ).subtract(istOffset),
    );

Promise withdrawalOf(String promiseId, String contractId, CivilDate on) =>
    Promise(
      id: 'w-$promiseId',
      type: PromiseType.withdrawal,
      contractId: contractId,
      borrowerId: 'b-$contractId',
      loanNo: 1,
      recordedOnDate: on,
      withdrawsId: promiseId,
      activityId: 'a-w-$promiseId',
      recordedBy: 'uid-owner',
      recordedByName: 'Kani',
      clientRecordedAt: DateTime.utc(on.year, on.month, on.day, 6),
    );

void main() {
  group('sections', () {
    test('labels, the added set and the recommended defaults', () {
      expect(ReportSection.collectionsItemised.label, 'Collections · itemised');
      expect(ReportSection.promises.label, 'Promises');
      expect(ReportSection.added, <ReportSection>{
        ReportSection.collectionsItemised,
        ReportSection.promises,
      });
      expect(ReportSection.recommended, containsAll(ReportSection.defaults));
      expect(ReportSection.recommended, containsAll(ReportSection.added));
      expect(ReportSection.recommended, isNot(contains(ReportSection.overdue)));
      // The pre-Sprint 7 defaults are unchanged (E-5).
      expect(ReportSection.defaults, isNot(contains(ReportSection.promises)));
    });

    test('outcome labels', () {
      expect(PromiseOutcome.values.map(promiseOutcomeLabel).toList(), <String>[
        'Open',
        'Kept',
        'Broken',
        'Withdrawn',
      ]);
    });
  });

  group('helpers', () {
    test('shortTxRef: first 8 hex digits, uppercased; short ids whole', () {
      expect(shortTxRef('3f2a9c1b-77aa-4b6e-9d1c-0e5f6a7b8c9d'), '3F2A9C1B');
      expect(shortTxRef('p1'), 'P1');
    });

    test('istWallClockOf reads the instant in IST', () {
      expect(
        istWallClockOf(DateTime.utc(2026, 11, 30, 18, 45, 10)),
        DateTime(2026, 12, 1, 0, 15, 10),
      );
    });
  });

  group('Today range (daily collection report)', () {
    test('one day, its own kind and label', () {
      final r = ReportRange.today(nov30);
      expect(r.kind, ReportRangeKind.today);
      expect(r.from, nov30);
      expect(r.to, nov30);
      expect(r.days, 1);
      expect(r.isSingleDay, isTrue);
      expect(r.label, '30 Nov 2026');
      expect(ReportRange.thisMonth(nov30).isSingleDay, isFalse);
    });

    test('lists only today\'s payments, with a one-day subtotal', () {
      final m = build(
        txOnly(<LedgerTransaction>[
          cash('y', 100, nov30.addDays(-1)),
          cash('t1', 300, nov30, hour: 9),
          cash('t2', 200, nov30, hour: 17),
        ]),
        range: ReportRange.today(nov30),
      );
      expect(m.collectionLines.map((CollectionLineRow l) => l.txId), <String>[
        't1',
        't2',
      ]);
      expect(m.collectionLineDays.single.subtotal, const Money(500));
      expect(m.summary.collected, const Money(500));
    });
  });

  group('empty range', () {
    test('no lines, days, promises or due', () {
      final m = build(txOnly(const <LedgerTransaction>[]));
      expect(m.collectionLines, isEmpty);
      expect(m.collectionLineDays, isEmpty);
      expect(m.collectionLinesTotal, Money.zero);
      expect(m.promises, isEmpty);
      expect(m.dueByDay, isEmpty);
    });
  });

  group('collections · itemised (E-1)', () {
    final txs = <LedgerTransaction>[
      cash('p2', 2000, nov6, hour: 10, mode: PaymentMode.upi),
      cash('p1', 1000, nov5, hour: 15, reference: '  UTR 123  '),
      cash('p0', 500, nov5, hour: 9, reference: '   '),
      cash('r1', 1000, nov6, hour: 11, reverses: 'p1'),
      // Same time as p2: the id breaks the tie.
      cash('p3', 700, nov6, hour: 10, contractId: 'c2', loanNo: 2),
      cash('x', 400, nov6, hour: 8, contractId: 'c9', loanNo: 9),
      cash(
        'ob',
        300,
        nov5,
        hour: 8,
        origin: TxOrigin.onboarding,
        contractId: 'c3',
        loanNo: 3,
      ),
      tx('w1', type: TxType.waiver, amount: 50, on: nov5),
      tx('d1', type: TxType.disbursement, amount: 9000, on: nov5),
    ];
    final m = build(
      ReportData(
        transactions: txs,
        createdContracts: <Contract>[
          contract('c3', loanNo: 3, disbursedOn: nov5),
        ],
        cancelledContracts: const <Contract>[],
        borrowers: borrowers,
      ),
    );

    test('one row per payment and reversal, by day, time and id', () {
      expect(m.collectionLines.map((CollectionLineRow l) => l.txId), <String>[
        'ob',
        'p0',
        'p1',
        'x',
        'p2',
        'p3',
        'r1',
      ]);
    });

    test('each row carries ref, time, phone, loan, mode, reference', () {
      final p1 = m.collectionLines.firstWhere(
        (CollectionLineRow l) => l.txId == 'p1',
      );
      expect(p1.ref, 'P1');
      expect(p1.date, nov5);
      expect(p1.dateTime, DateTime(2026, 11, 5, 15));
      expect(p1.borrowerName, 'Meena S.');
      expect(p1.phoneE164, '+919845012890');
      expect(p1.loanNo, 1);
      expect(p1.kind, ContractKind.upfront);
      expect(p1.mode, PaymentMode.cash);
      expect(p1.reference, 'UTR 123');
      expect(p1.amount, const Money(1000));
      expect(p1.recordedBy, 'Kani');
      expect(p1.isReversal, isFalse);
      expect(p1.onboarding, isFalse);
      expect(p1.hasSplit, isFalse);
      expect(p1.interest, isNull);
      expect(p1.principal, isNull);

      final p0 = m.collectionLines[1];
      expect(p0.reference, isNull);
    });

    test('a reversal is negative and flagged', () {
      final r1 = m.collectionLines.last;
      expect(r1.isReversal, isTrue);
      expect(r1.amount, const Money(-1000));
    });

    test('phone: borrowers map, else the loan snapshot, else empty', () {
      String phoneOf(String id) => m.collectionLines
          .firstWhere((CollectionLineRow l) => l.txId == id)
          .phoneE164;
      expect(phoneOf('p3'), '+919900011122');
      expect(phoneOf('ob'), '+919845012890'); // contract c3's snapshot
      expect(phoneOf('x'), '');
      final ob = m.collectionLines.first;
      expect(ob.onboarding, isTrue);
    });

    test('day subtotals equal DayTotal.net; grand total = Collected', () {
      final days = m.collectionLineDays;
      expect(days.map((CollectionLineDay d) => d.date), <CivilDate>[
        nov5,
        nov6,
      ]);
      for (var i = 0; i < days.length; i++) {
        expect(days[i].subtotal, m.collectionsByDay[i].net);
        expect(days[i].paymentCount, m.collectionsByDay[i].paymentCount);
      }
      expect(days[0].subtotal, const Money(1800));
      expect(days[1].reversalCount, 1);
      expect(days[1].subtotal, const Money(2100));
      expect(m.collectionLinesTotal, m.summary.collected);
      expect(m.summary.collected, const Money(3900));
    });

    test('waivers and disbursements are not itemised collections', () {
      expect(
        m.collectionLines.where(
          (CollectionLineRow l) => l.txId == 'w1' || l.txId == 'd1',
        ),
        isEmpty,
      );
    });

    test('existing figures are unchanged by the new rows (E-5)', () {
      final old = buildReport(
        data: ReportData(
          transactions: txs,
          createdContracts: <Contract>[
            contract('c3', loanNo: 3, disbursedOn: nov5),
          ],
          cancelledContracts: const <Contract>[],
        ),
        range: november,
        sections: ReportSection.defaults,
        meta: testMeta,
      );
      expect(old.summary.collected, m.summary.collected);
      expect(old.summary.reversed, m.summary.reversed);
      expect(old.summary.disbursed, m.summary.disbursed);
      expect(old.collectionItems.length, m.collectionItems.length);
    });
  });

  group('itemised interest-loan splits come from the replay', () {
    test('lines carry the same split as the collection items', () {
      final december = ReportRange.custom(
        il.day(2026, 12, 1),
        il.day(2026, 12, 31),
      );
      final history = <LedgerTransaction>[
        ...il.referencePayments(),
        il.itx(
          'rv',
          500,
          il.day(2026, 12, 29),
          type: TxType.reversal,
          reverses: 'p4',
        ),
      ];
      final m = build(
        ReportData(
          transactions: history,
          createdContracts: const <Contract>[],
          cancelledContracts: const <Contract>[],
          interestLoans: <Contract>[il.interestLoan()],
          interestTransactions: history,
        ),
        range: december,
      );
      expect(m.collectionLines, hasLength(4));
      for (final l in m.collectionLines) {
        expect(l.kind, ContractKind.interest);
        expect(l.hasSplit, isTrue);
        final item = m.collectionItems.firstWhere(
          (CollectionItem i) => i.amount == l.amount && i.date == l.date,
        );
        expect(l.interest, item.interest);
        expect(l.principal, item.principal);
      }
      // p1 ₹200 is all interest; the reversal and the reversed p4 carry 0.
      expect(m.collectionLines.first.interest, il.r(200));
      expect(m.collectionLines.first.principal, Money.zero);
      expect(m.collectionLines.last.isReversal, isTrue);
      expect(m.collectionLines.last.interest, Money.zero);
      expect(
        Money.sum(m.collectionLines.map((CollectionLineRow l) => l.interest!)),
        m.summary.interestCollected,
      );
    });
  });

  group('promises (E-4)', () {
    // Promised Nov 10..12 for ₹1,000 on c1 (kept by a Nov 11 payment).
    final kept = promiseDoc(
      'pk',
      contractId: 'c1',
      amount: const Money(1000),
      recordedOn: const CivilDate(2026, 11, 10),
      reasonText: 'back Friday',
    );
    // c2: promised Nov 20..22, nothing paid → broken by Nov 30.
    final broken = promiseDoc(
      'pb',
      contractId: 'c2',
      amount: const Money(800),
      recordedOn: const CivilDate(2026, 11, 20),
      reason: PromiseReason.other,
      reasonText: 'Shop closed',
      loanNo: 2,
    );
    // c3: promised Nov 29..Dec 1 → open on Nov 30.
    final open = promiseDoc(
      'po',
      contractId: 'c3',
      amount: const Money(600),
      recordedOn: const CivilDate(2026, 11, 29),
      loanNo: 3,
    );
    // c4: withdrawn by a doc recorded after the range.
    final withdrawn = promiseDoc(
      'pw',
      contractId: 'c4',
      amount: const Money(500),
      recordedOn: const CivilDate(2026, 11, 29),
      loanNo: 4,
    );
    // Recorded after the range: not listed.
    final later = promiseDoc(
      'pl',
      contractId: 'c1',
      amount: const Money(100),
      recordedOn: const CivilDate(2026, 12, 2),
    );

    ReportData data({
      List<Promise>? promises,
      Map<String, ReportBorrower> who = borrowers,
      List<LedgerTransaction> promiseTxs = const <LedgerTransaction>[],
      List<Contract> created = const <Contract>[],
    }) => ReportData(
      transactions: <LedgerTransaction>[
        cash('k1', 1000, const CivilDate(2026, 11, 11)),
      ],
      createdContracts: created,
      cancelledContracts: const <Contract>[],
      borrowers: who,
      promises:
          promises ??
          <Promise>[
            later,
            withdrawn,
            open,
            broken,
            kept,
            kept, // a duplicate id counts once
            withdrawalOf('pw', 'c4', const CivilDate(2026, 12, 1)),
          ],
      promiseTransactions: promiseTxs,
    );

    test('lists promises recorded in the range, in recorded order', () {
      final m = build(data(), today: nov30);
      expect(m.promises.map((PromiseRow p) => p.promiseId), <String>[
        'pk',
        'pb',
        'po',
        'pw',
      ]);
    });

    test('outcome and window cash from the overlay, as of today', () {
      final m = build(data(), today: nov30);
      final byId = <String, PromiseRow>{
        for (final p in m.promises) p.promiseId: p,
      };
      expect(byId['pk']!.outcome, PromiseOutcome.kept);
      expect(byId['pk']!.collected, const Money(1000));
      expect(byId['pb']!.outcome, PromiseOutcome.broken);
      expect(byId['pb']!.collected, Money.zero);
      expect(byId['po']!.outcome, PromiseOutcome.open);
      expect(byId['pw']!.outcome, PromiseOutcome.withdrawn);
      expect(byId['pw']!.outcomeLabel, 'Withdrawn');
    });

    test('every field of a row', () {
      final p = build(data(), today: nov30).promises[1];
      expect(p.contractId, 'c2');
      expect(p.recordedOn, const CivilDate(2026, 11, 20));
      expect(p.borrowerName, 'Ravi K.');
      expect(p.phoneE164, '+919900011122');
      expect(p.loanNo, 2);
      expect(p.promisedOn, const CivilDate(2026, 11, 22));
      expect(p.amount, const Money(800));
      expect(p.reason, 'Shop closed');
      expect(p.recordedBy, 'Suresh');
      final k = build(data(), today: nov30).promises.first;
      expect(k.reason, 'Not at home · back Friday');
    });

    test('without today the outcome is as of the range\'s last day', () {
      // Nov 30 = range end, so the same as above.
      final m = build(data());
      expect(m.promises[2].outcome, PromiseOutcome.open);
      final later = build(data(), today: const CivilDate(2026, 12, 5));
      expect(later.promises[2].outcome, PromiseOutcome.broken);
    });

    test('window cash reads the loan\'s full history (Q10)', () {
      // c2's Nov 21 payment is not dated in a Q1 row of this report
      // (a narrower range), but Q10 carries it.
      final m = build(
        data(
          promiseTxs: <LedgerTransaction>[
            cash('c2p', 800, const CivilDate(2026, 11, 21), contractId: 'c2'),
          ],
        ),
        range: ReportRange.custom(
          const CivilDate(2026, 11, 20),
          const CivilDate(2026, 11, 20),
        ),
        today: nov30,
      );
      expect(m.promises.single.promiseId, 'pb');
      expect(m.promises.single.outcome, PromiseOutcome.kept);
      expect(m.promises.single.collected, const Money(800));
      // Promise cash never changes the report's own totals.
      expect(m.summary.collected, Money.zero);
    });

    test('name: borrowers map, else the loan, else a transaction, else —', () {
      final m = build(
        data(
          who: const <String, ReportBorrower>{},
          created: <Contract>[contract('c2', loanNo: 2, borrower: 'Loan Name')],
        ),
        today: nov30,
      );
      final names = <String, String>{
        for (final p in m.promises) p.promiseId: p.borrowerName,
      };
      expect(names['pk'], 'Meena S.'); // from the c1 transaction
      expect(names['pb'], 'Loan Name');
      expect(names['po'], '—');
      final pb = m.promises.firstWhere((PromiseRow p) => p.promiseId == 'pb');
      expect(pb.phoneE164, '+919845012890'); // the loan's snapshot
      final po = m.promises.firstWhere((PromiseRow p) => p.promiseId == 'po');
      expect(po.phoneE164, '');
    });

    test('same day: by time recorded, then id', () {
      final a = promiseDoc(
        'b',
        contractId: 'c1',
        amount: const Money(1),
        recordedOn: nov5,
      );
      final b = a.copyWith(id: 'a');
      final early = a.copyWith(
        id: 'z',
        clientRecordedAt: DateTime.utc(2026, 11, 5, 1),
      );
      final m = build(data(promises: <Promise>[a, b, early]), today: nov30);
      expect(m.promises.map((PromiseRow p) => p.promiseId), <String>[
        'z',
        'a',
        'b',
      ]);
    });

    test('a promise doc without date or amount reads safely', () {
      final p = promiseDoc(
        'nd',
        contractId: 'c1',
        amount: const Money(1),
        recordedOn: nov5,
        noDate: true,
      ).copyWith(amount: null);
      final row = build(
        data(promises: <Promise>[p]),
        today: nov30,
      ).promises.single;
      expect(row.promisedOn, nov5);
      expect(row.amount, Money.zero);
      expect(row.outcome, PromiseOutcome.kept);
    });
  });

  group('loan rows (E-2)', () {
    test('loans created carry phone and terms (upfront)', () {
      final c = contract(
        'c1',
        disbursedOn: nov5,
      ).copyWith(guarantor: '  Lakshmi  ');
      final m = build(
        ReportData(
          transactions: <LedgerTransaction>[
            tx('d1', type: TxType.disbursement, amount: 4500000, on: nov5),
          ],
          createdContracts: <Contract>[c],
          cancelledContracts: const <Contract>[],
          borrowers: const <String, ReportBorrower>{
            'b-c1': ReportBorrower(name: 'Meena', phoneE164: '+919000000001'),
          },
        ),
      );
      final row = m.loansCreated.single;
      expect(row.borrowerPhoneE164, '+919000000001');
      final t = row.terms;
      expect(t.contractKind, ContractKind.upfront);
      expect(t.isInterest, isFalse);
      expect(t.isOpenEnded, isFalse);
      expect(t.frequency, Frequency.weekly);
      expect(t.periodCount, 10);
      expect(t.firstDueDate, const CivilDate(2026, 11, 12));
      expect(t.guarantor, 'Lakshmi');
      expect(t.interestRateBps, isNull);
      expect(t.upfrontInterest, const Money(500000));

      final d = m.disbursements.single;
      expect(d.borrowerPhoneE164, '+919000000001');
      expect(d.terms!.firstDueDate, t.firstDueDate);
    });

    test('interest loans show the rate, open-ended, no upfront interest', () {
      final c = il.interestLoan().copyWith(guarantor: '   ');
      final t = LoanTerms.of(c);
      expect(t.isInterest, isTrue);
      expect(t.isOpenEnded, isTrue);
      expect(t.interestRateBps, 200);
      expect(t.upfrontInterest, isNull);
      expect(t.guarantor, isNull);
      final fixed = LoanTerms.of(
        il.interestLoan().copyWith(baseInstallmentCount: 12),
      );
      expect(fixed.isOpenEnded, isFalse);
    });

    test('a disbursement of a loan not read has no terms', () {
      final m = build(
        txOnly(<LedgerTransaction>[
          tx('d1', type: TxType.disbursement, amount: 100, on: nov5),
        ]),
      );
      final d = m.disbursements.single;
      expect(d.terms, isNull);
      expect(d.borrowerPhoneE164, '');
    });

    test('cancelled: reason and who; rollover: loans and amount carried', () {
      final cancelled = contract(
        'cx',
        loanNo: 31,
        status: ContractStatus.cancelled,
        closedAt: noonIst(nov5),
        cancelledByName: 'Kani',
        cancelledReason: 'Duplicate entry',
      );
      final newLoan = contract('cn', loanNo: 40, rolledOverFrom: 'c1');
      final m = build(
        ReportData(
          transactions: <LedgerTransaction>[
            tx(
              's1',
              type: TxType.rolloverSettlement,
              amount: 2000000,
              on: nov6,
              related: 'cn',
            ),
          ],
          createdContracts: <Contract>[newLoan],
          cancelledContracts: <Contract>[cancelled],
        ),
      );
      expect(m.cancelled.single.reason, 'Duplicate entry');
      expect(m.cancelled.single.cancelledBy, 'Kani');
      final r = m.rollovers.single;
      expect(r.oldLoanNo, 1);
      expect(r.newLoanNo, 40);
      expect(r.settled, const Money(2000000));
    });
  });

  group('overdue snapshot (E-3)', () {
    const loanA = OverdueLoan(
      contractId: 'ca',
      borrowerId: 'b-ca',
      borrowerName: 'Meena S.',
      borrowerPhoneE164: '+919845012890',
      loanNo: 24,
      frequency: Frequency.weekly,
      amount: Money(500000),
      daysOverdue: 9,
      oldestDueDate: CivilDate(2026, 11, 21),
      installmentCount: 2,
    );
    const loanB = OverdueLoan(
      contractId: 'cb',
      borrowerId: 'b-cb',
      borrowerName: 'Ravi K.',
      borrowerPhoneE164: '+919900011122',
      loanNo: 25,
      frequency: Frequency.monthly,
      amount: Money(100000),
      daysOverdue: 3,
      oldestDueDate: CivilDate(2026, 11, 27),
      installmentCount: 1,
      isInterest: true,
    );
    PromisedLoan promised(String cid, int heldOverdue) => PromisedLoan(
      contractId: cid,
      borrowerId: 'b-$cid',
      borrowerName: 'P $cid',
      borrowerPhoneE164: '+919811111111',
      loanNo: 50,
      frequency: Frequency.weekly,
      isInterest: false,
      promise: promiseDoc(
        'p-$cid',
        contractId: cid,
        amount: Money(heldOverdue),
        recordedOn: nov30,
        reasonText: 'salary on 2nd',
      ),
      promisedOn: const CivilDate(2026, 12, 2),
      held: Money(heldOverdue),
      heldOverdue: Money(heldOverdue),
      toCollect: Money(heldOverdue),
      heldOverdueRows: 1,
      daysOverdue: 5,
      oldestDueDate: const CivilDate(2026, 11, 25),
    );

    final snapshot = OverdueSnapshot(
      asOf: nov30,
      loans: const <OverdueLoan>[loanA, loanB],
      // cb is partly promised; cc wholly.
      promised: <PromisedLoan>[promised('cb', 20000), promised('cc', 70000)],
    );

    test('rows: name, phone, loan and kind, oldest, days, amount', () {
      final rows = snapshot.rows;
      expect(rows.map((OverdueReportRow r) => r.loanNo), <int>[24, 25]);
      final a = rows.first;
      expect(a.contractId, 'ca');
      expect(a.borrowerName, 'Meena S.');
      expect(a.phoneE164, '+919845012890');
      expect(a.kind, ContractKind.upfront);
      expect(a.oldestDueDate, const CivilDate(2026, 11, 21));
      expect(a.daysOverdue, 9);
      expect(a.amount, const Money(500000));
      expect(a.promisedOn, isNull);
      expect(a.promiseReason, isNull);
      final b = rows.last;
      expect(b.isInterest, isTrue);
      expect(b.kind, ContractKind.interest);
      expect(b.promisedOn, const CivilDate(2026, 12, 2));
      expect(b.promiseReason, 'Not at home · salary on 2nd');
    });

    test('promised dues are separate and not in the total', () {
      expect(snapshot.total, const Money(600000));
      expect(snapshot.promisedTotal, const Money(90000));
      final p = snapshot.promisedRows;
      expect(p.map((OverdueReportRow r) => r.contractId), <String>['cb', 'cc']);
      expect(p.last.amount, const Money(70000));
      expect(p.last.promisedOn, const CivilDate(2026, 12, 2));
      expect(p.last.daysOverdue, 5);
    });

    test('the builder keeps it only with the section on', () {
      final m = build(
        txOnly(const <LedgerTransaction>[]),
        sections: <ReportSection>{ReportSection.overdue},
        overdue: snapshot,
      );
      expect(m.overdue!.promised, hasLength(2));
      const plain = OverdueSnapshot(asOf: nov30, loans: <OverdueLoan>[]);
      expect(plain.promised, isEmpty);
      expect(plain.promisedTotal, Money.zero);
    });

    test('groupOverdueByLoan carries the interest flag', () {
      final loans = groupOverdueByLoan(const <OverdueItem>[
        OverdueItem(
          contractId: 'ci',
          borrowerName: 'R',
          loanNo: 7,
          seq: 1,
          dueDate: CivilDate(2026, 11, 20),
          amount: Money(100),
          daysOverdue: 10,
          isInterest: true,
        ),
      ]);
      expect(loans.single.isInterest, isTrue);
    });
  });

  group('due by day and withMeta', () {
    test('dueByDay keeps only days in the range', () {
      final m = build(
        txOnly(const <LedgerTransaction>[]),
        dueByDay: <CivilDate, Money>{
          nov5: const Money(100),
          const CivilDate(2026, 12, 1): const Money(999),
        },
      );
      expect(m.dueByDay, <CivilDate, Money>{nov5: const Money(100)});
    });

    test('withMeta keeps the new rows', () {
      final m = build(
        ReportData(
          transactions: <LedgerTransaction>[cash('p1', 100, nov5)],
          createdContracts: const <Contract>[],
          cancelledContracts: const <Contract>[],
          promises: <Promise>[
            promiseDoc(
              'p',
              contractId: 'c1',
              amount: const Money(100),
              recordedOn: nov5,
            ),
          ],
        ),
        dueByDay: <CivilDate, Money>{nov5: const Money(100)},
      );
      final n = m.withMeta(testMeta);
      expect(n.collectionLines, same(m.collectionLines));
      expect(n.promises, same(m.promises));
      expect(n.dueByDay, same(m.dueByDay));
    });
  });
}

ReportData txOnly(List<LedgerTransaction> txs) => ReportData(
  transactions: txs,
  createdContracts: const <Contract>[],
  cancelledContracts: const <Contract>[],
);
