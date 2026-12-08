import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart';

/// Combined-review defect: a payment back-dated before recorded payments
/// was allowed up to the payoff on its own date, pushing the later
/// payments into excess (overpayment). The payoff now leaves room only for
/// what the later payments do not already cover.
void main() {
  final c = interestLoan();
  final today = day(2026, 12, 28);
  final txs = referencePayments();

  InterestProjection ip() => replay(c, txs, today);

  test('no recorded excess on the reference loan', () {
    expect(ip().excess, Money.zero);
  });

  test('back-dated payoff adds no excess and is the most that fits', () {
    final p = ip();
    final back = day(2026, 12, 10);
    final max = p.payoff(back);
    expect(max.isPositive, isTrue);
    expect(p.previewAllocation(max, back).refusedOver, Money.zero);
    expect(
      p.previewAllocation(max + const Money(1), back).refusedOver.isPositive,
      isTrue,
    );
  });

  test('the old back-dated payoff (₹10,200) is now refused', () {
    final p = ip();
    final back = day(2026, 12, 10);
    final pv = p.previewAllocation(r(10200), back);
    expect(pv.refusedOver.isPositive, isTrue);
    expect(p.payoff(back) < r(10200), isTrue);
  });

  test('paying the back-dated payoff closes without excess', () {
    final p = ip();
    final back = day(2026, 12, 10);
    final max = p.payoff(back);
    final after = replay(c, <LedgerTransaction>[
      ...txs,
      itx('px', 0, back, paise: max.paise, at: DateTime.utc(2026, 12, 28, 9)),
    ], today);
    expect(after.excess, Money.zero);
    expect(after.principalOutstanding, Money.zero);
  });

  test('payoff on today is unchanged by the fix (no later payments)', () {
    final p = ip();
    final pv = p.previewAllocation(const Money(1 << 40), today);
    expect(
      p.payoff(today),
      pv.interest + pv.principal + pv.deferred,
    );
  });
}
