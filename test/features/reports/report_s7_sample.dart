import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/portfolio_metrics.dart'
    show PromisedLoan;
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';

import '../../domain/ledger/promise_fixtures.dart';
import 'report_sample.dart';

// Sprint 7 Task 16: a November report with the Sprint 7 rows (itemised
// lines, promises, the Promised group) on top of [sampleModel].

const CivilDate s7Nov5 = CivilDate(2026, 11, 5);
const CivilDate s7Nov6 = CivilDate(2026, 11, 6);

/// An itemised line on [date] at 10:[minute] IST.
CollectionLineRow s7Line(
  String id, {
  CivilDate date = s7Nov5,
  int minute = 0,
  int amount = 100000,
  bool reversal = false,
  PaymentMode? mode = PaymentMode.upi,
  String? reference = 'UPI4123456789012345',
  String borrower = 'Meena S.',
  String phone = '+919845012890',
}) => CollectionLineRow(
  txId: id,
  date: date,
  dateTime: DateTime(date.year, date.month, date.day, 10, minute % 60),
  ref: shortTxRef(id),
  borrowerName: borrower,
  phoneE164: phone,
  loanNo: 24,
  kind: ContractKind.upfront,
  mode: mode,
  reference: reference,
  amount: Money(reversal ? -amount : amount),
  recordedBy: 'Kani',
  isReversal: reversal,
  onboarding: false,
);

PromiseRow s7Promise(String id, PromiseOutcome outcome) => PromiseRow(
  promiseId: id,
  contractId: 'c1',
  recordedOn: s7Nov5,
  borrowerName: 'Meena S.',
  phoneE164: '+919845012890',
  loanNo: 24,
  promisedOn: const CivilDate(2026, 11, 9),
  amount: const Money(500000),
  reason: 'Not at home',
  recordedBy: 'Suresh',
  outcome: outcome,
  collected: outcome == PromiseOutcome.kept ? const Money(500000) : Money.zero,
);

final PromisedLoan s7PromisedLoan = PromisedLoan(
  contractId: 'c2',
  borrowerId: 'b-c2',
  borrowerName: 'Kavitha Rani',
  borrowerPhoneE164: '+919900011122',
  loanNo: 26,
  frequency: Frequency.weekly,
  isInterest: false,
  promise: promiseDoc(
    'p-held',
    contractId: 'c2',
    amount: const Money(300000),
    recordedOn: const CivilDate(2026, 11, 28),
    promisedOn: const CivilDate(2026, 12, 2),
  ),
  promisedOn: const CivilDate(2026, 12, 2),
  held: const Money(300000),
  heldOverdue: const Money(300000),
  toCollect: const Money(300000),
  heldOverdueRows: 1,
  daysOverdue: 4,
  oldestDueDate: const CivilDate(2026, 11, 26),
);

/// [sampleModel] with every section on, the given itemised [lines]
/// (default: 2 payments on 5 Nov, a payment and its reversal on 6 Nov),
/// one promise per outcome, a Promised loan, due per day and [dueFrom].
ReportModel s7Model({
  List<CollectionLineRow>? lines,
  List<PromiseRow>? promises,
  CivilDate? dueFrom,
  Set<ReportSection>? sections,
}) {
  final b = sampleModel();
  return ReportModel(
    range: b.range,
    sections:
        sections ??
        <ReportSection>{...ReportSection.recommended, ReportSection.overdue},
    meta: b.meta,
    complete: b.complete,
    summary: b.summary,
    loansCreated: b.loansCreated,
    disbursements: b.disbursements,
    collectionsByMode: b.collectionsByMode,
    collectionsByDay: b.collectionsByDay,
    collectionItems: b.collectionItems,
    waivers: b.waivers,
    rollovers: b.rollovers,
    cancelled: b.cancelled,
    overdue: OverdueSnapshot(
      asOf: const CivilDate(2026, 11, 30),
      loans: b.overdue!.loans,
      promised: <PromisedLoan>[s7PromisedLoan],
    ),
    interestActions: b.interestActions,
    collectionLines:
        lines ??
        <CollectionLineRow>[
          s7Line('aaaa1111-0000', minute: 5),
          s7Line(
            'bbbb2222-0000',
            minute: 30,
            mode: PaymentMode.cash,
            reference: null,
          ),
          s7Line('cccc3333-0000', date: s7Nov6, amount: 200000),
          s7Line(
            'dddd4444-0000',
            date: s7Nov6,
            minute: 45,
            amount: 200000,
            reversal: true,
          ),
        ],
    promises:
        promises ??
        <PromiseRow>[
          s7Promise('k', PromiseOutcome.kept),
          s7Promise('b', PromiseOutcome.broken),
          s7Promise('o', PromiseOutcome.open),
          s7Promise('w', PromiseOutcome.withdrawn),
        ],
    dueByDay: <CivilDate, Money>{
      s7Nov5: const Money(20000000),
      s7Nov6: const Money(5000000),
    },
    dueReliableFrom: dueFrom,
  );
}

/// [count] itemised lines spread over November.
List<CollectionLineRow> s7ManyLines(int count) => <CollectionLineRow>[
  for (var i = 0; i < count; i++)
    s7Line(
      'line-$i',
      date: CivilDate(2026, 11, 1 + i % 30),
      minute: i,
      borrower: 'Borrower $i',
    ),
];
