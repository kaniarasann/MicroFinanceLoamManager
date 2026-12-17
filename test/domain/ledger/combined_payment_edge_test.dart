// Tester (Sprint 3) edge cases for the combined payment allocation.
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'ledger_fixtures.dart';

CombinedLoanDue _loan(
  String id,
  int loanNo, {
  Money due = Money.zero,
  Money cap = const Money(10000000),
  CivilDate? oldest,
}) => CombinedLoanDue(
  contractId: id,
  loanNo: loanNo,
  loanName: 'Loan #$loanNo',
  isInterest: false,
  dueNow: due,
  cap: cap,
  oldestDueDate: oldest,
);

void main() {
  group('suggestCombinedSplit edge cases', () {
    test('paise amounts: short split fills to the exact paisa', () {
      final a = _loan(
        'a',
        1,
        due: const Money(1000050),
        oldest: d(2026, 12, 1),
      );
      final b = _loan('b', 2, due: const Money(500025), oldest: d(2026, 12, 5));
      final s = suggestCombinedSplit(<CombinedLoanDue>[
        b,
        a,
      ], const Money(1200075));
      expect(s, {'a': const Money(1000050), 'b': const Money(200025)});
      expect(combinedUnassigned(const Money(1200075), s), Money.zero);
      expect(
        validateCombinedSplit(<CombinedLoanDue>[a, b], const Money(1200075), s),
        isEmpty,
      );
    });

    test('same oldest date: lower loan number filled first regardless of '
        'input order', () {
      final hi = _loan('hi', 12, due: rs(5000), oldest: d(2026, 12, 1));
      final lo = _loan('lo', 3, due: rs(5000), oldest: d(2026, 12, 1));
      expect(suggestCombinedSplit(<CombinedLoanDue>[hi, lo], rs(6000)), {
        'hi': rs(1000),
        'lo': rs(5000),
      });
    });

    test('advance-only loan (dueNow 0, cap > 0) gets 0 in short, exact and '
        'extra suggestions', () {
      final due = _loan('due', 1, due: rs(10000), oldest: d(2026, 12, 1));
      final adv = _loan('adv', 2, cap: rs(40000));
      for (final t in <int>[4000, 10000, 25000]) {
        final s = suggestCombinedSplit(<CombinedLoanDue>[adv, due], rs(t));
        expect(s['adv'], Money.zero, reason: 'total $t');
      }
      // Extra: the user assigns the extra to the advance-only loan.
      expect(
        validateCombinedSplit(
          <CombinedLoanDue>[due, adv],
          rs(25000),
          {'due': rs(10000), 'adv': rs(15000)},
        ),
        isEmpty,
      );
    });

    test('only advance-only loans: nothing suggested, all unassigned', () {
      final a = _loan('a', 1, cap: rs(1000));
      final s = suggestCombinedSplit(<CombinedLoanDue>[a], rs(500));
      expect(s, {'a': Money.zero});
      expect(combinedUnassigned(rs(500), s), rs(500));
    });

    test('empty loan list', () {
      expect(suggestCombinedSplit(const <CombinedLoanDue>[], rs(100)), isEmpty);
    });
  });

  group('validateCombinedSplit edge cases', () {
    final a = _loan('a', 1, due: rs(10000), cap: rs(30000));
    final b = _loan('b', 2, due: rs(5000), cap: rs(20000));
    final loans = <CombinedLoanDue>[a, b];

    test('total exactly Σ caps, each share exactly its cap: valid', () {
      expect(
        validateCombinedSplit(loans, rs(50000), {
          'a': rs(30000),
          'b': rs(20000),
        }),
        isEmpty,
      );
    });

    test('one paisa above Σ caps is rejected', () {
      final errs = validateCombinedSplit(loans, const Money(5000001), {
        'a': rs(30000),
        'b': const Money(2000001),
      });
      expect(
        errs,
        contains(
          const ValidationError(
            LedgerFields.amount,
            'More than the total outstanding ₹50,000',
          ),
        ),
      );
      expect(
        errs.map((ValidationError e) => e.field),
        contains(LedgerFields.combinedShare('b')),
      );
    });

    test('share one paisa above its cap shows the paise-free cap', () {
      final errs = validateCombinedSplit(loans, const Money(3000001), {
        'a': const Money(3000001),
      });
      expect(errs, [
        const ValidationError(
          'combinedShare.a',
          "More than this loan's outstanding ₹30,000",
        ),
      ]);
    });

    test('paise left to assign is shown with paise', () {
      expect(
        validateCombinedSplit(loans, const Money(1000050), {'a': rs(10000)}),
        [
          const ValidationError(
            LedgerFields.combinedSplit,
            '₹0.50 still to assign',
          ),
        ],
      );
    });

    test('a single positive share among zeros is enough', () {
      expect(
        validateCombinedSplit(loans, rs(100), {'a': Money.zero, 'b': rs(100)}),
        isEmpty,
      );
    });

    test('a loan whose cap is 0 cannot take any share', () {
      final closed = _loan('x', 3, cap: Money.zero);
      final errs = validateCombinedSplit(
        <CombinedLoanDue>[a, closed],
        rs(100),
        {'x': rs(100)},
      );
      expect(
        errs.map((ValidationError e) => e.field),
        contains('combinedShare.x'),
      );
    });

    test('negative total is an amount error', () {
      final errs = validateCombinedSplit(loans, rs(-5), const {});
      expect(errs.first.field, LedgerFields.amount);
    });
  });

  group('combinedReceiptText edge cases', () {
    test('lists every loan in order with paise and Indian grouping', () {
      final text = combinedReceiptText(
        borrowerName: 'Ravi',
        paidOn: const CivilDate(2026, 1, 5),
        mode: PaymentMode.upi,
        parts: const <CombinedReceiptPart>[
          CombinedReceiptPart(loanName: 'Loan #01', amount: Money(12345650)),
          CombinedReceiptPart(loanName: 'Loan #02', amount: Money(50)),
          CombinedReceiptPart(loanName: 'Loan #03', amount: Money(100000)),
        ],
      );
      expect(
        text,
        'Payment received from Ravi · 5 Jan 2026 · UPI\n'
        'Loan #01: ₹1,23,456.50\n'
        'Loan #02: ₹0.50\n'
        'Loan #03: ₹1,000\n'
        'Total ₹1,24,457',
      );
    });
  });
}
