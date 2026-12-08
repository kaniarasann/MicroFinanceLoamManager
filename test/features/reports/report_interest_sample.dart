import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_builder.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';

import '../../domain/ledger/interest_fixtures.dart' as il;
import '../../domain/reports/report_fixtures.dart';
import 'report_sample.dart';

/// The November sample (every upfront row kind) plus two interest loans
/// (Sprint 11d renderer parity):
/// - #40: the Section 1 reference loan shifted to November (first due Mon
///   9 Nov): ₹200 on 9 Nov, ₹400 on 16 Nov, ₹500 on 30 Nov → ₹792
///   interest, ₹308 principal.
/// - #41: 9 Nov missed and waived on 12 Nov (₹200), 16 Nov added to
///   principal on 18 Nov (₹200), then settled by an early-closure waiver on
///   27 Nov.
ReportData interestSampleData() {
  final loan40 = il.interestLoan(
    id: 'ci1',
    loanNo: 40,
    firstDue: il.day(2026, 11, 9),
    disbursedOn: il.day(2026, 11, 2),
  );
  final loan41 = il.interestLoan(
    id: 'ci2',
    loanNo: 41,
    firstDue: il.day(2026, 11, 9),
    disbursedOn: il.day(2026, 11, 2),
  );
  final history = <LedgerTransaction>[
    il.itx('ip1', 200, il.day(2026, 11, 9), contractId: 'ci1'),
    il.itx('ip2', 400, il.day(2026, 11, 16), contractId: 'ci1'),
    il.itx('ip3', 500, il.day(2026, 11, 30), contractId: 'ci1'),
    il.itx(
      'iw1',
      10600,
      il.day(2026, 11, 27),
      type: TxType.waiver,
      contractId: 'ci2',
    ),
  ];
  final events = <ContractEvent>[
    il.iev(
      'ie1',
      ContractEventType.interestWaive,
      il.noonIst(il.day(2026, 11, 12)),
      period: il.day(2026, 11, 9),
      contractId: 'ci2',
    ),
    il.iev(
      'ie2',
      ContractEventType.interestCapitalise,
      il.noonIst(il.day(2026, 11, 18)),
      period: il.day(2026, 11, 16),
      contractId: 'ci2',
    ),
  ];
  final base = sampleData();
  return ReportData(
    transactions: <LedgerTransaction>[...base.transactions, ...history],
    createdContracts: base.createdContracts,
    cancelledContracts: base.cancelledContracts,
    transactionAttachments: base.transactionAttachments,
    interestLoans: <Contract>[loan40, loan41],
    interestTransactions: history,
    contractEvents: events,
  );
}

ReportModel interestSampleModel() => buildReport(
  data: interestSampleData(),
  range: november,
  sections: ReportSection.defaults,
  meta: testMeta,
  namesByUid: const <String, String>{'u-kani': 'Kani'},
);
