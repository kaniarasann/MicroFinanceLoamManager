// Full-regression tester (2026-12-17): a tenure loan behaves like any
// upfront loan downstream (projection, overdue, auto-extension, combined
// payment dues). ₹1,50,000 at ₹20,000 weekly, tenure 7: six ₹20,000 rows
// from Tue 31 Oct 2023 and a ₹30,000 last row on Tue 12 Dec 2023.
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../ledger_fixtures.dart';

void main() {
  final c = makeContract(
    sanctioned: rs(150000),
    installment: rs(20000),
    upfrontInput: 1500000,
  ).copyWith(baseInstallmentCount: 7);
  final inst =
      generateSchedule(
            sanctioned: c.sanctioned,
            installmentAmount: c.installmentAmount,
            frequency: c.frequency,
            firstDueDate: c.firstDueDate,
            preferredWeekday: c.preferredWeekday,
            tenure: 7,
          )
          .map(
            (PlannedInstallment p) =>
                installment(c, p.seq, p.dueDate, p.amount),
          )
          .toList();

  List<LedgerTransaction> weekly(int n) => <LedgerTransaction>[
    for (var i = 0; i < n; i++)
      tx('c1', rs(20000), d(2023, 10, 31).addDays(7 * i)),
  ];

  test('on time: the ₹30,000 last row is due on 12 Dec; nothing overdue, '
      'no extension rows, maturity on the last row', () {
    final p = project(c, weekly(6), d(2023, 12, 12), installments: inst);
    expect(p.outstanding, rs(30000));
    expect(p.overdueAmount, Money.zero);
    expect(p.cyclesTotal, 7);
    expect(p.maturityDate, d(2023, 12, 12));
    expect(p.extensionRows, isEmpty);
    expect(p.nextDue!.due, rs(30000));
    expect(p.nextDue!.status, RowStatus.dueToday);
  });

  test('paying the ₹30,000 last row settles the loan', () {
    final p = project(
      c,
      <LedgerTransaction>[...weekly(6), tx('c1', rs(30000), d(2023, 12, 12))],
      d(2023, 12, 12),
      installments: inst,
    );
    expect(p.isSettled, isTrue);
    expect(p.cyclesPaid, 7);
  });

  test('missed rows: overdue counts the larger last row and the shortfall '
      'is auto-extended (computed) in instalment-sized rows', () {
    final p = project(c, weekly(5), d(2023, 12, 26), installments: inst);
    expect(p.outstanding, rs(50000));
    expect(p.overdueAmount, rs(50000)); // ₹20,000 (5 Dec) + ₹30,000 (12 Dec)
    final ext = p.extensionRows.toList();
    expect(ext.map((ProjectedRow r) => r.due), <Money>[
      rs(20000),
      rs(20000),
      rs(10000),
    ]);
    expect(Money.sum(ext.map((ProjectedRow r) => r.due)), rs(50000));
    expect(p.maturityDate, d(2024, 1, 9));
  });

  test('combined payment due now and cap on a tenure loan', () {
    final due = combinedLoanDueFor(
      contract: c,
      installments: inst,
      transactions: weekly(5),
      events: const <ContractEvent>[],
      paidOn: d(2023, 12, 12),
    );
    expect(due.dueNow, rs(50000)); // 5 Dec overdue + the ₹30,000 due today
    expect(due.cap, rs(50000));
    expect(due.oldestDueDate, d(2023, 12, 5));
  });
}
