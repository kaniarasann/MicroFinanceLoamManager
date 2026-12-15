import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../ledger/overdue_tracker.dart';
import '../ledger/portfolio_metrics.dart' show PromisedLoan;
import '../models/attachment.dart';
import '../models/contract.dart';
import '../models/contract_event.dart';
import '../models/enums.dart';
import '../models/ledger_transaction.dart';
import '../models/promise.dart';
import 'report_range.dart';

/// The sections a report can include. [summary] is always on.
enum ReportSection {
  summary,
  loansCreated,
  disbursements,
  collections,

  /// One row per payment and reversal, with day subtotals (E-1).
  collectionsItemised,
  rollovers,
  cancelled,

  /// Promises recorded in the range, with their outcome (E-4).
  promises,
  overdue;

  /// The sections on by default: the pre-Sprint 7 set (everything but the
  /// overdue snapshot and the [added] sections). Task 16 switches the
  /// picker to [recommended] together with its "New" marks.
  static const Set<ReportSection> defaults = <ReportSection>{
    summary,
    loansCreated,
    disbursements,
    collections,
    rollovers,
    cancelled,
  };

  /// [defaults] plus the [added] sections (on by default once the picker
  /// shows them).
  static const Set<ReportSection> recommended = <ReportSection>{
    ...defaults,
    ...added,
  };

  /// Sections added in Sprint 7 (the picker marks them "New").
  static const Set<ReportSection> added = <ReportSection>{
    collectionsItemised,
    promises,
  };

  String get label => switch (this) {
    summary => 'Summary totals',
    loansCreated => 'Loans created · new and onboarded',
    disbursements => 'Disbursements',
    collections => 'Collections by mode',
    collectionsItemised => 'Collections · itemised',
    rollovers => 'Rollovers',
    cancelled => 'Cancelled loans with reason',
    promises => 'Promises',
    overdue => 'Overdue snapshot as of today',
  };
}

/// The name and phone of one borrower, for report rows (Q8).
final class ReportBorrower {
  const ReportBorrower({required this.name, required this.phoneE164});

  final String name;

  /// E.164 (`+919845012890`). The renderer formats it (`+91 98450 12890`).
  final String phoneE164;
}

/// The raw rows a report is built from (Section 2 §6, Q1–Q4).
final class ReportData {
  const ReportData({
    required this.transactions,
    required this.createdContracts,
    required this.cancelledContracts,
    this.transactionAttachments = const <Attachment>[],
    this.interestLoans = const <Contract>[],
    this.interestTransactions = const <LedgerTransaction>[],
    this.contractEvents = const <ContractEvent>[],
    this.borrowers = const <String, ReportBorrower>{},
    this.promises = const <Promise>[],
    this.promiseTransactions = const <LedgerTransaction>[],
    this.complete = true,
  });

  /// Q1: every transaction with `paidOn` in the range.
  final List<LedgerTransaction> transactions;

  /// Q2: contracts entered (`createdAt`) in the range, any status.
  final List<Contract> createdContracts;

  /// Q3: every cancelled contract of the company (filtered by date later).
  final List<Contract> cancelledContracts;

  /// Q4: the company's not-removed transaction attachments (metadata only;
  /// addendum 2026-12-02 §5). Counted per `txId` by the builder.
  final List<Attachment> transactionAttachments;

  /// Q5 (Sprint 11d): the interest loans ([ContractKind.interest]) with a
  /// transaction or an owner event in the range. Each is replayed by
  /// `projectInterestLoan` to split its payments into interest and
  /// principal; the split is never read from activity meta.
  final List<Contract> interestLoans;

  /// Q7: every transaction of [interestLoans], any date (the replay needs
  /// the whole history). Merged with [transactions] by id.
  final List<LedgerTransaction> interestTransactions;

  /// Q6: the company's contract events (owner actions on interest loans).
  final List<ContractEvent> contractEvents;

  /// Q8 (Sprint 7): the company's borrowers by id, for phones (E-1..E-4).
  final Map<String, ReportBorrower> borrowers;

  /// Q9: every `promises` doc (promises and withdrawals) recorded on or
  /// after the range's first day. The builder lists the promises recorded
  /// in the range; later docs only feed their outcomes (a withdrawal).
  final List<Promise> promises;

  /// Q10: every transaction of the loans with a promise recorded in the
  /// range that are not already in [interestTransactions], any date, so
  /// each promise's window cash is complete. Merged with the other lists
  /// by id.
  final List<LedgerTransaction> promiseTransactions;

  /// False when the server was unreachable and the rows came from the
  /// phone's cache ("may be incomplete").
  final bool complete;
}

/// Who generated a report, for which company, and when (IST).
final class ReportMeta {
  const ReportMeta({
    required this.companyName,
    required this.generatedBy,
    required this.generatedAt,
  });

  final String companyName;
  final String generatedBy;

  /// Wall-clock IST (from the injectable `Clock`).
  final DateTime generatedAt;
}

/// How a loan entered the ledger.
enum ReportLoanKind {
  /// Created in the app.
  standard,

  /// An existing loan entered with its original dates.
  onboarded,

  /// Created by rolling over an older loan.
  rollover;

  String get label => switch (this) {
    standard => 'New',
    onboarded => 'Onboarded',
    rollover => 'Rollover',
  };

  static ReportLoanKind of(Contract c) {
    if (c.isOnboarded) return onboarded;
    if (c.rolledOverFromContractId != null) return rollover;
    return standard;
  }
}

/// A loan's terms, as the loan rows show them (E-2).
final class LoanTerms {
  const LoanTerms({
    required this.contractKind,
    required this.frequency,
    required this.periodCount,
    required this.firstDueDate,
    this.guarantor,
    this.interestRateBps,
    this.upfrontInterest,
  });

  factory LoanTerms.of(Contract c) {
    final g = c.guarantor?.trim();
    return LoanTerms(
      contractKind: c.kind,
      frequency: c.frequency,
      periodCount: c.baseInstallmentCount,
      firstDueDate: c.firstDueDate,
      guarantor: g == null || g.isEmpty ? null : g,
      interestRateBps: c.isInterest ? c.interestRateBps : null,
      upfrontInterest: c.isInterest ? null : c.upfront,
    );
  }

  /// Upfront or interest per period.
  final ContractKind contractKind;
  final Frequency frequency;

  /// Upfront: the installment count (tenure). Interest: the fixed-style
  /// period count, 0 when open-ended ([isOpenEnded]).
  final int periodCount;
  final CivilDate firstDueDate;

  /// Null when none was entered.
  final String? guarantor;

  /// Interest loans: the initial rate per period in basis points.
  final int? interestRateBps;

  /// Upfront loans: the interest taken up front.
  final Money? upfrontInterest;

  bool get isInterest => contractKind == ContractKind.interest;

  /// An interest loan with no fixed number of periods.
  bool get isOpenEnded => isInterest && periodCount == 0;
}

/// One loan entered in the range.
final class CreatedLoanRow {
  const CreatedLoanRow({
    required this.date,
    required this.loanNo,
    required this.borrowerName,
    required this.kind,
    required this.sanctioned,
    required this.upfront,
    required this.netDisbursed,
    required this.disbursedOn,
    required this.createdBy,
    required this.cancelled,
    required this.borrowerPhoneE164,
    required this.terms,
  });

  /// E.164; formatted by the renderer.
  final String borrowerPhoneE164;

  /// Guarantor, frequency, tenure / periods, rate or upfront interest and
  /// first due date (E-2).
  final LoanTerms terms;

  /// IST date the loan was entered.
  final CivilDate date;
  final int loanNo;
  final String borrowerName;
  final ReportLoanKind kind;
  final Money sanctioned;
  final Money upfront;
  final Money netDisbursed;

  /// The loan's own disbursement date (the original date when onboarded).
  final CivilDate disbursedOn;
  final String createdBy;

  /// Cancelled since: listed, flagged and left out of the totals.
  final bool cancelled;
}

/// One disbursement transaction dated in the range.
final class DisbursementRow {
  const DisbursementRow({
    required this.date,
    required this.loanNo,
    required this.borrowerName,
    required this.kind,
    required this.amount,
    required this.recordedBy,
    required this.borrowerPhoneE164,
    this.terms,
  });

  /// E.164 ('' when the borrower is not among the rows read).
  final String borrowerPhoneE164;

  /// The loan's terms (E-2); null when the loan is not among the rows read
  /// (a loan entered before the range).
  final LoanTerms? terms;

  final CivilDate date;
  final int loanNo;
  final String borrowerName;

  /// New, onboarded (counted on its original date) or the cash of a
  /// rollover.
  final ReportLoanKind kind;
  final Money amount;
  final String recordedBy;
}

/// Collections of one payment mode, net of reversals.
final class ModeTotal {
  const ModeTotal({
    required this.mode,
    required this.paymentCount,
    required this.reversalCount,
    required this.gross,
    required this.reversed,
  });

  /// Null for entries recorded without a mode.
  final PaymentMode? mode;
  final int paymentCount;
  final int reversalCount;

  /// Σ payments.
  final Money gross;

  /// Σ reversals of payments (positive).
  final Money reversed;

  Money get net => gross - reversed;

  String get label => modeLabel(mode);
}

/// "Cash", "UPI", "Bank" or "Not recorded".
String modeLabel(PaymentMode? mode) => switch (mode) {
  PaymentMode.cash => 'Cash',
  PaymentMode.upi => 'UPI',
  PaymentMode.bank => 'Bank',
  null => 'Not recorded',
};

/// Collections on one IST day.
final class DayTotal {
  const DayTotal({
    required this.date,
    required this.paymentCount,
    required this.gross,
    required this.reversed,
    this.attachmentCount = 0,
  });

  final CivilDate date;
  final int paymentCount;
  final Money gross;
  final Money reversed;

  /// Files attached to that day's payments and reversals (a count, not
  /// money).
  final int attachmentCount;

  Money get net => gross - reversed;
}

/// Kind of one itemised collections entry.
enum CollectionItemKind {
  payment,
  reversal;

  String get label => switch (this) {
    payment => 'Payment',
    reversal => 'Reversal',
  };
}

/// One payment or reversal of a payment (the Excel itemised sheet).
final class CollectionItem {
  const CollectionItem({
    required this.date,
    required this.loanNo,
    required this.borrowerName,
    required this.kind,
    required this.mode,
    required this.amount,
    required this.recordedBy,
    required this.onboarding,
    this.attachmentCount = 0,
    this.interest,
    this.principal,
  });

  final CivilDate date;
  final int loanNo;
  final String borrowerName;
  final CollectionItemKind kind;
  final PaymentMode? mode;

  /// Signed: positive for a payment, negative for a reversal.
  final Money amount;
  final String recordedBy;

  /// Written by loan onboarding (past cash dated in the range).
  final bool onboarding;

  /// Active (not removed) files attached to this transaction itself. A
  /// reversal counts its own attachments, not its original's.
  final int attachmentCount;

  /// Interest loans only (null for upfront loans): the interest (regular +
  /// deferred) this payment settled in the replay. Zero for a reversal and
  /// for a payment reversed since (the replay drops both).
  final Money? interest;

  /// Interest loans only: the principal this payment settled.
  final Money? principal;

  /// True when the entry belongs to an interest loan.
  bool get hasSplit => interest != null;
}

/// Short display ref of a transaction id: its first 8 hex digits,
/// uppercased ("3F2A9C1B"). The app has no receipt numbers; the share
/// receipt names the loan and date, so the ref identifies the entry.
String shortTxRef(String txId) {
  final hex = txId.replaceAll('-', '');
  return (hex.length > 8 ? hex.substring(0, 8) : hex).toUpperCase();
}

/// One payment or reversal of a payment in the itemised collections
/// section (E-1).
final class CollectionLineRow {
  const CollectionLineRow({
    required this.txId,
    required this.date,
    required this.dateTime,
    required this.ref,
    required this.borrowerName,
    required this.phoneE164,
    required this.loanNo,
    required this.kind,
    required this.mode,
    required this.reference,
    required this.amount,
    required this.recordedBy,
    required this.isReversal,
    required this.onboarding,
    this.interest,
    this.principal,
  });

  final String txId;

  /// The day it counts on (`paidOn`): the day subtotal it belongs to.
  final CivilDate date;

  /// When it was recorded (`clientRecordedAt`), IST wall clock.
  final DateTime dateTime;

  /// [shortTxRef] of the transaction.
  final String ref;
  final String borrowerName;

  /// E.164 ('' when unknown); formatted by the renderer.
  final String phoneE164;
  final int loanNo;

  /// Upfront or interest loan.
  final ContractKind kind;
  final PaymentMode? mode;

  /// UPI ref / receipt no. typed with the payment; null when none.
  final String? reference;

  /// Signed: positive for a payment, negative for a reversal.
  final Money amount;

  /// Interest loans only: as [CollectionItem.interest] (from the replay).
  final Money? interest;

  /// Interest loans only: as [CollectionItem.principal].
  final Money? principal;
  final String recordedBy;
  final bool isReversal;

  /// Written by loan onboarding (past cash dated in the range).
  final bool onboarding;

  bool get hasSplit => interest != null;
}

/// One day of the itemised collections: its rows and their net subtotal
/// (equal to that day's [DayTotal.net]).
final class CollectionLineDay {
  const CollectionLineDay({required this.date, required this.lines});

  final CivilDate date;
  final List<CollectionLineRow> lines;

  /// Payments − reversals of the day.
  Money get subtotal => Money.sum(lines.map((CollectionLineRow l) => l.amount));

  int get paymentCount =>
      lines.where((CollectionLineRow l) => !l.isReversal).length;

  int get reversalCount => lines.length - paymentCount;
}

/// Outcome label: "Open", "Kept", "Broken" or "Withdrawn".
String promiseOutcomeLabel(PromiseOutcome o) => switch (o) {
  PromiseOutcome.open => 'Open',
  PromiseOutcome.kept => 'Kept',
  PromiseOutcome.broken => 'Broken',
  PromiseOutcome.withdrawn => 'Withdrawn',
};

/// One promise recorded in the range (E-4). The outcome is derived as of
/// the report's day by `promiseOutcomesFor`, never stored.
final class PromiseRow {
  const PromiseRow({
    required this.promiseId,
    required this.contractId,
    required this.recordedOn,
    required this.borrowerName,
    required this.phoneE164,
    required this.loanNo,
    required this.promisedOn,
    required this.amount,
    required this.reason,
    required this.recordedBy,
    required this.outcome,
    required this.collected,
  });

  final String promiseId;
  final String contractId;

  /// IST day it was recorded.
  final CivilDate recordedOn;
  final String borrowerName;

  /// E.164 ('' when unknown); formatted by the renderer.
  final String phoneE164;
  final int loanNo;
  final CivilDate promisedOn;
  final Money amount;

  /// Quick pick and / or free text ("Not at home · back Friday").
  final String reason;
  final String recordedBy;
  final PromiseOutcome outcome;

  /// Net cash collected in the promise's window [recordedOn, promisedOn].
  final Money collected;

  String get outcomeLabel => promiseOutcomeLabel(outcome);
}

/// One early-closure waiver (or its reversal). Not cash.
final class WaiverRow {
  const WaiverRow({
    required this.date,
    required this.loanNo,
    required this.borrowerName,
    required this.amount,
    required this.recordedBy,
    this.interest,
    this.principal,
  });

  final CivilDate date;
  final int loanNo;
  final String borrowerName;

  /// Signed: negative for a reversed waiver.
  final Money amount;
  final String recordedBy;

  /// Interest loans only (null for upfront loans): the interest this
  /// waiver forgave in the replay. Zero for a reversed waiver or its
  /// reversal.
  final Money? interest;

  /// Interest loans only: the principal this waiver forgave.
  final Money? principal;

  bool get hasSplit => interest != null;
}

/// What an owner did with one interest period's unpaid interest.
enum InterestActionKind {
  waived,
  capitalised;

  String get label => switch (this) {
    waived => 'Interest waived',
    capitalised => 'Added to principal',
  };
}

/// One owner action on an interest loan, dated (IST) by when it was
/// recorded, as the replay dates it. Not cash. Deferrals are not listed:
/// deferred interest is still owed and is collected later.
final class InterestActionRow {
  const InterestActionRow({
    required this.date,
    required this.loanNo,
    required this.borrowerName,
    required this.periodDueDate,
    required this.kind,
    required this.amount,
    required this.recordedBy,
  });

  final CivilDate date;
  final int loanNo;
  final String borrowerName;

  /// The period whose unpaid interest was acted on.
  final CivilDate periodDueDate;
  final InterestActionKind kind;

  /// The unpaid interest the replay moved (positive).
  final Money amount;
  final String recordedBy;
}

/// One rollover settled in the range.
final class RolloverRow {
  const RolloverRow({
    required this.date,
    required this.oldLoanNo,
    required this.newLoanNo,
    required this.borrowerName,
    required this.settled,
    required this.netCash,
    required this.recordedBy,
  });

  final CivilDate date;
  final int oldLoanNo;

  /// Null when the new loan is not among the rows read.
  final int? newLoanNo;
  final String borrowerName;

  /// Old outstanding settled by the new loan (not cash).
  final Money settled;

  /// Cash handed over on the new loan (its disbursement).
  final Money netCash;
  final String recordedBy;
}

/// One loan cancelled in the range.
final class CancelledRow {
  const CancelledRow({
    required this.date,
    required this.loanNo,
    required this.borrowerName,
    required this.sanctioned,
    required this.reason,
    required this.cancelledBy,
    required this.onboarded,
  });

  final CivilDate date;
  final int loanNo;
  final String borrowerName;
  final Money sanctioned;
  final String reason;
  final String cancelledBy;
  final bool onboarded;
}

/// The overdue position as of one day (not a range figure).
///
/// Promised dues are separate (E-3): [loans] are the overdue tracker's
/// loans (overdue money an open promise does not cover), [promised] the
/// tracker's Promised group (`PromisedGroup.of`). [total] counts [loans]
/// only, as before.
final class OverdueSnapshot {
  const OverdueSnapshot({
    required this.asOf,
    required this.loans,
    this.promised = const <PromisedLoan>[],
  });

  final CivilDate asOf;
  final List<OverdueLoan> loans;

  /// Loans whose open promise holds overdue money, in promised-date order.
  final List<PromisedLoan> promised;

  Money get total => Money.sum(loans.map((OverdueLoan l) => l.amount));

  /// Σ overdue money the open promises hold (not in [total]).
  Money get promisedTotal =>
      Money.sum(promised.map((PromisedLoan l) => l.heldOverdue));

  /// One row per overdue loan, in tracker order. A loan whose open promise
  /// covers only part of its overdue also shows the promised date and
  /// reason.
  List<OverdueReportRow> get rows {
    final byContract = <String, PromisedLoan>{
      for (final p in promised) p.contractId: p,
    };
    return <OverdueReportRow>[
      for (final l in loans)
        OverdueReportRow(
          contractId: l.contractId,
          borrowerName: l.borrowerName,
          phoneE164: l.borrowerPhoneE164,
          loanNo: l.loanNo,
          isInterest: l.isInterest,
          oldestDueDate: l.oldestDueDate,
          daysOverdue: l.daysOverdue,
          amount: l.amount,
          promisedOn: byContract[l.contractId]?.promisedOn,
          promiseReason: _reasonOf(byContract[l.contractId]),
        ),
    ];
  }

  /// One row per [promised] loan: the overdue money its promise holds.
  List<OverdueReportRow> get promisedRows => <OverdueReportRow>[
    for (final p in promised)
      OverdueReportRow(
        contractId: p.contractId,
        borrowerName: p.borrowerName,
        phoneE164: p.borrowerPhoneE164,
        loanNo: p.loanNo,
        isInterest: p.isInterest,
        oldestDueDate: p.oldestDueDate,
        daysOverdue: p.daysOverdue,
        amount: p.heldOverdue,
        promisedOn: p.promisedOn,
        promiseReason: _reasonOf(p),
      ),
  ];

  static String? _reasonOf(PromisedLoan? p) =>
      p == null ? null : promiseReasonText(p.reasonCode, p.reasonText);
}

/// One loan of the overdue snapshot (E-3).
final class OverdueReportRow {
  const OverdueReportRow({
    required this.contractId,
    required this.borrowerName,
    required this.phoneE164,
    required this.loanNo,
    required this.isInterest,
    required this.oldestDueDate,
    required this.daysOverdue,
    required this.amount,
    this.promisedOn,
    this.promiseReason,
  });

  final String contractId;
  final String borrowerName;

  /// E.164; formatted by the renderer.
  final String phoneE164;
  final int loanNo;
  final bool isInterest;
  final CivilDate oldestDueDate;
  final int daysOverdue;

  /// Overdue (or, in [OverdueSnapshot.promisedRows], promised) amount.
  final Money amount;

  /// The open promise's date and reason, when one is open.
  final CivilDate? promisedOn;
  final String? promiseReason;

  ContractKind get kind =>
      isInterest ? ContractKind.interest : ContractKind.upfront;
}

/// The headline figures (always computed, whatever sections are on).
final class ReportSummary {
  const ReportSummary({
    required this.loansCreated,
    required this.newLoans,
    required this.onboardedLoans,
    required this.rolloverLoans,
    required this.cancelledCreated,
    required this.disbursed,
    required this.disbursementCount,
    required this.collected,
    required this.paymentCount,
    required this.reversed,
    required this.reversalCount,
    required this.onboardingCash,
    required this.waived,
    required this.rolloverCount,
    required this.rolloverSettled,
    required this.rolloverNetCash,
    required this.cancelledCount,
    this.hasInterestLoans = false,
    this.interestCollected = Money.zero,
    this.principalCollected = Money.zero,
    this.interestWaived = Money.zero,
    this.interestCapitalised = Money.zero,
  });

  /// Loans entered in the range, not counting cancelled ones.
  final int loansCreated;
  final int newLoans;
  final int onboardedLoans;
  final int rolloverLoans;

  /// Loans entered in the range and cancelled since (not in the totals).
  final int cancelledCreated;

  /// Σ disbursements dated in the range, excluding cancelled loans.
  final Money disbursed;
  final int disbursementCount;

  /// Payments − reversals of payments dated in the range.
  final Money collected;
  final int paymentCount;

  /// Σ reversals of payments dated in the range (positive).
  final Money reversed;
  final int reversalCount;

  /// The part of [collected] written by loan onboarding.
  final Money onboardingCash;

  /// Early-closure waivers net of their reversals (not cash).
  final Money waived;

  final int rolloverCount;
  final Money rolloverSettled;
  final Money rolloverNetCash;

  /// Loans cancelled in the range.
  final int cancelledCount;

  // Interest loans (Sprint 11d). All zero, and [hasInterestLoans] false,
  // when the range has no interest-loan entry: upfront reports are
  // unchanged.

  /// True when a collection entry, waiver or owner action of an interest
  /// loan is in the range. The renderers show the split only then.
  final bool hasInterestLoans;

  /// Σ [CollectionItem.interest]: interest-loan cash that went to interest
  /// (regular + deferred), per the replay.
  final Money interestCollected;

  /// Σ [CollectionItem.principal]: interest-loan cash that went to
  /// principal.
  final Money principalCollected;

  /// Interest forgiven (not cash): `interestWaive` actions recorded in the
  /// range + the interest share of interest-loan waivers in the range.
  final Money interestWaived;

  /// Interest added to principal (`interestCapitalise`) in the range.
  final Money interestCapitalised;
}

/// A finished report. The on-screen preview, the PDF and the Excel file are
/// all rendered from one instance, so their totals always match.
final class ReportModel {
  const ReportModel({
    required this.range,
    required this.sections,
    required this.meta,
    required this.complete,
    required this.summary,
    required this.loansCreated,
    required this.disbursements,
    required this.collectionsByMode,
    required this.collectionsByDay,
    required this.collectionItems,
    required this.waivers,
    required this.rollovers,
    required this.cancelled,
    required this.overdue,
    this.interestActions = const <InterestActionRow>[],
    this.collectionLines = const <CollectionLineRow>[],
    this.promises = const <PromiseRow>[],
    this.dueByDay = const <CivilDate, Money>{},
    this.dueReliableFrom,
  });

  final ReportRange range;
  final Set<ReportSection> sections;
  final ReportMeta meta;

  /// False when built from cached rows ("may be incomplete").
  final bool complete;
  final ReportSummary summary;
  final List<CreatedLoanRow> loansCreated;
  final List<DisbursementRow> disbursements;
  final List<ModeTotal> collectionsByMode;
  final List<DayTotal> collectionsByDay;
  final List<CollectionItem> collectionItems;
  final List<WaiverRow> waivers;
  final List<RolloverRow> rollovers;
  final List<CancelledRow> cancelled;

  /// Null unless [ReportSection.overdue] is on and a snapshot was given.
  final OverdueSnapshot? overdue;

  /// Interest waived / added to principal by owner actions recorded in the
  /// range (interest loans).
  final List<InterestActionRow> interestActions;

  /// Every payment and payment reversal in the range, by (day, time
  /// recorded, id) (E-1). Σ amount = [ReportSummary.collected].
  final List<CollectionLineRow> collectionLines;

  /// Promises recorded in the range, by (day, time recorded, id) (E-4).
  final List<PromiseRow> promises;

  /// Σ effective due per day of the range, from the ledger projections
  /// (the calendar's "scheduled"), for the daily due-vs-collected chart.
  /// Empty when not supplied.
  final Map<CivilDate, Money> dueByDay;

  /// The first day [dueByDay] is reliable from: due per day comes from the
  /// dashboard ledger, whose closed loans cover only its history window.
  /// Null when due is reliable for the whole range. The daily chart draws
  /// due only from this day (`dailyDueVsCollectedOf`).
  final CivilDate? dueReliableFrom;

  /// [collectionLines] grouped by day, oldest first, each with its
  /// subtotal (equal to the day's [DayTotal.net]).
  List<CollectionLineDay> get collectionLineDays {
    final days = <CivilDate, List<CollectionLineRow>>{};
    for (final l in collectionLines) {
      (days[l.date] ??= <CollectionLineRow>[]).add(l);
    }
    return <CollectionLineDay>[
      for (final e in days.entries)
        CollectionLineDay(
          date: e.key,
          lines: List<CollectionLineRow>.unmodifiable(e.value),
        ),
    ];
  }

  /// Grand total of [collectionLines], net of reversals.
  Money get collectionLinesTotal =>
      Money.sum(collectionLines.map((CollectionLineRow l) => l.amount));

  /// True when the report has interest-loan figures to show.
  bool get hasInterestLoans => summary.hasInterestLoans;

  bool includes(ReportSection s) => sections.contains(s);

  /// The same figures with a new [meta] (e.g. the export time). Every
  /// total is unchanged, so the export matches the preview.
  ReportModel withMeta(ReportMeta meta) => ReportModel(
    range: range,
    sections: sections,
    meta: meta,
    complete: complete,
    summary: summary,
    loansCreated: loansCreated,
    disbursements: disbursements,
    collectionsByMode: collectionsByMode,
    collectionsByDay: collectionsByDay,
    collectionItems: collectionItems,
    waivers: waivers,
    rollovers: rollovers,
    cancelled: cancelled,
    overdue: overdue,
    interestActions: interestActions,
    collectionLines: collectionLines,
    promises: promises,
    dueByDay: dueByDay,
    dueReliableFrom: dueReliableFrom,
  );

  /// Text printed in the report when [complete] is false.
  static const String incompleteNotice =
      'Offline: this report was built from data saved on this phone and may '
      'be incomplete.';
}
