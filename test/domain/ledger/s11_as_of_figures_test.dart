import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/application/interest_labels.dart';

import 'interest_fixtures.dart';

/// Regression bug 1: with the payment date moved back, the Record Payment
/// header used today's replay (later payments included), hiding the
/// overdue split and showing today's principal.
void main() {
  final c = interestLoan();
  final today = day(2026, 12, 28);

  test('asOf ignores payments dated after the date', () {
    final ip = replay(c, referencePayments(), today);
    final then = ip.asOf(day(2026, 12, 25));
    expect(then.principalOutstanding, r(9800));
    expect(then.today, day(2026, 12, 25));
    expect(ip.principalOutstanding, r(9692));
  });

  test('asOf keeps a reversal only with its kept original', () {
    final txs = <LedgerTransaction>[
      ...referencePayments(withLast: false),
      itx('v2', 400, day(2026, 12, 27), type: TxType.reversal, reverses: 'p2'),
      itx('p9', 300, day(2026, 12, 27)),
      itx('v9', 300, day(2026, 12, 27), type: TxType.reversal, reverses: 'p9'),
    ];
    final ip = replay(c, txs, today);
    // On 26 Dec: p2 is kept and its later reversal v2 still applies;
    // p9 (27 Dec) is dropped, so its reversal v9 is dropped too.
    final then = ip.asOf(day(2026, 12, 26));
    expect(then.principalOutstanding, r(10000));
    expect(then.cashCollected, r(200));
  });

  test('sheet figures on 25 Dec: ₹196 overdue + ₹196 current, '
      'principal ₹9,800', () {
    final ip = replay(c, referencePayments(), today);
    final f = InterestPaymentFigures.of(ip, day(2026, 12, 25));
    expect(f.interestDueNow, r(392));
    expect(f.overdueInterest, r(196));
    expect(f.currentInterest, r(196));
    expect(f.principalOutstanding, r(9800));
  });

  test('sheet figures on today use the current replay', () {
    final ip = replay(c, referencePayments(withLast: false), today);
    final f = InterestPaymentFigures.of(ip, today);
    expect(f.principalOutstanding, ip.principalOutstanding);
    expect(f.payoff, ip.payoff(today));
  });
}
