import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/overdue_tracker.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_builder.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/core/money/money.dart';

import '../../domain/reports/report_fixtures.dart';

/// A November report with every kind of row (Sprint 9d exporter and
/// screen tests).
ReportData sampleData({bool complete = true, int extraLoans = 0}) {
  const n3 = CivilDate(2026, 11, 3);
  const n5 = CivilDate(2026, 11, 5);
  const n6 = CivilDate(2026, 11, 6);
  return ReportData(
    complete: complete,
    transactions: <LedgerTransaction>[
      tx(
        'd1',
        type: TxType.disbursement,
        amount: 4500000,
        on: n3,
        contractId: 'c1',
        loanNo: 24,
      ),
      tx(
        'd2',
        type: TxType.disbursement,
        amount: 8000000,
        on: n5,
        contractId: 'c2',
        loanNo: 26,
        borrower: 'Kavitha Rani',
        origin: TxOrigin.onboarding,
      ),
      tx(
        'p1',
        type: TxType.payment,
        amount: 11020000,
        on: n5,
        mode: PaymentMode.cash,
      ),
      tx(
        'p2',
        type: TxType.payment,
        amount: 6125000,
        on: n5,
        mode: PaymentMode.upi,
      ),
      tx(
        'p3',
        type: TxType.payment,
        amount: 1500000,
        on: n6,
        mode: PaymentMode.bank,
      ),
      tx(
        'p4',
        type: TxType.payment,
        amount: 200000,
        on: n6,
        mode: PaymentMode.cash,
      ),
      tx(
        'r1',
        type: TxType.reversal,
        amount: 200000,
        on: n6,
        mode: PaymentMode.cash,
        reverses: 'p4',
      ),
      tx('w1', type: TxType.waiver, amount: 30000, on: n6),
      tx(
        's1',
        type: TxType.rolloverSettlement,
        amount: 4800000,
        on: n6,
        contractId: 'old',
        loanNo: 7,
        related: 'c3',
      ),
      tx(
        'd3',
        type: TxType.disbursement,
        amount: 600000,
        on: n6,
        contractId: 'c3',
        loanNo: 30,
        related: 'old',
      ),
    ],
    createdContracts: <Contract>[
      contract('c1', loanNo: 24, disbursedOn: n3),
      contract(
        'c2',
        loanNo: 26,
        borrower: 'Kavitha Rani',
        origin: ContractOrigin.onboarded,
        upfront: 0,
        sanctioned: 8000000,
        disbursedOn: const CivilDate(2026, 9, 1),
        createdAt: noonIst(n5),
      ),
      contract('c3', loanNo: 30, rolledOverFrom: 'old', disbursedOn: n6),
      for (var i = 0; i < extraLoans; i++)
        contract(
          'x$i',
          loanNo: 100 + i,
          borrower: 'Borrower $i',
          disbursedOn: n6,
        ),
    ],
    // Q4: p1 has two files (plus a removed one, never returned by Q4 but
    // ignored if it were), the reversal r1 has its own one.
    transactionAttachments: <Attachment>[
      txAttachment('a1', txId: 'p1'),
      txAttachment('a2', txId: 'p1'),
      txAttachment('a3', txId: 'p1', removed: true),
      txAttachment('a4', txId: 'r1'),
    ],
    cancelledContracts: <Contract>[
      contract(
        'c9',
        loanNo: 31,
        borrower: 'Ramesh P.',
        status: ContractStatus.cancelled,
        sanctioned: 2000000,
        closedAt: noonIst(const CivilDate(2026, 11, 21)),
        cancelledReason: 'Duplicate entry, wrong borrower',
        cancelledByName: 'Anita',
      ),
    ],
  );
}

ReportModel sampleModel({
  bool complete = true,
  int extraLoans = 0,
  Set<ReportSection> sections = const <ReportSection>{
    ...ReportSection.defaults,
    ReportSection.overdue,
  },
}) => buildReport(
  data: sampleData(complete: complete, extraLoans: extraLoans),
  range: november,
  sections: sections,
  meta: testMeta,
  namesByUid: const <String, String>{'u-kani': 'Kani'},
  overdue: const OverdueSnapshot(
    asOf: CivilDate(2026, 11, 30),
    loans: <OverdueLoan>[
      OverdueLoan(
        contractId: 'c1',
        borrowerId: 'b1',
        borrowerName: 'Meena S.',
        borrowerPhoneE164: '+919845012890',
        loanNo: 24,
        frequency: Frequency.weekly,
        amount: Money(500000),
        daysOverdue: 9,
        oldestDueDate: CivilDate(2026, 11, 21),
        installmentCount: 1,
      ),
    ],
  ),
);

/// An empty November report.
ReportModel emptyModel() => buildReport(
  data: const ReportData(
    transactions: <LedgerTransaction>[],
    createdContracts: <Contract>[],
    cancelledContracts: <Contract>[],
  ),
  range: november,
  sections: ReportSection.defaults,
  meta: testMeta,
);
