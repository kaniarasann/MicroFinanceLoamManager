import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

/// Rupees → Money.
Money r(int rupees) => Money.fromRupees(rupees);

CivilDate day(int y, int m, int d) => CivilDate(y, m, d);

final DateTime _created = DateTime.utc(2026, 11, 30);

/// An interest loan: ₹10,000 at 2% a week, open-ended, disbursed Mon 30 Nov
/// 2026, first due Mon 7 Dec 2026 (the Section 1 reference loan).
Contract interestLoan({
  String id = 'c1',
  int loanNo = 1,
  int sanctionedRs = 10000,
  int? rateBps = 200,
  RepaymentStyle style = RepaymentStyle.openEnded,
  int? principalPerPeriodRs,
  Frequency frequency = Frequency.weekly,
  int? weekday = 1,
  int? monthDay,
  List<int>? monthDays,
  int? everyNWeeks,
  CivilDate? firstDue,
  CivilDate? disbursedOn,
  ContractStatus status = ContractStatus.active,
  Money? totalPaid,
}) => Contract(
  id: id,
  borrowerId: 'b-$id',
  borrowerName: 'Ravi Kumar',
  borrowerPhoneE164: '+919845012890',
  loanNo: loanNo,
  status: status,
  kind: ContractKind.interest,
  interestRateBps: rateBps,
  repaymentStyle: style,
  principalPerPeriod: principalPerPeriodRs == null
      ? null
      : r(principalPerPeriodRs),
  sanctioned: r(sanctionedRs),
  upfrontMode: UpfrontMode.flat,
  upfrontInput: 0,
  upfront: Money.zero,
  netDisbursed: r(sanctionedRs),
  frequency: frequency,
  preferredWeekday: weekday,
  preferredMonthDay: monthDay,
  scheduleMonthDays: monthDays,
  everyNWeeks: everyNWeeks,
  installmentAmount: r(200),
  baseInstallmentCount: 0,
  firstDueDate: firstDue ?? day(2026, 12, 7),
  disbursedOn: disbursedOn ?? day(2026, 11, 30),
  totalPaid: totalPaid ?? Money.zero,
  createdBy: 'uid-owner',
  createdAt: _created,
  updatedAt: _created,
);

/// A transaction recorded at [at] (default 12:00 IST on [on]).
LedgerTransaction itx(
  String id,
  int rupees,
  CivilDate on, {
  TxType type = TxType.payment,
  DateTime? at,
  String? reverses,
  String contractId = 'c1',
  int? paise,
}) => LedgerTransaction(
  id: id,
  contractId: contractId,
  borrowerId: 'b-$contractId',
  borrowerName: 'Ravi Kumar',
  loanNo: 1,
  type: type,
  amount: paise == null ? r(rupees) : Money(paise),
  paidOn: on,
  reversesTxId: reverses,
  mode: type == TxType.payment || type == TxType.reversal
      ? PaymentMode.cash
      : null,
  recordedBy: 'uid-col',
  recordedByName: 'Suresh',
  clientRecordedAt: at ?? DateTime.utc(on.year, on.month, on.day, 6, 30),
  deviceId: 'dev',
);

/// An owner event recorded at [at] (a UTC instant).
ContractEvent iev(
  String id,
  ContractEventType type,
  DateTime at, {
  CivilDate? period,
  CivilDate? from,
  int? before,
  int? after,
  String? reverses,
  String contractId = 'c1',
  String? note,
}) => ContractEvent(
  id: id,
  contractId: contractId,
  borrowerId: 'b-$contractId',
  type: type,
  periodDueDate: period,
  effectiveFrom: from,
  rateBpsBefore: before,
  rateBpsAfter: after,
  reversesEventId: reverses,
  reason: 'Negotiated',
  note: note,
  activityId: 'a-$id',
  recordedBy: 'uid-owner',
  recordedByName: 'Kani',
  clientRecordedAt: at,
  deviceId: 'dev',
);

/// 12:00 IST on [d] as a UTC instant.
DateTime noonIst(CivilDate d) => DateTime.utc(d.year, d.month, d.day, 6, 30);

InterestProjection replay(
  Contract c,
  List<LedgerTransaction> txs,
  CivilDate today, [
  List<ContractEvent> events = const <ContractEvent>[],
]) => projectInterestLoan(
  contract: c,
  transactions: txs,
  events: events,
  today: today,
);

/// The reference payments: 7 Dec ₹200, 14 Dec ₹400, 21 Dec missed,
/// 28 Dec ₹500.
List<LedgerTransaction> referencePayments({bool withLast = true}) =>
    <LedgerTransaction>[
      itx('p1', 200, day(2026, 12, 7)),
      itx('p2', 400, day(2026, 12, 14)),
      if (withLast) itx('p4', 500, day(2026, 12, 28)),
    ];
