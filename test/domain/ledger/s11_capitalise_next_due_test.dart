import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart';

/// User-reported (2026-12-14): "Add to principal" must raise the principal
/// that the very next due is charged on. The next period was already
/// generated on the old principal when the owner acted, so it kept the old
/// interest and the new principal only showed a period later.
///
/// Reference loan: ₹10,000 at 2% a week, Mondays from 7 Dec. 7 Dec ₹200
/// and 14 Dec ₹400 paid (principal ₹9,800); 21 Dec ₹196 missed.
void main() {
  final c = interestLoan();
  final txs = referencePayments(withLast: false);

  ContractEvent capitalise(CivilDate on) => iev(
    'k',
    ContractEventType.interestCapitalise,
    noonIst(on),
    period: day(2026, 12, 21),
  );

  test('capitalised on 23 Dec: the 28 Dec due is on ₹9,996', () {
    final ip = replay(c, txs, day(2026, 12, 23), <ContractEvent>[
      capitalise(day(2026, 12, 23)),
    ]);
    expect(ip.principalOutstanding, r(9996));
    final next = ip.periods.firstWhere(
      (InterestPeriod p) => p.dueDate == day(2026, 12, 28),
    );
    expect(next.openingPrincipal, r(9996));
    // 2% of ₹9,996 = ₹199.92 → ₹200.
    expect(next.interest, r(200));
    expect(ip.nextDue!.date, day(2026, 12, 28));
    expect(ip.nextDue!.amount, r(200));
    expect(ip.overdueInterest, Money.zero);
  });

  test('capitalised on the next due date itself re-prices that due', () {
    final ip = replay(c, txs, day(2026, 12, 28), <ContractEvent>[
      capitalise(day(2026, 12, 28)),
    ]);
    final next = ip.periods.firstWhere(
      (InterestPeriod p) => p.dueDate == day(2026, 12, 28),
    );
    expect(next.openingPrincipal, r(9996));
    expect(next.interest, r(200));
    expect(ip.payoff(day(2026, 12, 28)), r(9996 + 200));
  });

  test('later periods and payments follow the new principal', () {
    final ip = replay(
      c,
      <LedgerTransaction>[...txs, itx('p4', 500, day(2026, 12, 28))],
      day(2027, 1, 4),
      <ContractEvent>[capitalise(day(2026, 12, 23))],
    );
    // 28 Dec ₹500 = ₹200 interest + ₹300 principal → ₹9,696.
    expect(ip.allocations.last.interest, r(200));
    expect(ip.allocations.last.principal, r(300));
    expect(ip.principalOutstanding, r(9696));
    final jan4 = ip.periods.firstWhere(
      (InterestPeriod p) => p.dueDate == day(2027, 1, 4),
    );
    // Principal repaid on 28 Dec counts from the period after (unchanged
    // rule for payments): 4 Jan is on ₹9,696 → ₹193.92 → ₹194.
    expect(jan4.openingPrincipal, r(9696));
    expect(jan4.interest, r(194));
  });

  test('undoing the capitalise restores the old due', () {
    final ip = replay(c, txs, day(2026, 12, 23), <ContractEvent>[
      capitalise(day(2026, 12, 23)),
      iev(
        'kr',
        ContractEventType.eventReversal,
        noonIst(day(2026, 12, 23)),
        reverses: 'k',
      ),
    ]);
    expect(ip.principalOutstanding, r(9800));
    expect(ip.overdueInterest, r(196));
    expect(ip.nextDue!.amount, r(196));
  });
}
