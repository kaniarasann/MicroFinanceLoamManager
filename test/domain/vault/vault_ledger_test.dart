import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/vault_ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../ledger/ledger_fixtures.dart';
import 'vault_fixtures.dart';

const List<String> _ids = <String>['cash', hdfc];

List<VaultFlow> _flows({
  required CivilDate start,
  List<VaultEntry> entries = const <VaultEntry>[],
  List<LedgerTransaction> txs = const <LedgerTransaction>[],
  List<Contract> contracts = const <Contract>[],
  String? defaultBank = hdfc,
  List<String> accounts = _ids,
}) => vaultFlows(
  settings: vaultSettings(start),
  accounts: <VaultAccount>[for (final id in accounts) vaultAccount(id)],
  entries: entries,
  loanTxs: txs,
  contractsById: <String, Contract>{for (final c in contracts) c.id: c},
  defaultBankId: defaultBank,
);

VaultBalances _bal(List<VaultFlow> flows, CivilDate asOf) =>
    balancesAsOf(flows, _ids, asOf);

/// Opening 1 Apr 2026: Cash ₹5,00,000 + HDFC ₹20,00,000.
List<VaultEntry> _opening(CivilDate on) => <VaultEntry>[
  entry(VaultEntryType.openingCapital, rs(500000), on, id: 'open-cash'),
  entry(
    VaultEntryType.openingCapital,
    rs(2000000),
    on,
    id: 'open-hdfc',
    accountId: hdfc,
  ),
];

final Contract _loan = makeContract(
  id: 'c1',
  sanctioned: rs(110000),
  installment: rs(11000),
  netDisbursed: rs(100000),
  disbursedOn: d(2026, 4, 1),
  firstDue: d(2026, 5, 1),
);

/// F-2: ₹1,00,000 paid out from Cash (unstamped → Cash), then 10 × ₹11,000
/// collected: 6 in cash, 4 by UPI (unstamped → the default bank).
List<LedgerTransaction> _f2Txs() => <LedgerTransaction>[
  tx('c1', rs(100000), d(2026, 4, 1), type: TxType.disbursement, id: 'disb'),
  for (var i = 0; i < 6; i++)
    tx(
      'c1',
      rs(11000),
      d(2026, 5, 1).addMonthsClamped(i),
      id: 'p$i',
      mode: PaymentMode.cash,
    ),
  for (var i = 6; i < 10; i++)
    tx('c1', rs(11000), d(2026, 5, 1).addMonthsClamped(i), id: 'p$i'),
];

void main() {
  final start = d(2026, 4, 1);

  group('worked examples', () {
    test('F-2: opening, a loan from Cash, and 10 collections', () {
      final opening = _flows(start: start, entries: _opening(start));
      expect(_bal(opening, start).total, rs(2500000));

      final afterLoan = _flows(
        start: start,
        entries: _opening(start),
        txs: _f2Txs().take(1).toList(),
        contracts: <Contract>[_loan],
      );
      expect(_bal(afterLoan, start).of('cash'), rs(400000));
      expect(_bal(afterLoan, start).total, rs(2400000));

      final flows = _flows(
        start: start,
        entries: _opening(start),
        txs: _f2Txs(),
        contracts: <Contract>[_loan],
      );
      final b = _bal(flows, d(2027, 3, 31));
      expect(b.of('cash'), rs(466000));
      expect(b.of(hdfc), rs(2044000));
      expect(b.total, rs(2510000));
    });

    test('B-2: a transfer moves money between accounts, never the total', () {
      final transfer = entry(
        VaultEntryType.transfer,
        rs(200000),
        d(2027, 3, 1),
        toAccountId: hdfc,
      );
      final flows = _flows(
        start: start,
        entries: <VaultEntry>[..._opening(start), transfer],
        txs: _f2Txs(),
        contracts: <Contract>[_loan],
      );
      final b = _bal(flows, d(2027, 3, 31));
      expect(b.of('cash'), rs(266000));
      expect(b.of(hdfc), rs(2244000));
      expect(b.total, rs(2510000));
      final legs = flows.where((VaultFlow f) => f.sourceId == transfer.id);
      expect(legs.map((VaultFlow f) => f.kind).toSet(), <VaultFlowKind>{
        VaultFlowKind.transfer,
      });
      expect(legs.map((VaultFlow f) => f.isInflow), <bool>[false, true]);

      final summary = vaultYear(
        flows,
        const FinancialYear(2026),
        start,
        d(2027, 4, 5),
      );
      expect(
        summary.byAccount['cash']!.outByKind[VaultFlowKind.transfer],
        rs(200000),
      );
      expect(
        summary.byAccount[hdfc]!.inByKind[VaultFlowKind.transfer],
        rs(200000),
      );
      expect(summary.total.inByKind[VaultFlowKind.transfer], rs(200000));
      expect(summary.total.outByKind[VaultFlowKind.transfer], rs(200000));
    });

    test(
      'C-3: a reversed ₹3,000 Fuel expense returns Cash; both rows marked',
      () {
        final fuel = entry(
          VaultEntryType.expense,
          rs(3000),
          d(2026, 6, 1),
          categoryId: 'fuel',
        );
        final before = _bal(
          _flows(start: start, entries: _opening(start)),
          d(2026, 6, 30),
        );
        final rev = reversalOf(fuel, d(2026, 6, 3));
        final flows = _flows(
          start: start,
          entries: <VaultEntry>[..._opening(start), fuel, rev],
        );
        expect(_bal(flows, d(2026, 6, 2)).of('cash'), rs(497000));
        expect(_bal(flows, d(2026, 6, 30)).of('cash'), before.of('cash'));

        final original = flows.singleWhere(
          (VaultFlow f) => f.sourceId == fuel.id,
        );
        expect(original.reversedBy, rev.id);
        expect(original.kind, VaultFlowKind.expense);
        final reversal = flows.singleWhere(
          (VaultFlow f) => f.sourceId == rev.id,
        );
        expect(reversal.reverses, fuel.id);
        expect(reversal.kind, VaultFlowKind.vaultReversal);
        expect(reversal.signed, rs(3000));
        expect(reversal.date, d(2026, 6, 3));
        expect(reversal.entry, rev);
      },
    );

    test('C-3: reversing a transfer reverses both legs', () {
      final t = entry(
        VaultEntryType.transfer,
        rs(50000),
        d(2026, 7, 1),
        toAccountId: hdfc,
      );
      final rev = reversalOf(t, d(2026, 7, 2));
      final flows = _flows(
        start: start,
        entries: <VaultEntry>[..._opening(start), t, rev],
      );
      final legs = flows.where((VaultFlow f) => f.sourceId == rev.id).toList();
      expect(legs, hasLength(2));
      expect(_bal(flows, d(2026, 7, 2)).of('cash'), rs(500000));
      expect(_bal(flows, d(2026, 7, 2)).of(hdfc), rs(2000000));
      expect(_bal(flows, d(2026, 7, 1)).of(hdfc), rs(2050000));
    });

    test('C-4: a reversal across the year boundary never restates the closed '
        'year', () {
      final fuel = entry(VaultEntryType.expense, rs(3000), d(2027, 3, 30));
      final rev = reversalOf(fuel, d(2027, 4, 2));
      final flows = _flows(
        start: start,
        entries: <VaultEntry>[..._opening(start), fuel, rev],
      );
      final today = d(2027, 6, 1);
      final y26 = vaultYear(flows, const FinancialYear(2026), start, today);
      final y27 = vaultYear(
        flows,
        const FinancialYear(2026).next,
        start,
        today,
      );
      expect(y26.byAccount['cash']!.closing, rs(497000));
      expect(y26.byAccount['cash']!.outByKind[VaultFlowKind.expense], rs(3000));
      expect(
        y26.byAccount['cash']!.inByKind.containsKey(
          VaultFlowKind.vaultReversal,
        ),
        isFalse,
      );
      expect(y27.byAccount['cash']!.opening, rs(497000));
      expect(
        y27.byAccount['cash']!.inByKind[VaultFlowKind.vaultReversal],
        rs(3000),
      );
      expect(y27.byAccount['cash']!.closing, rs(500000));
    });

    test('E-4: non-cash loan records never count; a cancelled loan leaves '
        'cash unchanged; a rollover counts only its net-cash payout', () {
      final cancelled = makeContract(
        id: 'cx',
        status: ContractStatus.cancelled,
      );
      final rolled = makeContract(id: 'old', status: ContractStatus.rolledOver);
      final renewed = makeContract(id: 'new');
      final closed = makeContract(id: 'shut', status: ContractStatus.closed);
      final txs = <LedgerTransaction>[
        // Cancelled loan: its payout does not count.
        tx('cx', rs(100000), d(2026, 5, 1), type: TxType.disbursement),
        // Never cash.
        tx('c1', rs(5000), d(2026, 5, 2), type: TxType.waiver),
        tx('c1', Money.zero, d(2026, 5, 3), type: TxType.reschedule),
        tx('old', rs(40000), d(2026, 5, 4), type: TxType.rolloverSettlement),
        // Rollover: only the new loan's net cash payout counts.
        tx('new', rs(60000), d(2026, 5, 4), type: TxType.disbursement),
        // A closed loan's txs carry contractActive false but still count.
        tx(
          'shut',
          rs(11000),
          d(2026, 5, 5),
          mode: PaymentMode.cash,
        ).copyWith(contractActive: false),
      ];
      final flows = _flows(
        start: start,
        entries: _opening(start),
        txs: txs,
        contracts: <Contract>[_loan, cancelled, rolled, renewed, closed],
      );
      final b = _bal(flows, d(2026, 6, 1));
      expect(b.total, rs(2500000 - 60000 + 11000));
      expect(
        flows.where((VaultFlow f) => f.tx != null).map((VaultFlow f) => f.kind),
        <VaultFlowKind>[
          VaultFlowKind.loanDisbursement,
          VaultFlowKind.loanCollection,
        ],
      );

      // The plain E-4 example: ₹25,00,000, then a ₹1,00,000 loan cancelled.
      final onlyCancelled = _flows(
        start: start,
        entries: _opening(start),
        txs: txs.take(1).toList(),
        contracts: <Contract>[cancelled],
      );
      expect(_bal(onlyCancelled, d(2026, 6, 1)).total, rs(2500000));
    });

    test('F-3: reversing a ₹11,000 cash collection reduces Cash on the '
        'reversal date', () {
      final txs = <LedgerTransaction>[
        ..._f2Txs(),
        tx(
          'c1',
          rs(11000),
          d(2027, 3, 15),
          type: TxType.reversal,
          reversesTxId: 'p0',
          mode: PaymentMode.cash,
          id: 'rev-p0',
        ),
      ];
      final flows = _flows(
        start: start,
        entries: _opening(start),
        txs: txs,
        contracts: <Contract>[_loan],
      );
      expect(_bal(flows, d(2027, 3, 14)).total, rs(2510000));
      final b = _bal(flows, d(2027, 3, 31));
      expect(b.total, rs(2499000));
      expect(b.of('cash'), rs(455000));
      final rev = flows.singleWhere((VaultFlow f) => f.sourceId == 'rev-p0');
      expect(rev.kind, VaultFlowKind.loanReversal);
      expect(rev.reverses, 'p0');
      expect(rev.date, d(2027, 3, 15));
      expect(
        flows.singleWhere((VaultFlow f) => f.sourceId == 'p0').reversedBy,
        'rev-p0',
      );
    });

    test(
      'F-3: a reversal of a payment dated before the start has no effect',
      () {
        final s = d(2026, 9, 15);
        final flows = _flows(
          start: s,
          entries: _opening(s),
          txs: <LedgerTransaction>[
            tx(
              'c1',
              rs(11000),
              d(2026, 9, 1),
              id: 'early',
              mode: PaymentMode.cash,
            ),
            tx(
              'c1',
              rs(11000),
              d(2026, 9, 20),
              type: TxType.reversal,
              reversesTxId: 'early',
              mode: PaymentMode.cash,
            ),
          ],
          contracts: <Contract>[_loan],
        );
        expect(flows.where((VaultFlow f) => f.tx != null), isEmpty);
        expect(_bal(flows, d(2026, 12, 1)).total, rs(2500000));
      },
    );

    test('F-4: money dated before the start is excluded; on the start it '
        'counts', () {
      final s = d(2026, 9, 15);
      final onboarded = makeContract(id: 'ob', disbursedOn: d(2026, 1, 1));
      final txs = <LedgerTransaction>[
        // Loan disbursed before the start.
        tx('c1', rs(100000), d(2026, 8, 1), type: TxType.disbursement),
        tx('c1', rs(11000), d(2026, 9, 14), mode: PaymentMode.cash),
        tx('c1', rs(11000), d(2026, 9, 15), mode: PaymentMode.cash),
        tx('c1', rs(11000), d(2026, 10, 15), mode: PaymentMode.cash),
        // Onboarding history: the opening-balance payment is before the start.
        tx(
          'ob',
          rs(50000),
          d(2026, 1, 1),
          type: TxType.disbursement,
        ).copyWith(origin: TxOrigin.onboarding),
        tx(
          'ob',
          rs(20000),
          d(2026, 6, 1),
          mode: PaymentMode.cash,
        ).copyWith(origin: TxOrigin.onboarding, openingBalance: true),
      ];
      final flows = _flows(
        start: s,
        entries: <VaultEntry>[
          ..._opening(s),
          // A cached entry dated before the start (another device) is ignored.
          entry(VaultEntryType.expense, rs(500), d(2026, 9, 1)),
        ],
        txs: txs,
        contracts: <Contract>[_loan, onboarded],
      );
      expect(_bal(flows, d(2026, 9, 14)).total, Money.zero);
      expect(_bal(flows, d(2026, 9, 15)).of('cash'), rs(511000));
      expect(_bal(flows, d(2026, 12, 1)).of('cash'), rs(522000));
    });

    test('F-5: mid-year start: the FY window starts on the start and opens '
        'with the set-up amounts', () {
      final s = d(2026, 9, 15);
      final today = d(2026, 12, 17);
      expect(FinancialYear.yearsBetween(s, today), <FinancialYear>[
        const FinancialYear(2026),
      ]);
      final flows = _flows(
        start: s,
        entries: <VaultEntry>[
          ..._opening(s),
          entry(VaultEntryType.capitalAdded, rs(10000), d(2026, 10, 1)),
        ],
      );
      final y = vaultYear(
        flows,
        const FinancialYear(2026),
        s,
        today,
        accountIds: _ids,
      );
      expect(y.window, DateWindow(s, today));
      expect(y.byAccount['cash']!.opening, rs(500000));
      expect(y.byAccount[hdfc]!.opening, rs(2000000));
      expect(y.total.opening, rs(2500000));
      expect(y.total.inByKind, <VaultFlowKind, Money>{
        VaultFlowKind.capitalAdded: rs(10000),
      });
      expect(y.total.totalIn, rs(10000));
      expect(y.total.totalOut, Money.zero);
      expect(y.total.closing, rs(2510000));
    });

    test('F-6: each FY opens at the previous closing; 31 Mar / 1 Apr '
        'belong to their own years; back-dated records roll forward', () {
      final transfer = entry(
        VaultEntryType.transfer,
        rs(200000),
        d(2027, 3, 1),
        toAccountId: hdfc,
      );
      final mar31 = entry(VaultEntryType.withdrawal, rs(1000), d(2027, 3, 31));
      final apr1 = entry(VaultEntryType.withdrawal, rs(2000), d(2027, 4, 1));
      final base = <VaultEntry>[..._opening(start), transfer];
      final today = d(2027, 5, 1);

      final flows = _flows(
        start: start,
        entries: base,
        txs: _f2Txs(),
        contracts: <Contract>[_loan],
      );
      final y26 = vaultYear(flows, const FinancialYear(2026), start, today);
      final y27 = vaultYear(flows, const FinancialYear(2027), start, today);
      expect(y26.byAccount['cash']!.closing, rs(266000));
      expect(y26.byAccount[hdfc]!.closing, rs(2244000));
      expect(y27.byAccount['cash']!.opening, rs(266000));
      expect(y27.byAccount[hdfc]!.opening, rs(2244000));
      expect(y27.window, DateWindow(d(2027, 4, 1), today));

      final withBoundary = _flows(
        start: start,
        entries: <VaultEntry>[...base, mar31, apr1],
        txs: _f2Txs(),
        contracts: <Contract>[_loan],
      );
      final b26 = vaultYear(
        withBoundary,
        const FinancialYear(2026),
        start,
        today,
      );
      final b27 = vaultYear(
        withBoundary,
        const FinancialYear(2027),
        start,
        today,
      );
      expect(b26.total.outByKind[VaultFlowKind.withdrawal], rs(1000));
      expect(b27.total.outByKind[VaultFlowKind.withdrawal], rs(2000));
      expect(b27.total.opening, rs(2510000 - 1000));

      // A late-synced record dated in FY 2026-27 changes its closing and
      // every later opening.
      final late = entry(VaultEntryType.expense, rs(500), d(2026, 8, 1));
      final withLate = _flows(
        start: start,
        entries: <VaultEntry>[...base, late],
        txs: _f2Txs(),
        contracts: <Contract>[_loan],
      );
      final l26 = vaultYear(withLate, const FinancialYear(2026), start, today);
      final l27 = vaultYear(withLate, const FinancialYear(2027), start, today);
      expect(l26.total.closing, rs(2510000 - 500));
      expect(l27.total.opening, rs(2510000 - 500));

      // Opening + in − out = closing, per account and in total.
      for (final s in <VaultYearSummary>[y26, y27, b26, b27, l26, l27]) {
        for (final f in <VaultYearFigures>[...s.byAccount.values, s.total]) {
          expect(f.opening + f.totalIn - f.totalOut, f.closing);
        }
      }
    });
  });

  group('vaultFlows edge cases', () {
    test('every entry type books its sign and kind', () {
      final es = <VaultEntry>[
        entry(VaultEntryType.capitalAdded, rs(100), start),
        entry(VaultEntryType.lenderReceived, rs(100), start, lenderId: 'l'),
        entry(
          VaultEntryType.lenderPrincipalRepaid,
          rs(100),
          start,
          lenderId: 'l',
        ),
        entry(VaultEntryType.lenderInterestPaid, rs(100), start, lenderId: 'l'),
        entry(VaultEntryType.withdrawal, rs(100), start),
        entry(VaultEntryType.expense, rs(100), start, categoryId: 'rent'),
      ];
      final flows = _flows(start: start, entries: es);
      expect(
        <VaultFlowKind, int>{for (final f in flows) f.kind: f.signed.paise},
        <VaultFlowKind, int>{
          VaultFlowKind.capitalAdded: 10000,
          VaultFlowKind.lenderReceived: 10000,
          VaultFlowKind.lenderPrincipalRepaid: -10000,
          VaultFlowKind.lenderInterestPaid: -10000,
          VaultFlowKind.withdrawal: -10000,
          VaultFlowKind.expense: -10000,
        },
      );
    });

    test('opening capital always sits at the current start (A-3)', () {
      final newStart = d(2026, 6, 1);
      final flows = _flows(start: newStart, entries: _opening(start));
      expect(flows.map((VaultFlow f) => f.date).toSet(), <CivilDate>{newStart});
      expect(_bal(flows, d(2026, 5, 31)).total, Money.zero);
      expect(_bal(flows, newStart).total, rs(2500000));
    });

    test('ignored: transfer without a destination, orphan / early / '
        'double reversals, reversal of a reversal', () {
      final broken = entry(VaultEntryType.transfer, rs(100), d(2026, 5, 1));
      final fuel = entry(VaultEntryType.expense, rs(100), d(2026, 5, 1));
      final rev = reversalOf(fuel, d(2026, 5, 2));
      final second = rev.copyWith(id: 'rev-again', on: d(2026, 5, 3));
      final revOfRev = reversalOf(rev, d(2026, 5, 4));
      final orphan = entry(
        VaultEntryType.reversal,
        rs(100),
        d(2026, 5, 5),
        reversesEntryId: 'nope',
      );
      final noTarget = entry(VaultEntryType.reversal, rs(100), d(2026, 5, 5));
      final s = d(2026, 4, 10);
      final early = entry(VaultEntryType.expense, rs(100), d(2026, 4, 5));
      final earlyRevOfOpening = entry(
        VaultEntryType.reversal,
        rs(500000),
        d(2026, 4, 5),
        reversesEntryId: 'open-cash',
      );
      final flows = _flows(
        start: s,
        entries: <VaultEntry>[
          ..._opening(s),
          broken,
          fuel,
          rev,
          second,
          revOfRev,
          orphan,
          noTarget,
          early,
          earlyRevOfOpening,
        ],
      );
      // A reversal of opening capital follows the opening to the start,
      // so even one dated before the start counts (on the start).
      expect(flows.map((VaultFlow f) => f.sourceId).toSet(), <String>{
        'open-cash',
        'open-hdfc',
        fuel.id,
        rev.id,
        earlyRevOfOpening.id,
      });
      expect(
        flows
            .firstWhere((VaultFlow f) => f.sourceId == earlyRevOfOpening.id)
            .date,
        s,
      );
      expect(_bal(flows, d(2026, 6, 1)).total, rs(2000000));
    });

    test('loan txs: a missing contract counts; a stamped account wins; '
        'reversals of payouts and of non-counting txs', () {
      final txs = <LedgerTransaction>[
        tx('ghost', rs(1000), d(2026, 5, 1), mode: PaymentMode.cash),
        tx(
          'c1',
          rs(2000),
          d(2026, 5, 1),
          mode: PaymentMode.cash,
        ).copyWith(accountId: hdfc),
        tx(
          'c1',
          rs(100000),
          d(2026, 5, 2),
          type: TxType.disbursement,
          id: 'd2',
        ),
        tx(
          'c1',
          rs(100000),
          d(2026, 5, 3),
          type: TxType.reversal,
          reversesTxId: 'd2',
          noMode: true,
          id: 'rd2',
        ),
        tx('c1', rs(500), d(2026, 5, 4), type: TxType.waiver, id: 'w'),
        tx(
          'c1',
          rs(500),
          d(2026, 5, 5),
          type: TxType.reversal,
          reversesTxId: 'w',
        ),
        tx('c1', rs(500), d(2026, 5, 6), type: TxType.reversal),
        // A second reversal of the same payout is ignored.
        tx(
          'c1',
          rs(100000),
          d(2026, 5, 7),
          type: TxType.reversal,
          reversesTxId: 'd2',
          noMode: true,
          id: 'rd2-dup',
        ),
      ];
      final flows = _flows(
        start: start,
        txs: txs,
        contracts: <Contract>[_loan],
        defaultBank: null,
      );
      final b = _bal(flows, d(2026, 6, 1));
      expect(b.of('cash'), rs(1000));
      expect(b.of(hdfc), rs(2000));
      expect(_bal(flows, d(2026, 5, 2)).of('cash'), rs(1000 - 100000));
      final rd2 = flows.singleWhere((VaultFlow f) => f.sourceId == 'rd2');
      expect(rd2.signed, rs(100000));
      expect(rd2.accountId, 'cash');
      expect(flows.where((VaultFlow f) => f.sourceId == 'rd2-dup'), isEmpty);
    });

    test('order: date, opening first, recording time, id, then leg order', () {
      final t1 = DateTime.utc(2026, 4, 1, 9);
      final t2 = DateTime.utc(2026, 4, 1, 10);
      final es = <VaultEntry>[
        entry(
          VaultEntryType.capitalAdded,
          rs(1),
          start,
          id: 'b',
          clientRecordedAt: t1,
        ),
        entry(
          VaultEntryType.capitalAdded,
          rs(1),
          start,
          id: 'a',
          clientRecordedAt: t1,
        ),
        entry(
          VaultEntryType.capitalAdded,
          rs(1),
          start,
          id: 'late',
          clientRecordedAt: t2,
        ),
        entry(
          VaultEntryType.transfer,
          rs(1),
          start,
          id: 'tr',
          toAccountId: hdfc,
          clientRecordedAt: t2,
        ),
        entry(
          VaultEntryType.capitalAdded,
          rs(1),
          d(2026, 3, 31).addDays(2),
          id: 'next',
        ),
        entry(
          VaultEntryType.openingCapital,
          rs(1),
          start,
          id: 'z-open',
          clientRecordedAt: t2,
        ),
      ];
      final flows = _flows(start: start, entries: es);
      expect(
        flows.map((VaultFlow f) => '${f.sourceId}:${f.accountId}'),
        <String>[
          'z-open:cash',
          'a:cash',
          'b:cash',
          'late:cash',
          'tr:cash',
          'tr:hdfc',
          'next:cash',
        ],
      );
    });
  });

  group('balancesAsOf', () {
    test('lists every account; adds accounts seen only in flows', () {
      final flows = _flows(
        start: start,
        entries: <VaultEntry>[
          entry(VaultEntryType.capitalAdded, rs(100), start, accountId: 'sbi'),
        ],
      );
      final b = _bal(flows, start);
      expect(b.byAccount, <String, Money>{
        'cash': Money.zero,
        hdfc: Money.zero,
        'sbi': rs(100),
      });
      expect(b.total, rs(100));
      expect(b.of('unknown'), Money.zero);
      expect(_bal(flows, d(2026, 3, 31)).total, Money.zero);
    });
  });

  group('vaultYear', () {
    final flows = _flows(
      start: start,
      entries: <VaultEntry>[
        ..._opening(start),
        entry(VaultEntryType.capitalAdded, rs(100), d(2026, 5, 1)),
        // Tomorrow-dated (allowed by the rules): after today, so not yet in.
        entry(VaultEntryType.capitalAdded, rs(7), d(2026, 12, 18)),
      ],
    );

    test('the current FY closes today', () {
      final y = vaultYear(
        flows,
        const FinancialYear(2026),
        start,
        d(2026, 12, 17),
        accountIds: <String>['sbi'],
      );
      expect(y.fy, const FinancialYear(2026));
      expect(y.total.closing, rs(2500100));
      expect(y.byAccount['sbi']!.closing, Money.zero);
      expect(y.byAccount['sbi']!.inByKind, isEmpty);
    });

    test('an empty window: opening = closing, no in / out', () {
      final future = vaultYear(
        flows,
        const FinancialYear(2027),
        start,
        d(2026, 12, 17),
      );
      expect(future.window.isEmpty, isTrue);
      expect(future.total.opening, rs(2500100));
      expect(future.total.closing, rs(2500100));
      expect(future.total.inByKind, isEmpty);
      expect(future.total.outByKind, isEmpty);

      final past = vaultYear(
        flows,
        const FinancialYear(2025),
        start,
        d(2026, 12, 17),
      );
      expect(past.total.opening, Money.zero);
      expect(past.total.closing, Money.zero);
    });
  });

  group('negativeBalanceWarning (B-3)', () {
    final flows = _flows(
      start: start,
      entries: <VaultEntry>[
        entry(VaultEntryType.capitalAdded, rs(1000), d(2026, 5, 1)),
        entry(VaultEntryType.capitalAdded, rs(5000), d(2026, 6, 1)),
      ],
    );

    test('no warning for no outflow or a balance that stays ≥ ₹0', () {
      expect(
        negativeBalanceWarning(flows, 'cash', d(2026, 5, 1), Money.zero),
        isNull,
      );
      expect(
        negativeBalanceWarning(flows, 'cash', d(2026, 5, 1), rs(1000)),
        isNull,
      );
    });

    test('names the account and its balance on the date', () {
      final w = negativeBalanceWarning(
        flows,
        'cash',
        d(2026, 5, 15),
        rs(1500),
      )!;
      expect(w.accountId, 'cash');
      expect(w.balance, rs(1000));
      expect(w.balanceAfter, rs(-500));
      expect(
        negativeBalanceWarning(flows, hdfc, d(2026, 7, 1), rs(1)),
        isNotNull,
      );
    });
  });

  // Sprint 3 Tester bugs 1 and 2: a corrected opening (reversal +
  // replacement) must cancel on the start, whatever the start becomes.
  group('opening capital correction follows the start', () {
    final s = d(2026, 6, 1);
    final now = d(2026, 12, 18);
    final old = entry(
      VaultEntryType.openingCapital,
      rs(100000),
      s,
      id: 'open-old',
    );
    final corrected = <VaultEntry>[
      old,
      reversalOf(old, s),
      entry(VaultEntryType.openingCapital, rs(80000), s, id: 'open-new'),
    ];
    Money cashOn(CivilDate start, CivilDate on) =>
        _bal(_flows(start: start, entries: corrected), on).of('cash');
    VaultYearFigures year(CivilDate start, FinancialYear fy) => vaultYear(
      _flows(start: start, entries: corrected),
      fy,
      start,
      now,
    ).total;

    test('on the original start the FY opens at the corrected amount', () {
      final y = year(s, const FinancialYear(2026));
      expect(y.opening, rs(80000));
      expect(y.totalOut, Money.zero);
      expect(y.closing, rs(80000));
      expect(cashOn(s, now), rs(80000));
    });

    test('moving the start earlier within the FY never double-counts', () {
      final start = d(2026, 5, 1);
      expect(cashOn(start, d(2026, 5, 15)), rs(80000));
      expect(cashOn(start, d(2026, 5, 31)), rs(80000));
      expect(cashOn(start, now), rs(80000));
      final y = year(start, const FinancialYear(2026));
      expect(y.opening, rs(80000));
      expect(y.totalOut, Money.zero);
    });

    test('moving the start into the previous FY keeps both years right', () {
      final start = d(2026, 3, 15);
      expect(cashOn(start, d(2026, 3, 20)), rs(80000));
      final prev = year(start, const FinancialYear(2025));
      expect(prev.opening, rs(80000));
      expect(prev.closing, rs(80000));
      final cur = year(start, const FinancialYear(2026));
      expect(cur.opening, rs(80000));
      expect(cur.totalOut, Money.zero);
      expect(cur.closing, rs(80000));
    });

    test('moving the start later keeps the corrected amount', () {
      final start = d(2026, 7, 1);
      expect(cashOn(start, start), rs(80000));
      expect(year(start, const FinancialYear(2026)).opening, rs(80000));
    });

    test('a reversal of an ordinary entry still uses its own date', () {
      final fuel = entry(VaultEntryType.expense, rs(500), d(2026, 7, 1));
      final flows = _flows(
        start: s,
        entries: <VaultEntry>[old, fuel, reversalOf(fuel, d(2026, 8, 1))],
      );
      expect(_bal(flows, d(2026, 7, 15)).of('cash'), rs(99500));
      expect(_bal(flows, d(2026, 8, 1)).of('cash'), rs(100000));
    });
  });

  group('startDateChangeBlocker (A-3)', () {
    test(
      'opening capital and entries on or after the new start never block',
      () {
        final es = <VaultEntry>[
          ..._opening(start),
          entry(VaultEntryType.expense, rs(1), d(2026, 6, 1)),
        ];
        expect(startDateChangeBlocker(es, d(2026, 6, 1)), isNull);
      },
    );

    test(
      'the earliest live entry before the new start blocks (ties by id)',
      () {
        final es = <VaultEntry>[
          entry(VaultEntryType.expense, rs(1), d(2026, 5, 10), id: 'm'),
          entry(VaultEntryType.withdrawal, rs(1), d(2026, 5, 2), id: 'k'),
          entry(VaultEntryType.capitalAdded, rs(1), d(2026, 5, 2), id: 'j'),
          entry(VaultEntryType.capitalAdded, rs(1), d(2026, 5, 3), id: 'a'),
        ];
        expect(startDateChangeBlocker(es, d(2026, 6, 1))!.id, 'j');
      },
    );

    test(
      'a reversed entry and a reversal of an ordinary entry do not block',
      () {
        final fuel = entry(VaultEntryType.expense, rs(1), d(2026, 5, 1));
        final es = <VaultEntry>[
          fuel,
          reversalOf(fuel, d(2026, 5, 2)),
          entry(
            VaultEntryType.reversal,
            rs(1),
            d(2026, 5, 2),
            reversesEntryId: 'unknown',
          ),
        ];
        expect(startDateChangeBlocker(es, d(2026, 6, 1)), isNull);
      },
    );

    test(
      'a reversal of opening capital follows the start and never blocks',
      () {
        final opening = _opening(start);
        final rev = reversalOf(opening.first, d(2026, 5, 1));
        expect(
          startDateChangeBlocker(<VaultEntry>[...opening, rev], d(2026, 6, 1)),
          isNull,
        );
      },
    );
  });
}
