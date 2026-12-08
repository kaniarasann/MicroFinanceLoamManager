import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart';

/// Sprint 11d device finding: the borrower ledger showed "Bal ₹9,600" after
/// a ₹400 payment (₹200 interest + ₹200 principal) on a ₹10,000 interest
/// loan. Only the principal part reduces the balance.
void main() {
  final contract = interestLoan(
    disbursedOn: day(2026, 12, 8),
    firstDue: day(2026, 12, 15),
    weekday: 2,
  );
  final disb = itx('d1', 10000, day(2026, 12, 8), type: TxType.disbursement);

  Map<String, Money?> balances(List<LedgerTransaction> txs) {
    final p = projectAny(
      contract: contract,
      installments: const <Installment>[],
      transactions: txs,
      today: day(2026, 12, 8),
    );
    final s = summarizeBorrower(
      active: <ContractProjection>[p],
      contracts: <Contract>[contract],
      transactions: txs,
      today: day(2026, 12, 8),
    );
    return <String, Money?>{for (final e in s.ledger) e.tx.id: e.balanceAfter};
  }

  test('₹400 payment leaves ₹9,800, not ₹9,600', () {
    final b = balances(<LedgerTransaction>[
      disb,
      itx('p1', 400, day(2026, 12, 8), at: DateTime.utc(2026, 12, 8, 9)),
    ]);
    expect(b['d1'], r(10000));
    expect(b['p1'], r(9800));
  });

  test('interest-only payment keeps the balance at the principal', () {
    final b = balances(<LedgerTransaction>[
      disb,
      itx('p1', 200, day(2026, 12, 8), at: DateTime.utc(2026, 12, 8, 9)),
    ]);
    expect(b['p1'], r(10000));
  });

  test('reversed payment and its reversal show no balance', () {
    final b = balances(<LedgerTransaction>[
      disb,
      itx('p1', 400, day(2026, 12, 8), at: DateTime.utc(2026, 12, 8, 9)),
      itx(
        'v1',
        400,
        day(2026, 12, 8),
        type: TxType.reversal,
        reverses: 'p1',
        at: DateTime.utc(2026, 12, 8, 10),
      ),
    ]);
    expect(b['d1'], r(10000));
    expect(b['p1'], isNull);
    expect(b['v1'], isNull);
  });

  test('interest loan without an active replay shows no payment balance', () {
    final txs = <LedgerTransaction>[
      disb,
      itx('p1', 400, day(2026, 12, 8), at: DateTime.utc(2026, 12, 8, 9)),
    ];
    final s = summarizeBorrower(
      active: const <ContractProjection>[],
      contracts: <Contract>[contract],
      transactions: txs,
      today: day(2026, 12, 8),
    );
    final p1 = s.ledger.firstWhere((LedgerEntry e) => e.tx.id == 'p1');
    expect(p1.balanceAfter, isNull);
  });
}
