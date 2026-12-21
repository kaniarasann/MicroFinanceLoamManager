import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/vault_ledger.dart';
import 'package:nordic_ledger/domain/ledger/vault_statement.dart';
import 'package:nordic_ledger/domain/ledger/vault_xirr.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../ledger/ledger_fixtures.dart';
import 'vault_fixtures.dart';

// Task 17 (2026-12-17 run, Section 2 NFR): performance budgets.
// - `vaultFlows` + `vaultYear`: synchronous, < 150 ms for 5,000 txs.
// - XIRR valuation (`vaultXirrFlows` + `vaultXirr`) and the statement
//   build: in `compute`, < 3 s for 500 loans / 20,000 txs.
// Measured in the test VM (JIT) on the dev machine: one warm-up run, then
// the median of 5. The printed times are recorded in the living doc.

const CivilDate _start = CivilDate(2026, 4, 1);
const CivilDate _today = CivilDate(2027, 3, 31);
const FinancialYear _fy = FinancialYear(2026);

/// 500 weekly loans of 52 × ₹1,000; [txsPerLoan] txs each (1 payout, the
/// rest weekly UPI / cash payments, every 10th payment reversed). Half are
/// paid out before the Vault start (open at the start edge), half inside
/// the FY (open at the end edge), so every loan is valued at least once.
({
  List<Contract> contracts,
  List<Installment> installments,
  List<LedgerTransaction> txs,
})
_book({required int loans, required int txsPerLoan}) {
  final contracts = <Contract>[];
  final installments = <Installment>[];
  final txs = <LedgerTransaction>[];
  for (var i = 0; i < loans; i++) {
    final out = i.isEven
        ? const CivilDate(2026, 1, 5).addDays(i % 60)
        : const CivilDate(2026, 6, 1).addDays(i % 90);
    final c = makeContract(
      id: 'c$i',
      loanNo: i + 1,
      borrowerName: 'Borrower $i',
      sanctioned: rs(52000),
      installment: rs(1000),
      weekday: out.addDays(7).weekday,
      firstDue: out.addDays(7),
      disbursedOn: out,
    );
    contracts.add(c);
    installments.addAll(scheduleFor(c));
    txs.add(
      tx(
        c.id,
        c.netDisbursed,
        out,
        type: TxType.disbursement,
        id: '${c.id}-out',
      ),
    );
    var made = 1;
    for (var k = 0; made < txsPerLoan; k++) {
      final on = out.addDays(7 * (k + 1));
      final id = '${c.id}-p$k';
      txs.add(
        tx(
          c.id,
          rs(1000),
          on,
          id: id,
          mode: k.isEven ? PaymentMode.upi : PaymentMode.cash,
        ),
      );
      made++;
      if (k % 10 == 9 && made < txsPerLoan) {
        txs.add(
          tx(
            c.id,
            rs(1000),
            on.addDays(1),
            type: TxType.reversal,
            id: '$id-rev',
            reversesTxId: id,
            mode: k.isEven ? PaymentMode.upi : PaymentMode.cash,
          ),
        );
        made++;
      }
    }
  }
  return (contracts: contracts, installments: installments, txs: txs);
}

final List<VaultAccount> _accounts = <VaultAccount>[
  vaultAccount('cash'),
  vaultAccount(hdfc, name: 'HDFC'),
  vaultAccount('icici', name: 'ICICI'),
];

final List<VaultEntry> _entries = <VaultEntry>[
  entry(VaultEntryType.openingCapital, rs(5000000), _start, id: 'oc'),
  entry(
    VaultEntryType.openingCapital,
    rs(20000000),
    _start,
    id: 'oh',
    accountId: hdfc,
  ),
  for (var m = 0; m < 12; m++)
    entry(
      VaultEntryType.expense,
      const Money(123456),
      _start.addDays(30 * m + 3),
      id: 'exp-$m',
      categoryId: 'fuel',
    ),
];

/// Median of 5 timed runs after one warm-up.
Duration _median(void Function() run) {
  run();
  final times = <Duration>[];
  for (var i = 0; i < 5; i++) {
    final w = Stopwatch()..start();
    run();
    times.add(w.elapsed);
  }
  times.sort();
  return times[2];
}

String _ms(Duration d) => '${(d.inMicroseconds / 1000).toStringAsFixed(1)} ms';

void main() {
  test('vaultFlows + vaultYear: 5,000 txs < 150 ms', () {
    final b = _book(loans: 500, txsPerLoan: 10);
    expect(b.txs.length, 5000);
    final byId = <String, Contract>{for (final c in b.contracts) c.id: c};
    late VaultYearSummary summary;
    final t = _median(() {
      final flows = vaultFlows(
        settings: vaultSettings(_start),
        accounts: _accounts,
        entries: _entries,
        loanTxs: b.txs,
        contractsById: byId,
        defaultBankId: hdfc,
      );
      summary = vaultYear(
        flows,
        _fy,
        _start,
        _today,
        accountIds: <String>[for (final a in _accounts) a.id],
      );
    });
    // ignore: avoid_print
    print('PERF vaultFlows+vaultYear 5,000 txs: ${_ms(t)} (budget 150 ms)');
    expect(
      summary.total.closing,
      summary.total.opening + summary.total.totalIn - summary.total.totalOut,
    );
    expect(t, lessThan(const Duration(milliseconds: 150)));
  });

  test('XIRR valuation + statement: 500 loans / 20,000 txs < 3 s', () {
    final b = _book(loans: 500, txsPerLoan: 40);
    expect(b.txs.length, 20000);
    final byId = <String, Contract>{for (final c in b.contracts) c.id: c};
    final flows = vaultFlows(
      settings: vaultSettings(_start),
      accounts: _accounts,
      entries: _entries,
      loanTxs: b.txs,
      contractsById: byId,
      defaultBankId: hdfc,
    );

    late VaultXirr x;
    final tXirr = _median(() {
      x = vaultXirr(
        vaultXirrFlows(
          fy: _fy,
          startOn: _start,
          today: _today,
          flows: flows,
          contracts: b.contracts,
          installments: b.installments,
          loanTxs: b.txs,
          lenders: const <VaultLender>[],
          entries: _entries,
        ),
      );
    });
    expect(x.lending.isOk, isTrue);
    final rows = x.inputs.explainerRows;
    int count(XirrFlowKind k) =>
        rows.where((XirrExplainerRow r) => r.kind == k).length;
    final opening = count(XirrFlowKind.loanOpeningValue);
    final closing = count(XirrFlowKind.loanClosingValue);
    final excluded = x.inputs.excludedOverdueLoans.length;
    // Every loan is valued at an edge (or excluded as 90+ days overdue).
    expect(opening + closing + excluded, greaterThanOrEqualTo(500));

    late VaultStatement s;
    final tStatement = _median(() {
      s = buildVaultStatement(
        companyName: 'Perf Lending Co',
        fy: _fy,
        startOn: _start,
        today: _today,
        flows: flows,
        accounts: _accounts,
        entries: _entries,
        lenders: const <VaultLender>[],
        categories: const <VaultCategory>[],
        xirrLending: x.lending,
        xirrNet: x.netOfFunding,
      );
    });
    expect(s.rows.length, greaterThan(15000));

    // ignore: avoid_print
    print(
      'PERF XIRR valuation 500 loans / 20,000 txs: ${_ms(tXirr)}; '
      'statement build: ${_ms(tStatement)}; together '
      '${_ms(tXirr + tStatement)} (budget 3 s); '
      'valued: $opening at the start, $closing at the end, '
      '$excluded excluded (90+ days)',
    );
    expect(tXirr + tStatement, lessThan(const Duration(seconds: 3)));
  });
}
