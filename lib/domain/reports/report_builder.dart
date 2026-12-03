import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../ledger/tx_order.dart';
import '../models/attachment.dart';
import '../models/contract.dart';
import '../models/enums.dart';
import '../models/ledger_transaction.dart';
import 'report_model.dart';
import 'report_range.dart';

/// Placeholder for a missing name or reason.
const String reportPlaceholder = '—';

/// Builds a [ReportModel] from the rows read for [range] (Sprint 9d,
/// Section 2 §6). Pure: the preview, the PDF and the Excel file all come
/// from its output, so their totals match.
///
/// Rules:
/// - **Collections:** Σ payment − Σ reversal of a payment, by `mode` (which
///   reversals copy) and by IST day. Onboarding-origin cash dated in the
///   range is included and also totalled apart. Rollover settlements and
///   waivers are not cash; waivers are listed on their own. A reversal whose
///   original was not read counts as a payment reversal when it has a mode
///   (payments always carry one; waivers never do), the same rule as the
///   dashboard.
/// - **Disbursed:** Σ disbursement transactions in the range, excluding
///   cancelled loans. Onboarded loans therefore count on their original
///   disbursement date.
/// - **Loans created:** loans entered in the range, split new / onboarded /
///   rollover; cancelled ones are flagged and left out of the counts.
/// - **Rollovers:** settlements in the range, with the new loan's number
///   and cash.
/// - **Cancelled:** loans whose cancellation (`closedAt`) falls in the range.
/// - **Overdue:** [overdue] as given, only when that section is on.
/// - **Attachments:** each itemised payment or reversal carries the number
///   of not-removed transaction attachments whose `txId` is its own id
///   (Q4). Counts only; no money total changes.
///
/// [ReportSection.summary] is always included. Rows outside [range] and
/// duplicate ids are ignored.
ReportModel buildReport({
  required ReportData data,
  required ReportRange range,
  required Set<ReportSection> sections,
  required ReportMeta meta,
  Map<String, String> namesByUid = const <String, String>{},
  OverdueSnapshot? overdue,
}) {
  final txs = <String, LedgerTransaction>{
    for (final t in data.transactions)
      if (range.contains(t.paidOn)) t.id: t,
  }.values.toList()..sort(compareTxChronological);
  final typeById = <String, TxType>{for (final t in txs) t.id: t.type};
  final cancelledIds = <String>{for (final c in data.cancelledContracts) c.id};
  final contractsById = <String, Contract>{
    for (final c in data.createdContracts) c.id: c,
    for (final c in data.cancelledContracts) c.id: c,
  };
  final attachmentsByTx = countTransactionAttachments(
    data.transactionAttachments,
  );
  final disbursementByContract = <String, LedgerTransaction>{
    for (final t in txs)
      if (t.type == TxType.disbursement) t.contractId: t,
  };

  // ---------------------------------------------------------- money rows
  final modes = <PaymentMode?, _ModeAcc>{
    // Report order: cash, UPI, bank; "Not recorded" is added on use.
    for (final m in _modeOrder) m: _ModeAcc(),
  };
  final days = <CivilDate, _DayAcc>{};
  final items = <CollectionItem>[];
  final waivers = <WaiverRow>[];
  final disbursements = <DisbursementRow>[];
  final rollovers = <RolloverRow>[];
  var onboardingCash = 0;

  for (final t in txs) {
    switch (t.type) {
      case TxType.payment:
        _addCash(t, modes, days, items, attachmentsByTx, payment: true);
        if (t.isOnboarding) onboardingCash += t.amount.paise;
      case TxType.reversal:
        final original = t.reversesTxId == null
            ? null
            : typeById[t.reversesTxId];
        final isPayment =
            original == TxType.payment || (original == null && t.mode != null);
        final isWaiver =
            original == TxType.waiver || (original == null && t.mode == null);
        if (isPayment) {
          _addCash(t, modes, days, items, attachmentsByTx, payment: false);
          if (t.isOnboarding) onboardingCash -= t.amount.paise;
        } else if (isWaiver) {
          waivers.add(_waiver(t, -t.amount.paise));
        }
      case TxType.waiver:
        waivers.add(_waiver(t, t.amount.paise));
      case TxType.disbursement:
        if (!cancelledIds.contains(t.contractId)) {
          disbursements.add(
            DisbursementRow(
              date: t.paidOn,
              loanNo: t.loanNo,
              borrowerName: t.borrowerName,
              kind: t.isOnboarding
                  ? ReportLoanKind.onboarded
                  : t.relatedContractId != null
                  ? ReportLoanKind.rollover
                  : ReportLoanKind.standard,
              amount: t.amount,
              recordedBy: t.recordedByName,
            ),
          );
        }
      case TxType.rolloverSettlement:
        final newId = t.relatedContractId;
        final newLoan = newId == null ? null : contractsById[newId];
        final newCash = newId == null ? null : disbursementByContract[newId];
        rollovers.add(
          RolloverRow(
            date: t.paidOn,
            oldLoanNo: t.loanNo,
            newLoanNo: newLoan?.loanNo ?? newCash?.loanNo,
            borrowerName: t.borrowerName,
            settled: t.amount,
            netCash: newCash?.amount ?? Money.zero,
            recordedBy: t.recordedByName,
          ),
        );
      case TxType.reschedule:
        break;
    }
  }

  // ---------------------------------------------------------- loans
  final created = <CreatedLoanRow>[];
  for (final c in data.createdContracts) {
    final date = istCivilDateOf(c.createdAt);
    if (!range.contains(date)) continue;
    created.add(
      CreatedLoanRow(
        date: date,
        loanNo: c.loanNo,
        borrowerName: c.borrowerName,
        kind: ReportLoanKind.of(c),
        sanctioned: c.sanctioned,
        upfront: c.upfront,
        netDisbursed: c.netDisbursed,
        disbursedOn: c.disbursedOn,
        createdBy:
            namesByUid[c.createdBy] ??
            disbursementByContract[c.id]?.recordedByName ??
            reportPlaceholder,
        cancelled: c.status == ContractStatus.cancelled,
      ),
    );
  }
  created.sort(
    (CreatedLoanRow a, CreatedLoanRow b) =>
        _byDateThenLoan(a.date, a.loanNo, b.date, b.loanNo),
  );

  final cancelled = <CancelledRow>[];
  for (final c in data.cancelledContracts) {
    final date = istCivilDateOf(c.closedAt ?? c.updatedAt);
    if (!range.contains(date)) continue;
    cancelled.add(
      CancelledRow(
        date: date,
        loanNo: c.loanNo,
        borrowerName: c.borrowerName,
        sanctioned: c.sanctioned,
        reason: c.cancelledReason ?? reportPlaceholder,
        cancelledBy: c.cancelledByName ?? reportPlaceholder,
        onboarded: c.isOnboarded,
      ),
    );
  }
  cancelled.sort(
    (CancelledRow a, CancelledRow b) =>
        _byDateThenLoan(a.date, a.loanNo, b.date, b.loanNo),
  );

  // ---------------------------------------------------------- totals
  final modeTotals = <ModeTotal>[
    for (final e in modes.entries)
      ModeTotal(
        mode: e.key,
        paymentCount: e.value.payments,
        reversalCount: e.value.reversals,
        gross: Money(e.value.gross),
        reversed: Money(e.value.reversed),
      ),
  ];
  final dayTotals = <DayTotal>[
    for (final e in days.entries)
      DayTotal(
        date: e.key,
        paymentCount: e.value.payments,
        gross: Money(e.value.gross),
        reversed: Money(e.value.reversed),
        attachmentCount: e.value.attachments,
      ),
  ]..sort((DayTotal a, DayTotal b) => a.date.compareTo(b.date));

  final counted = created.where((CreatedLoanRow r) => !r.cancelled);
  int countKind(ReportLoanKind k) =>
      counted.where((CreatedLoanRow r) => r.kind == k).length;

  final summary = ReportSummary(
    loansCreated: counted.length,
    newLoans: countKind(ReportLoanKind.standard),
    onboardedLoans: countKind(ReportLoanKind.onboarded),
    rolloverLoans: countKind(ReportLoanKind.rollover),
    cancelledCreated: created.length - counted.length,
    disbursed: Money.sum(disbursements.map((DisbursementRow d) => d.amount)),
    disbursementCount: disbursements.length,
    collected: Money.sum(modeTotals.map((ModeTotal m) => m.net)),
    paymentCount: modeTotals.fold(
      0,
      (int a, ModeTotal m) => a + m.paymentCount,
    ),
    reversed: Money.sum(modeTotals.map((ModeTotal m) => m.reversed)),
    reversalCount: modeTotals.fold(
      0,
      (int a, ModeTotal m) => a + m.reversalCount,
    ),
    onboardingCash: Money(onboardingCash),
    waived: Money.sum(waivers.map((WaiverRow w) => w.amount)),
    rolloverCount: rollovers.length,
    rolloverSettled: Money.sum(rollovers.map((RolloverRow r) => r.settled)),
    rolloverNetCash: Money.sum(rollovers.map((RolloverRow r) => r.netCash)),
    cancelledCount: cancelled.length,
  );

  final included = <ReportSection>{ReportSection.summary, ...sections};
  return ReportModel(
    range: range,
    sections: Set<ReportSection>.unmodifiable(included),
    meta: meta,
    complete: data.complete,
    summary: summary,
    loansCreated: List<CreatedLoanRow>.unmodifiable(created),
    disbursements: List<DisbursementRow>.unmodifiable(disbursements),
    collectionsByMode: List<ModeTotal>.unmodifiable(modeTotals),
    collectionsByDay: List<DayTotal>.unmodifiable(dayTotals),
    collectionItems: List<CollectionItem>.unmodifiable(items),
    waivers: List<WaiverRow>.unmodifiable(waivers),
    rollovers: List<RolloverRow>.unmodifiable(rollovers),
    cancelled: List<CancelledRow>.unmodifiable(cancelled),
    overdue: included.contains(ReportSection.overdue) ? overdue : null,
  );
}

/// Active transaction attachments per `txId` (the Q4 rows). Removed ones
/// and non-transaction parents are skipped; a duplicate id counts once.
Map<String, int> countTransactionAttachments(Iterable<Attachment> rows) {
  final seen = <String>{};
  final counts = <String, int>{};
  for (final a in rows) {
    if (a.removed || a.parentKind != AttachmentParentKind.transaction) {
      continue;
    }
    if (!seen.add(a.id)) continue;
    final txId = a.txId ?? a.parentId;
    counts[txId] = (counts[txId] ?? 0) + 1;
  }
  return counts;
}

int _byDateThenLoan(CivilDate ad, int an, CivilDate bd, int bn) {
  final byDate = ad.compareTo(bd);
  return byDate != 0 ? byDate : an.compareTo(bn);
}

const List<PaymentMode> _modeOrder = <PaymentMode>[
  PaymentMode.cash,
  PaymentMode.upi,
  PaymentMode.bank,
];

/// Adds one cash entry: a payment, or a reversal of one.
void _addCash(
  LedgerTransaction t,
  Map<PaymentMode?, _ModeAcc> modes,
  Map<CivilDate, _DayAcc> days,
  List<CollectionItem> items,
  Map<String, int> attachmentsByTx, {
  required bool payment,
}) {
  final mode = modes.putIfAbsent(t.mode, _ModeAcc.new);
  final day = days.putIfAbsent(t.paidOn, _DayAcc.new);
  final amount = t.amount.paise;
  final files = attachmentsByTx[t.id] ?? 0;
  day.attachments += files;
  if (payment) {
    mode
      ..payments += 1
      ..gross += amount;
    day
      ..payments += 1
      ..gross += amount;
  } else {
    mode
      ..reversals += 1
      ..reversed += amount;
    day.reversed += amount;
  }
  items.add(
    CollectionItem(
      date: t.paidOn,
      loanNo: t.loanNo,
      borrowerName: t.borrowerName,
      kind: payment ? CollectionItemKind.payment : CollectionItemKind.reversal,
      mode: t.mode,
      amount: Money(payment ? amount : -amount),
      recordedBy: t.recordedByName,
      onboarding: t.isOnboarding,
      attachmentCount: files,
    ),
  );
}

WaiverRow _waiver(LedgerTransaction t, int signed) => WaiverRow(
  date: t.paidOn,
  loanNo: t.loanNo,
  borrowerName: t.borrowerName,
  amount: Money(signed),
  recordedBy: t.recordedByName,
);

final class _ModeAcc {
  int payments = 0;
  int reversals = 0;
  int gross = 0;
  int reversed = 0;
}

final class _DayAcc {
  int payments = 0;
  int attachments = 0;
  int gross = 0;
  int reversed = 0;
}
