import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart';

void main() {
  test('interest loans: replay excess, interest earned and principal '
      'recovered', () {
    final today = day(2026, 12, 28);
    // Active reference loan.
    final c1 = interestLoan();
    final c1Txs = referencePayments();
    // Closed interest loan: settled for less on 30 Nov, then a duplicate
    // offline payment of ₹300 on 4 Dec.
    final c2 = interestLoan(
      id: 'c2',
      loanNo: 2,
      status: ContractStatus.closed,
      totalPaid: r(5300),
    );
    final c2Txs = <LedgerTransaction>[
      itx('c2a', 5000, day(2026, 11, 30), contractId: 'c2'),
      itx(
        'c2w',
        5200,
        day(2026, 11, 30),
        type: TxType.waiver,
        contractId: 'c2',
      ),
      itx('c2b', 300, day(2026, 12, 4), contractId: 'c2'),
    ];
    // Closed interest loan with no projection: paid > sanctioned is
    // legitimate interest, never "excess".
    final c3 = interestLoan(
      id: 'c3',
      loanNo: 3,
      status: ContractStatus.closed,
      totalPaid: r(20000),
    );
    // Closed upfront loan with excess: unchanged behaviour.
    final c4 = interestLoan(id: 'c4', loanNo: 4).copyWith(
      kind: ContractKind.upfront,
      status: ContractStatus.closed,
      totalPaid: r(12000),
    );

    final p1 = projectAny(
      contract: c1,
      installments: const <Installment>[],
      transactions: c1Txs,
      today: today,
    );
    final p2 = projectAny(
      contract: c2,
      installments: const <Installment>[],
      transactions: c2Txs,
      today: today,
    );
    expect(p2.excess, r(300));

    final m = computePortfolio(
      projections: <ContractProjection>[p1, p2],
      // The 7 Dec payment is outside the loaded window.
      allTransactions: <LedgerTransaction>[...c1Txs.skip(1), ...c2Txs],
      today: today,
      contractsById: <String, Contract>{c1.id: c1},
      historyContracts: <Contract>[c2, c3, c4],
    );

    expect(
      m.excessToReview.map((ExcessItem e) => (e.contractId, e.excess)),
      <(String, Money)>[('c4', r(2000)), ('c2', r(300))],
    );
    // c1: 200/200 + 392/108; c2: 200/4,800 (waiver excluded).
    expect(m.interestEarned, r(792));
    expect(m.principalRecovered, r(5108));
    // December only.
    expect(m.interestEarnedThisMonth, r(592));
    expect(m.principalRecoveredThisMonth, r(308));
    // Receivable = principal + interest due to date.
    expect(m.sanctionedReceivable, r(9692));
  });

  test('no interest loans: the new figures are zero', () {
    final m = computePortfolio(
      projections: const <ContractProjection>[],
      allTransactions: const <LedgerTransaction>[],
      today: day(2026, 12, 28),
      contractsById: const <String, Contract>{},
    );
    expect(m.interestEarned, Money.zero);
    expect(m.principalRecovered, Money.zero);
    expect(m.interestEarnedThisMonth, Money.zero);
    expect(m.principalRecoveredThisMonth, Money.zero);
  });
}
