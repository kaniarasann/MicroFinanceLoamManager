import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../ledger/interest_fixtures.dart' as ifx;
import '../ledger/ledger_fixtures.dart';
import 'vault_fixtures.dart';

final CivilDate _start = d(2026, 4, 1);
const FinancialYear _fy26 = FinancialYear(2026);
const FinancialYear _fy27 = FinancialYear(2027);

/// The G-4 loan: ₹1,10,000 receivable, ₹1,00,000 paid out on 1 Apr 2026,
/// ₹60,000 due 1 Oct 2026 and ₹50,000 due on [secondDue].
Contract _g4Loan({
  String id = 'c1',
  ContractStatus status = ContractStatus.active,
  CivilDate? disbursedOn,
}) => makeContract(
  id: id,
  loanNo: 7,
  borrowerName: 'Anita Sharma',
  sanctioned: rs(110000),
  installment: rs(60000),
  frequency: Frequency.monthly,
  weekday: null,
  monthDay: 1,
  firstDue: d(2026, 10, 1),
  disbursedOn: disbursedOn ?? _start,
  status: status,
  netDisbursed: rs(100000),
);

List<Installment> _g4Schedule(Contract c, CivilDate secondDue) => <Installment>[
  installment(c, 1, d(2026, 10, 1), rs(60000)),
  installment(c, 2, secondDue, rs(50000)),
];

List<LedgerTransaction> _g4Txs({String cid = 'c1'}) => <LedgerTransaction>[
  tx(cid, rs(100000), _start, type: TxType.disbursement, id: '$cid-disb'),
  tx(cid, rs(60000), d(2026, 10, 1), id: '$cid-pay'),
];

VaultLender _lender({
  String id = 'l1',
  String name = 'Ramesh Capital',
  int rateBps = 100,
  Money openingPrincipal = Money.zero,
}) => VaultLender(
  id: id,
  name: name,
  nameLower: name.toLowerCase(),
  interestType: LenderInterestType.monthlyOnOutstanding,
  dueDay: 1,
  rates: <LenderRate>[LenderRate(from: _start, rateBps: rateBps)],
  openingPrincipal: openingPrincipal,
  activityId: 'act-$id',
  recordedBy: 'uid-owner',
  recordedByName: 'Kani',
  clientRecordedAt: vt0,
  deviceId: 'dev',
);

VaultEntry _lenderEntry(
  VaultEntryType type,
  int rupees,
  CivilDate on, {
  String lenderId = 'l1',
  String? id,
}) => entry(type, rs(rupees), on, id: id, accountId: hdfc, lenderId: lenderId);

Promise _promise(
  String id,
  CivilDate recordedOn,
  CivilDate promisedOn,
  int rupees,
) => Promise(
  id: id,
  type: PromiseType.promise,
  contractId: 'c1',
  borrowerId: 'b-c1',
  loanNo: 7,
  promisedOn: promisedOn,
  amount: rs(rupees),
  reasonCode: PromiseReason.paymentDelayed,
  recordedOnDate: recordedOn,
  activityId: 'a-$id',
  recordedBy: 'uid-col',
  recordedByName: 'Suresh',
  clientRecordedAt: DateTime.utc(
    recordedOn.year,
    recordedOn.month,
    recordedOn.day,
    6,
  ),
);

XirrInputs _run({
  FinancialYear fy = _fy26,
  CivilDate? today,
  List<Contract> contracts = const <Contract>[],
  List<Installment> installments = const <Installment>[],
  List<LedgerTransaction> txs = const <LedgerTransaction>[],
  List<ContractEvent> events = const <ContractEvent>[],
  List<Promise> promises = const <Promise>[],
  List<VaultLender> lenders = const <VaultLender>[],
  List<VaultEntry> entries = const <VaultEntry>[],
}) {
  final flows = vaultFlows(
    settings: vaultSettings(_start),
    accounts: <VaultAccount>[vaultAccount('cash'), vaultAccount(hdfc)],
    entries: entries,
    loanTxs: txs,
    contractsById: <String, Contract>{for (final c in contracts) c.id: c},
    defaultBankId: hdfc,
  );
  return vaultXirrFlows(
    fy: fy,
    startOn: _start,
    today: today ?? d(2027, 3, 31),
    flows: flows,
    contracts: contracts,
    installments: installments,
    loanTxs: txs,
    events: events,
    promises: promises,
    lenders: lenders,
    entries: entries,
  );
}

double _pct(XirrResult r) => r.rate! * 100;

List<(CivilDate, int)> _flows(List<DatedFlow> f) => <(CivilDate, int)>[
  for (final x in f) (x.date, x.amount.paise ~/ 100),
];

void main() {
  final c = _g4Loan();

  group('G-4 worked example (FY 2026-27, as at 31 Mar 2027)', () {
    final g4Lender = _lender();
    final g4LenderEntries = <VaultEntry>[
      _lenderEntry(VaultEntryType.lenderReceived, 50000, _start),
      _lenderEntry(VaultEntryType.lenderPrincipalRepaid, 50000, d(2026, 10, 1)),
      _lenderEntry(VaultEntryType.lenderInterestPaid, 3000, d(2026, 10, 1)),
    ];

    test('lending: −1,00,000 / +60,000 / +50,000 open is 14.1%', () {
      final inputs = _run(
        contracts: <Contract>[c],
        installments: _g4Schedule(c, d(2027, 4, 1)),
        txs: _g4Txs(),
      );
      expect(_flows(inputs.lending), <(CivilDate, int)>[
        (_start, -100000),
        (d(2026, 10, 1), 60000),
        (d(2027, 3, 31), 50000),
      ]);
      expect(inputs.excludedOverdueLoans, isEmpty);
      final close = inputs.explainerRows.last;
      expect(close.kind, XirrFlowKind.loanClosingValue);
      expect(close.loanNo, 7);
      expect(close.borrowerName, 'Anita Sharma');
      expect(close.contractId, 'c1');
      final result = vaultXirr(inputs);
      expect(_pct(result.lending), closeTo(14.1, 0.1));
      // No lender: net of funding is the lending view.
      expect(_pct(result.netOfFunding), closeTo(14.1, 0.1));
    });

    test('net of funding: −50,000 / +7,000 / +50,000 is 15.1%', () {
      final inputs = _run(
        contracts: <Contract>[c],
        installments: _g4Schedule(c, d(2027, 4, 1)),
        txs: _g4Txs(),
        lenders: <VaultLender>[g4Lender],
        entries: g4LenderEntries,
      );
      final result = vaultXirr(inputs);
      expect(_pct(result.lending), closeTo(14.1, 0.1));
      expect(_pct(result.netOfFunding), closeTo(15.1, 0.1));
      // Summed per date, the flows are −50,000 / +7,000 / +50,000.
      final summed = <CivilDate, int>{};
      for (final (on, rupees) in _flows(inputs.netOfFunding)) {
        summed[on] = (summed[on] ?? 0) + rupees;
      }
      expect(summed, <CivilDate, int>{
        _start: -50000,
        d(2026, 10, 1): 7000,
        d(2027, 3, 31): 50000,
      });
      // Repaid in full with the interest paid: no lender closing balance.
      expect(
        inputs.explainerRows.where(
          (XirrExplainerRow r) => r.kind == XirrFlowKind.lenderClosingBalance,
        ),
        isEmpty,
      );
      final received = inputs.explainerRows.firstWhere(
        (XirrExplainerRow r) => r.kind == XirrFlowKind.lenderReceived,
      );
      expect(received.lenderId, 'l1');
      expect(received.lenderName, 'Ramesh Capital');
      expect(received.kind.isLending, isFalse);
    });

    test('the loan 90+ days overdue is valued at ₹0: −63.9%', () {
      // ₹50,000 due 1 Dec 2026: 120 days overdue on 31 Mar 2027.
      final inputs = _run(
        contracts: <Contract>[c],
        installments: _g4Schedule(c, d(2026, 12, 1)),
        txs: _g4Txs(),
      );
      expect(_flows(inputs.lending), <(CivilDate, int)>[
        (_start, -100000),
        (d(2026, 10, 1), 60000),
      ]);
      final ex = inputs.excludedOverdueLoans.single;
      expect(ex.contractId, 'c1');
      expect(ex.loanNo, 7);
      expect(ex.borrowerName, 'Anita Sharma');
      expect(ex.edge, XirrEdge.end);
      expect(ex.on, d(2027, 3, 31));
      expect(ex.daysOverdue, 120);
      expect(ex.outstanding, rs(50000));
      expect(_pct(vaultXirr(inputs).lending), closeTo(-63.9, 0.1));
    });
  });

  group('90-day boundary and promises', () {
    test('89 days overdue still counts; 90 days is excluded', () {
      // Due 1 Jan 2027 → 89 days on 31 Mar 2027.
      final at89 = _run(
        contracts: <Contract>[c],
        installments: _g4Schedule(c, d(2027, 1, 1)),
        txs: _g4Txs(),
      );
      expect(at89.excludedOverdueLoans, isEmpty);
      expect(at89.explainerRows.last.signed, rs(50000));
      // Due 31 Dec 2026 → 90 days.
      final at90 = _run(
        contracts: <Contract>[c],
        installments: _g4Schedule(c, d(2026, 12, 31)),
        txs: _g4Txs(),
      );
      expect(at90.excludedOverdueLoans.single.daysOverdue, 90);
    });

    test('an open promise covering the overdue keeps the loan valued', () {
      final inputs = _run(
        contracts: <Contract>[c],
        installments: _g4Schedule(c, d(2026, 12, 1)),
        txs: _g4Txs(),
        promises: <Promise>[
          _promise('p1', d(2027, 3, 28), d(2027, 4, 3), 50000),
          // Recorded after the window: ignored.
          _promise('p2', d(2027, 4, 2), d(2027, 4, 8), 50000),
        ],
      );
      expect(inputs.excludedOverdueLoans, isEmpty);
      expect(inputs.explainerRows.last.kind, XirrFlowKind.loanClosingValue);
    });

    test('a promise recorded after the window end does not count', () {
      final inputs = _run(
        contracts: <Contract>[c],
        installments: _g4Schedule(c, d(2026, 12, 1)),
        txs: _g4Txs(),
        promises: <Promise>[
          _promise('p2', d(2027, 4, 2), d(2027, 4, 8), 50000),
        ],
      );
      expect(inputs.excludedOverdueLoans, hasLength(1));
    });
  });

  group('window edges', () {
    test('a fully repaid loan has no closing value', () {
      final inputs = _run(
        contracts: <Contract>[c],
        installments: _g4Schedule(c, d(2027, 1, 1)),
        txs: <LedgerTransaction>[
          ..._g4Txs(),
          tx('c1', rs(50000), d(2027, 1, 1), id: 'c1-pay2'),
        ],
      );
      expect(
        inputs.explainerRows.map((XirrExplainerRow r) => r.kind),
        <XirrFlowKind>[
          XirrFlowKind.loanDisbursement,
          XirrFlowKind.loanCollection,
          XirrFlowKind.loanCollection,
        ],
      );
    });

    test('a loan open at the window start enters at − its outstanding', () {
      // FY 2027-28 as at 30 Jun 2027: the loan (₹50,000 left, due 1 Apr
      // 2027) is open on 31 Mar 2027 and repaid on 1 May 2027.
      final inputs = _run(
        fy: _fy27,
        today: d(2027, 6, 30),
        contracts: <Contract>[c],
        installments: _g4Schedule(c, d(2027, 4, 1)),
        txs: <LedgerTransaction>[
          ..._g4Txs(),
          tx('c1', rs(50000), d(2027, 5, 1), id: 'c1-pay2'),
        ],
      );
      expect(inputs.window, DateWindow(d(2027, 4, 1), d(2027, 6, 30)));
      final open = inputs.explainerRows.first;
      expect(open.kind, XirrFlowKind.loanOpeningValue);
      expect(open.date, d(2027, 4, 1));
      expect(open.signed, -rs(50000));
      expect(open.sourceId, 'c1');
      expect(_flows(inputs.lending), <(CivilDate, int)>[
        (d(2027, 4, 1), -50000),
        (d(2027, 5, 1), 50000),
      ]);
      expect(vaultXirr(inputs).lending.rate!, closeTo(0, 1e-9));
    });

    test('a loan 90+ days overdue at the window start is valued at ₹0', () {
      // Due 1 Dec 2026, unpaid: 120 days overdue on 31 Mar 2027.
      final inputs = _run(
        fy: _fy27,
        today: d(2027, 6, 30),
        contracts: <Contract>[c],
        installments: _g4Schedule(c, d(2026, 12, 1)),
        txs: <LedgerTransaction>[
          ..._g4Txs(),
          tx('c1', rs(20000), d(2027, 5, 1), id: 'c1-pay2'),
        ],
      );
      final edges = inputs.excludedOverdueLoans
          .map((ExcludedOverdueLoan e) => (e.edge, e.on, e.outstanding))
          .toList();
      expect(edges, <(XirrEdge, CivilDate, Money)>[
        (XirrEdge.start, d(2027, 3, 31), rs(50000)),
        (XirrEdge.end, d(2027, 6, 30), rs(30000)),
      ]);
      // Only the recovery is left: no outflow.
      expect(vaultXirr(inputs).lending.status, XirrStatus.notEnoughData);
    });

    test('a loan disbursed before the Vault start is valued at the start', () {
      final old = _g4Loan(id: 'c2', disbursedOn: d(2026, 3, 1));
      final inputs = _run(
        contracts: <Contract>[old],
        installments: _g4Schedule(old, d(2027, 4, 1)),
        txs: <LedgerTransaction>[
          // Paid out before the start: not a counting flow.
          tx(
            'c2',
            rs(100000),
            d(2026, 3, 1),
            type: TxType.disbursement,
            id: 'c2-disb',
          ),
          tx('c2', rs(60000), d(2026, 10, 1), id: 'c2-pay'),
        ],
      );
      expect(_flows(inputs.lending), <(CivilDate, int)>[
        (_start, -110000),
        (d(2026, 10, 1), 60000),
        (d(2027, 3, 31), 50000),
      ]);
    });

    test(
      'cancelled loans and loans disbursed after the window are skipped',
      () {
        final cancelled = _g4Loan(id: 'c3', status: ContractStatus.cancelled);
        final later = _g4Loan(id: 'c4', disbursedOn: d(2027, 4, 2));
        final inputs = _run(
          contracts: <Contract>[cancelled, later],
          txs: <LedgerTransaction>[
            ..._g4Txs(cid: 'c3'),
            tx(
              'c4',
              rs(100000),
              d(2027, 4, 2),
              type: TxType.disbursement,
              id: 'c4-disb',
            ),
          ],
        );
        expect(inputs.explainerRows, isEmpty);
        expect(inputs.lending, isEmpty);
      },
    );

    test('a loan with no docs loaded is valued at its receivable', () {
      // No txs, installments, events or promises for it in the load.
      final bare = _g4Loan(id: 'c5', disbursedOn: d(2026, 3, 1));
      final inputs = _run(contracts: <Contract>[bare]);
      expect(_flows(inputs.lending), <(CivilDate, int)>[
        (_start, -110000),
        (d(2027, 3, 31), 110000),
      ]);
    });

    test('an empty window has no flows and not enough data', () {
      final inputs = _run(
        fy: const FinancialYear(2025),
        contracts: <Contract>[c],
        txs: _g4Txs(),
        lenders: <VaultLender>[_lender(openingPrincipal: rs(1000))],
      );
      expect(inputs.window.isEmpty, isTrue);
      expect(inputs.explainerRows, isEmpty);
      expect(inputs.excludedOverdueLoans, isEmpty);
      final r = vaultXirr(inputs);
      expect(r.lending.status, XirrStatus.notEnoughData);
      expect(r.netOfFunding.status, XirrStatus.notEnoughData);
      expect(r.inputs, same(inputs));
    });
  });

  group('interest loans', () {
    test('valued at the replayed principal outstanding', () {
      // ₹10,000 at 2% a week, disbursed 30 Mar 2027, first due 5 Apr.
      final loan = ifx.interestLoan(
        disbursedOn: d(2027, 3, 30),
        firstDue: d(2027, 4, 5),
      );
      final inputs = _run(
        contracts: <Contract>[loan],
        txs: <LedgerTransaction>[
          ifx.itx('i-disb', 10000, d(2027, 3, 30), type: TxType.disbursement),
        ],
        events: <ContractEvent>[
          // A rate change (no period) is kept; a period action on a period
          // due after the valuation date is not.
          ifx.iev(
            'ev1',
            ContractEventType.rateChange,
            ifx.noonIst(d(2027, 3, 30)),
            from: d(2027, 4, 12),
            before: 200,
            after: 300,
          ),
          ifx.iev(
            'ev2',
            ContractEventType.interestCapitalise,
            ifx.noonIst(d(2027, 3, 31)),
            period: d(2027, 4, 5),
          ),
        ],
      );
      expect(_flows(inputs.lending), <(CivilDate, int)>[
        (d(2027, 3, 30), -10000),
        (d(2027, 3, 31), 10000),
      ]);
    });

    test('a 90+ days overdue interest loan is excluded', () {
      // Disbursed 30 Nov 2026, weekly from 7 Dec, nothing paid.
      final loan = ifx.interestLoan();
      final inputs = _run(
        contracts: <Contract>[loan],
        txs: <LedgerTransaction>[
          ifx.itx('i-disb', 10000, d(2026, 11, 30), type: TxType.disbursement),
        ],
      );
      final ex = inputs.excludedOverdueLoans.single;
      expect(ex.outstanding, rs(10000));
      expect(ex.daysOverdue, d(2026, 12, 7).daysBetween(d(2027, 3, 31)));
      expect(inputs.lending.single.amount, -rs(10000));
    });
  });

  group('lenders (net of funding)', () {
    test('opening principal enters on the Vault start; dues at the end', () {
      // ₹1,00,000 opening at 2% a month, nothing paid all year.
      final inputs = _run(
        lenders: <VaultLender>[
          _lender(rateBps: 200, openingPrincipal: rs(100000)),
        ],
      );
      expect(inputs.lending, isEmpty);
      expect(_flows(inputs.netOfFunding), <(CivilDate, int)>[
        (_start, 100000),
        // 11 periods due (1 May … 1 Mar) at ₹2,000.
        (d(2027, 3, 31), -122000),
      ]);
      // Post-run F-1: lender money alone would solve to the lender's own
      // rate (~26.8%) and read as a return. With no lending result, the
      // net view has not enough data either.
      final solved = vaultXirr(inputs);
      expect(solved.lending.status, XirrStatus.notEnoughData);
      expect(solved.netOfFunding.status, XirrStatus.notEnoughData);
      final rows = inputs.explainerRows;
      expect(rows.first.kind, XirrFlowKind.lenderOpeningBalance);
      expect(rows.first.lenderName, 'Ramesh Capital');
      expect(rows.last.kind, XirrFlowKind.lenderClosingBalance);
      expect(rows.last.sourceId, 'l1');
    });

    test(
      'mid-book window: principal + interest due the day before the start',
      () {
        final l = _lender(rateBps: 200, openingPrincipal: rs(100000));
        final paid = _lenderEntry(
          VaultEntryType.lenderInterestPaid,
          22000,
          d(2027, 4, 10),
          id: 'int-1',
        );
        final inputs = _run(
          fy: _fy27,
          today: d(2027, 6, 30),
          lenders: <VaultLender>[l],
          entries: <VaultEntry>[paid],
        );
        expect(_flows(inputs.netOfFunding), <(CivilDate, int)>[
          (d(2027, 4, 1), 122000),
          (d(2027, 4, 10), -22000),
          // 14 periods due (May 2026 … Jun 2027) = ₹28,000, ₹22,000 paid.
          (d(2027, 6, 30), -106000),
        ]);
      },
    );

    test('a lender reversal in the window offsets an earlier receipt', () {
      // ₹30,000 received in FY 2026-27, reversed on 5 Apr 2027.
      final received = _lenderEntry(
        VaultEntryType.lenderReceived,
        30000,
        d(2027, 3, 1),
        id: 'rcv-1',
      );
      final inputs = _run(
        fy: _fy27,
        today: d(2027, 6, 30),
        lenders: <VaultLender>[_lender(rateBps: 0)],
        entries: <VaultEntry>[received, reversalOf(received, d(2027, 4, 5))],
      );
      // The start still owes the ₹30,000 (the reversal is later); the end
      // no longer does.
      final rows = inputs.explainerRows;
      expect(
        rows.map((XirrExplainerRow r) => (r.kind, r.signed.paise ~/ 100)),
        <(XirrFlowKind, int)>[
          (XirrFlowKind.lenderOpeningBalance, 30000),
          (XirrFlowKind.lenderReversal, -30000),
        ],
      );
      expect(rows.last.lenderId, 'l1');
      expect(rows.last.sourceId, reversalIdFor('rcv-1'));
    });

    test('a lender entry for an unknown lender has no name', () {
      final inputs = _run(
        entries: <VaultEntry>[
          _lenderEntry(
            VaultEntryType.lenderReceived,
            1000,
            d(2026, 5, 1),
            lenderId: 'gone',
          ),
        ],
      );
      final row = inputs.explainerRows.single;
      expect(row.lenderId, 'gone');
      expect(row.lenderName, isNull);
    });
  });

  group('excluded from both views', () {
    test('capital, withdrawals, expenses, transfers and non-lender '
        'reversals never count', () {
      final expense = entry(VaultEntryType.expense, rs(500), d(2026, 6, 1));
      final inputs = _run(
        contracts: <Contract>[c],
        installments: _g4Schedule(c, d(2027, 4, 1)),
        txs: <LedgerTransaction>[
          ..._g4Txs(),
          tx('c1', rs(1000), d(2026, 11, 1), id: 'c1-pay3'),
          tx(
            'c1',
            rs(1000),
            d(2026, 11, 2),
            type: TxType.reversal,
            id: 'c1-rev3',
            reversesTxId: 'c1-pay3',
          ),
        ],
        entries: <VaultEntry>[
          entry(VaultEntryType.openingCapital, rs(200000), _start),
          entry(VaultEntryType.capitalAdded, rs(10000), d(2026, 5, 1)),
          entry(VaultEntryType.withdrawal, rs(2000), d(2026, 5, 2)),
          expense,
          reversalOf(expense, d(2026, 6, 2)),
          entry(
            VaultEntryType.transfer,
            rs(3000),
            d(2026, 7, 1),
            toAccountId: hdfc,
          ),
        ],
      );
      expect(
        inputs.explainerRows.map((XirrExplainerRow r) => r.kind),
        <XirrFlowKind>[
          XirrFlowKind.loanDisbursement,
          XirrFlowKind.loanCollection,
          XirrFlowKind.loanCollection,
          XirrFlowKind.loanReversal,
          XirrFlowKind.loanClosingValue,
        ],
      );
      expect(inputs.netOfFunding, inputs.lending);
      expect(_pct(vaultXirr(inputs).lending), closeTo(14.1, 0.1));
    });
  });

  test('isLending splits the kinds', () {
    expect(
      XirrFlowKind.values.where((XirrFlowKind k) => k.isLending),
      <XirrFlowKind>[
        XirrFlowKind.loanDisbursement,
        XirrFlowKind.loanCollection,
        XirrFlowKind.loanReversal,
        XirrFlowKind.loanOpeningValue,
        XirrFlowKind.loanClosingValue,
      ],
    );
  });
}
