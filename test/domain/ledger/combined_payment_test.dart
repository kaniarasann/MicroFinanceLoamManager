import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart' as ifx;
import 'ledger_fixtures.dart';

CombinedLoanDue loan(
  String id,
  int loanNo, {
  int dueRs = 0,
  int capRs = 100000,
  CivilDate? oldest,
}) => CombinedLoanDue(
  contractId: id,
  loanNo: loanNo,
  loanName: 'Loan #$loanNo',
  isInterest: false,
  dueNow: rs(dueRs),
  cap: rs(capRs),
  oldestDueDate: oldest,
);

void main() {
  group('combinedLoanDueFor', () {
    test('upfront loan with dues: dueNow, outstanding cap, oldest date', () {
      final c = makeContract(loanNo: 4);
      final today = d(2023, 11, 14); // 31 Oct + 7 Nov overdue, 14 Nov today
      final due = combinedLoanDueFor(
        contract: c,
        installments: scheduleFor(c),
        transactions: const <LedgerTransaction>[],
        events: const <ContractEvent>[],
        paidOn: today,
      );
      expect(due.contractId, 'c1');
      expect(due.loanNo, 4);
      expect(due.loanName, loanName(c));
      expect(due.isInterest, isFalse);
      expect(due.dueNow, rs(30000));
      expect(due.cap, rs(100000));
      expect(due.oldestDueDate, d(2023, 10, 31));
    });

    test('upfront: paid rows are skipped for the oldest date; cap is the '
        'outstanding', () {
      final c = makeContract();
      final paid = <LedgerTransaction>[tx('c1', rs(15000), d(2023, 11, 14))];
      final due = combinedLoanDueFor(
        contract: c,
        installments: scheduleFor(c),
        transactions: paid,
        events: const <ContractEvent>[],
        paidOn: d(2023, 11, 14),
      );
      expect(due.dueNow, rs(15000));
      expect(due.cap, rs(85000));
      expect(due.oldestDueDate, d(2023, 11, 7));
    });

    test('upfront loan with nothing due: dueNow 0, oldest null', () {
      final c = makeContract();
      final due = combinedLoanDueFor(
        contract: c,
        installments: scheduleFor(c),
        transactions: const <LedgerTransaction>[],
        events: const <ContractEvent>[],
        paidOn: d(2023, 10, 30),
      );
      expect(due.dueNow, Money.zero);
      expect(due.cap, rs(100000));
      expect(due.oldestDueDate, isNull);
    });

    test('upfront over-paid loan: cap floors at 0', () {
      final c = makeContract(sanctioned: rs(20000));
      final due = combinedLoanDueFor(
        contract: c,
        installments: scheduleFor(c),
        transactions: <LedgerTransaction>[
          tx('c1', rs(25000), d(2023, 10, 31)),
        ],
        events: const <ContractEvent>[],
        paidOn: d(2023, 11, 14),
      );
      expect(due.cap, Money.zero);
      expect(due.dueNow, Money.zero);
      expect(due.oldestDueDate, isNull);
    });

    test('interest loan: cap is the engine payoff on paidOn', () {
      final c = ifx.interestLoan(loanNo: 5);
      final on = ifx.day(2026, 12, 7); // first period (₹200 interest) due
      final due = combinedLoanDueFor(
        contract: c,
        installments: const <Installment>[],
        transactions: const <LedgerTransaction>[],
        events: const <ContractEvent>[],
        paidOn: on,
      );
      final payoff = projectInterestLoan(
        contract: c,
        transactions: const <LedgerTransaction>[],
        events: const <ContractEvent>[],
        today: on,
      ).payoff(on);
      expect(due.isInterest, isTrue);
      expect(due.cap, payoff);
      expect(due.cap, ifx.r(10200));
      expect(
        due.dueNow,
        promisableThrough(
          contract: c,
          installments: const <Installment>[],
          transactions: const <LedgerTransaction>[],
          promisedOn: on,
        ),
      );
      expect(due.dueNow, ifx.r(200));
      expect(due.oldestDueDate, on);
    });
  });

  group('suggestCombinedSplit', () {
    final a = loan('a', 4, dueRs: 20000, oldest: d(2026, 12, 1));
    final b = loan('b', 5, dueRs: 15000, oldest: d(2026, 11, 20));
    final c = loan('c', 6, dueRs: 10000);
    final z = loan('z', 7);

    test('exact: each loan its dueNow', () {
      expect(suggestCombinedSplit(<CombinedLoanDue>[a, b, c, z], rs(45000)), {
        'a': rs(20000),
        'b': rs(15000),
        'c': rs(10000),
        'z': Money.zero,
      });
    });

    test('short: oldest first, null oldest last', () {
      final s = suggestCombinedSplit(<CombinedLoanDue>[c, a, b, z], rs(25000));
      expect(s, {
        'a': rs(10000),
        'b': rs(15000),
        'c': Money.zero,
        'z': Money.zero,
      });
      expect(combinedUnassigned(rs(25000), s), Money.zero);
    });

    test('short: ties on the oldest date go by loan number', () {
      final x = loan('x', 9, dueRs: 5000, oldest: d(2026, 12, 1));
      final y = loan('y', 2, dueRs: 5000, oldest: d(2026, 12, 1));
      final n1 = loan('n1', 8, dueRs: 5000);
      final n2 = loan('n2', 3, dueRs: 5000);
      expect(
        suggestCombinedSplit(<CombinedLoanDue>[n1, x, n2, y], rs(12000)),
        {'n1': Money.zero, 'x': rs(5000), 'n2': rs(2000), 'y': rs(5000)},
      );
    });

    test('extra: each loan its dueNow, the rest unassigned', () {
      final s = suggestCombinedSplit(<CombinedLoanDue>[a, b, c], rs(50000));
      expect(s, {'a': rs(20000), 'b': rs(15000), 'c': rs(10000)});
      expect(combinedUnassigned(rs(50000), s), rs(5000));
    });

    test('total ≤ 0: every loan zero', () {
      for (final t in <Money>[Money.zero, rs(-100)]) {
        expect(suggestCombinedSplit(<CombinedLoanDue>[a, b], t), {
          'a': Money.zero,
          'b': Money.zero,
        });
      }
    });

    test('combinedUnassigned may be negative', () {
      expect(combinedUnassigned(rs(100), {'a': rs(150)}), rs(-50));
    });
  });

  group('validateCombinedSplit', () {
    final a = loan('a', 4, dueRs: 20000, capRs: 30000);
    final b = loan('b', 5, dueRs: 15000, capRs: 20000);
    final loans = <CombinedLoanDue>[a, b];

    test('a valid split has no errors', () {
      expect(
        validateCombinedSplit(loans, rs(35000), {
          'a': rs(20000),
          'b': rs(15000),
        }),
        isEmpty,
      );
    });

    test('total 0: amount error and nothing assigned', () {
      expect(validateCombinedSplit(loans, Money.zero, const {}), [
        const ValidationError(
          LedgerFields.amount,
          'Amount must be more than ₹0.',
        ),
        const ValidationError(
          LedgerFields.combinedSplit,
          'Assign the amount to at least one loan',
        ),
      ]);
    });

    test('total above Σ caps', () {
      expect(
        validateCombinedSplit(loans, rs(60000), {
          'a': rs(30000),
          'b': rs(30000),
        }),
        [
          const ValidationError(
            LedgerFields.amount,
            'More than the total outstanding ₹50,000',
          ),
          ValidationError(
            LedgerFields.combinedShare('b'),
            "More than this loan's outstanding ₹20,000",
          ),
        ],
      );
    });

    test('a share above its cap', () {
      expect(
        validateCombinedSplit(loans, rs(35000), {
          'a': rs(35000),
          'b': Money.zero,
        }),
        [
          const ValidationError(
            'combinedShare.a',
            "More than this loan's outstanding ₹30,000",
          ),
        ],
      );
    });

    test('a negative share', () {
      expect(
        validateCombinedSplit(loans, rs(10000), {
          'a': rs(15000),
          'b': rs(-5000),
        }),
        [const ValidationError('combinedShare.b', 'Share cannot be negative')],
      );
    });

    test('Σ shares below the total', () {
      expect(validateCombinedSplit(loans, rs(35000), {'a': rs(20000)}), [
        const ValidationError(
          LedgerFields.combinedSplit,
          '₹15,000 still to assign',
        ),
      ]);
    });

    test('Σ shares above the total', () {
      expect(
        validateCombinedSplit(loans, rs(30000), {
          'a': rs(20000),
          'b': rs(15000),
        }),
        [
          const ValidationError(
            LedgerFields.combinedSplit,
            'Shares exceed the amount by ₹5,000',
          ),
        ],
      );
    });

    test('all shares zero', () {
      expect(
        validateCombinedSplit(loans, rs(1000), {
          'a': Money.zero,
          'b': Money.zero,
        }),
        [
          const ValidationError(
            LedgerFields.combinedSplit,
            '₹1,000 still to assign',
          ),
          const ValidationError(
            LedgerFields.combinedSplit,
            'Assign the amount to at least one loan',
          ),
        ],
      );
    });
  });

  group('combinedReceiptText', () {
    test('lists each loan, marks a closing one, and totals', () {
      expect(
        combinedReceiptText(
          borrowerName: 'Anita',
          paidOn: const CivilDate(2026, 12, 16),
          mode: PaymentMode.cash,
          parts: <CombinedReceiptPart>[
            CombinedReceiptPart(
              loanName: defaultLoanName(4, rs(150000)),
              amount: rs(20000),
            ),
            CombinedReceiptPart(
              loanName: defaultLoanName(5, rs(50000)),
              amount: rs(15000),
              closes: true,
            ),
          ],
        ),
        'Payment received from Anita · 16 Dec 2026 · Cash\n'
        'Loan #04 · ₹1,50,000: ₹20,000\n'
        'Loan #05 · ₹50,000: ₹15,000 (closed)\n'
        'Total ₹35,000',
      );
    });

    test('mode labels', () {
      String first(PaymentMode m) => combinedReceiptText(
        borrowerName: 'Ravi',
        paidOn: const CivilDate(2026, 12, 1),
        mode: m,
        parts: const <CombinedReceiptPart>[],
      ).split('\n').first;
      expect(first(PaymentMode.upi), endsWith(' · UPI'));
      expect(first(PaymentMode.bank), endsWith(' · Bank'));
    });
  });
}
