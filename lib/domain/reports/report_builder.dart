import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../ledger/interest_projection.dart';
import '../ledger/overdue_tracker.dart' show promiseReasonText;
import '../ledger/promise_overlay.dart';
import '../ledger/tx_order.dart';
import '../models/attachment.dart';
import '../models/contract.dart';
import '../models/contract_event.dart';
import '../models/enums.dart';
import '../models/ledger_transaction.dart';
import '../models/promise.dart';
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
/// - **Interest loans (Sprint 11d):** each loan in
///   [ReportData.interestLoans] is replayed with `projectInterestLoan`
///   (its whole transaction history and events; never activity meta).
///   Window figures come from the replay's per-item results, so they
///   respect the range exactly like Collected: a payment dated in the
///   range carries its [InterestAllocation] split (interest = regular +
///   deferred), a waiver its forgiven interest / principal, and an
///   `interestWaive` / `interestCapitalise` action counts when it was
///   recorded (IST, as the replay dates it) in the range. A reversal, and
///   a payment or waiver reversed since, carry a zero split (the replay
///   drops both). Upfront entries carry no split, so upfront-only reports
///   are unchanged ([ReportSummary.hasInterestLoans] false).
///
/// - **Itemised collections (Sprint 7, E-1):** the same payments and
///   payment reversals as Collected, one [CollectionLineRow] each, sorted
///   by (`paidOn`, `clientRecordedAt`, id); grouped by `paidOn` their
///   subtotals equal [DayTotal.net] and their sum equals
///   [ReportSummary.collected]. Splits are the replay's, as above.
/// - **Promises (E-4):** promise docs recorded (IST `recordedOnDate`) in the
///   range, with the outcome and window cash of `promiseOutcomesFor` (the
///   overlay every promise consumer reads) as of [today] (default: the
///   range's last day), over the loan's whole transaction history.
/// - **Phones (E-1..E-3):** from [ReportData.borrowers], else the loan's
///   own snapshot, else ''. Kept E.164; the renderer formats them.
/// - **Due by day:** [dueByDay] restricted to the range (chart data only;
///   no total reads it). [dueReliableFrom] (the dashboard's history window
///   start) is kept only when the range starts before it.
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
  CivilDate? today,
  Map<CivilDate, Money> dueByDay = const <CivilDate, Money>{},
  CivilDate? dueReliableFrom,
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
  final loansById = <String, Contract>{
    for (final c in data.interestLoans) c.id: c,
    ...contractsById,
  };
  String phoneOf(String borrowerId, Contract? c) =>
      data.borrowers[borrowerId]?.phoneE164 ?? c?.borrowerPhoneE164 ?? '';
  final attachmentsByTx = countTransactionAttachments(
    data.transactionAttachments,
  );
  final disbursementByContract = <String, LedgerTransaction>{
    for (final t in txs)
      if (t.type == TxType.disbursement) t.contractId: t,
  };
  final interest = _replayInterestLoans(data, range);

  // ---------------------------------------------------------- money rows
  final modes = <PaymentMode?, _ModeAcc>{
    // Report order: cash, UPI, bank; "Not recorded" is added on use.
    for (final m in _modeOrder) m: _ModeAcc(),
  };
  final days = <CivilDate, _DayAcc>{};
  final items = <CollectionItem>[];
  final lines = <CollectionLineRow>[];
  void addCash(LedgerTransaction t, {required bool payment}) => _addCash(
    t,
    modes,
    days,
    items,
    lines,
    attachmentsByTx,
    interest,
    phoneOf(t.borrowerId, loansById[t.contractId]),
    payment: payment,
  );
  final waivers = <WaiverRow>[];
  final disbursements = <DisbursementRow>[];
  final rollovers = <RolloverRow>[];
  var onboardingCash = 0;

  for (final t in txs) {
    switch (t.type) {
      case TxType.payment:
        addCash(t, payment: true);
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
          addCash(t, payment: false);
          if (t.isOnboarding) onboardingCash -= t.amount.paise;
        } else if (isWaiver) {
          waivers.add(_waiver(t, -t.amount.paise, interest));
        }
      case TxType.waiver:
        waivers.add(_waiver(t, t.amount.paise, interest));
      case TxType.disbursement:
        if (!cancelledIds.contains(t.contractId)) {
          final loan = loansById[t.contractId];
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
              borrowerPhoneE164: phoneOf(t.borrowerId, loan),
              terms: loan == null ? null : LoanTerms.of(loan),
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
        borrowerPhoneE164: phoneOf(c.borrowerId, c),
        terms: LoanTerms.of(c),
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
    hasInterestLoans:
        items.any((CollectionItem i) => i.hasSplit) ||
        waivers.any((WaiverRow w) => w.hasSplit) ||
        interest.actions.isNotEmpty,
    interestCollected: Money.sum(
      items.map((CollectionItem i) => i.interest ?? Money.zero),
    ),
    principalCollected: Money.sum(
      items.map((CollectionItem i) => i.principal ?? Money.zero),
    ),
    interestWaived:
        Money.sum(waivers.map((WaiverRow w) => w.interest ?? Money.zero)) +
        Money.sum(
          interest.actions
              .where(
                (InterestActionRow a) => a.kind == InterestActionKind.waived,
              )
              .map((InterestActionRow a) => a.amount),
        ),
    interestCapitalised: Money.sum(
      interest.actions
          .where(
            (InterestActionRow a) => a.kind == InterestActionKind.capitalised,
          )
          .map((InterestActionRow a) => a.amount),
    ),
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
    interestActions: List<InterestActionRow>.unmodifiable(interest.actions),
    collectionLines: List<CollectionLineRow>.unmodifiable(
      lines..sort(_compareLines),
    ),
    promises: List<PromiseRow>.unmodifiable(
      _promiseRows(data, range, today ?? range.to, loansById, phoneOf),
    ),
    dueByDay: Map<CivilDate, Money>.unmodifiable(<CivilDate, Money>{
      for (final e in dueByDay.entries)
        if (range.contains(e.key)) e.key: e.value,
    }),
    dueReliableFrom:
        dueReliableFrom == null || !range.from.isBefore(dueReliableFrom)
        ? null
        : dueReliableFrom,
  );
}

int _compareLines(CollectionLineRow a, CollectionLineRow b) {
  final byDate = a.date.compareTo(b.date);
  if (byDate != 0) return byDate;
  final byTime = a.dateTime.compareTo(b.dateTime);
  return byTime != 0 ? byTime : a.txId.compareTo(b.txId);
}

/// The promises recorded in [range], each with its outcome as of [today].
List<PromiseRow> _promiseRows(
  ReportData data,
  ReportRange range,
  CivilDate today,
  Map<String, Contract> loansById,
  String Function(String borrowerId, Contract? c) phoneOf,
) {
  final docs = <String, Promise>{
    for (final p in data.promises) p.id: p,
  }.values.toList();
  final listed = <Promise>[
    for (final p in docs)
      if (!p.isWithdrawal && range.contains(p.recordedOnDate)) p,
  ];
  if (listed.isEmpty) return const <PromiseRow>[];

  final contractIds = <String>{for (final p in listed) p.contractId};
  final txsByContract = <String, Map<String, LedgerTransaction>>{};
  for (final t in <LedgerTransaction>[
    ...data.promiseTransactions,
    ...data.interestTransactions,
    ...data.transactions,
  ]) {
    if (!contractIds.contains(t.contractId)) continue;
    (txsByContract[t.contractId] ??= <String, LedgerTransaction>{})[t.id] = t;
  }
  final outcomes = <String, PromiseOutcomes>{
    for (final id in contractIds)
      id: promiseOutcomesFor(
        id,
        docs,
        txsByContract[id]?.values.toList() ?? const <LedgerTransaction>[],
        today,
      ),
  };

  listed.sort((Promise a, Promise b) {
    final byDate = a.recordedOnDate.compareTo(b.recordedOnDate);
    if (byDate != 0) return byDate;
    final byTime = a.clientRecordedAt.compareTo(b.clientRecordedAt);
    return byTime != 0 ? byTime : a.id.compareTo(b.id);
  });
  return <PromiseRow>[
    for (final p in listed)
      _promiseRow(
        p,
        outcomes[p.contractId]!,
        loansById[p.contractId],
        txsByContract[p.contractId]?.values.first,
        data.borrowers[p.borrowerId]?.name,
        phoneOf(p.borrowerId, loansById[p.contractId]),
      ),
  ];
}

PromiseRow _promiseRow(
  Promise p,
  PromiseOutcomes o,
  Contract? loan,
  LedgerTransaction? anyTx,
  String? borrowerName,
  String phone,
) => PromiseRow(
  promiseId: p.id,
  contractId: p.contractId,
  recordedOn: p.recordedOnDate,
  borrowerName:
      borrowerName ??
      loan?.borrowerName ??
      anyTx?.borrowerName ??
      reportPlaceholder,
  phoneE164: phone,
  loanNo: p.loanNo,
  promisedOn: p.promisedOn ?? p.recordedOnDate,
  amount: p.amount ?? Money.zero,
  reason: promiseReasonText(p.reasonCode, p.reasonText),
  recordedBy: p.recordedByName,
  outcome: o.outcomes[p.id]!,
  collected: o.collectedAgainst[p.id]!,
);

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
  List<CollectionLineRow> lines,
  Map<String, int> attachmentsByTx,
  _InterestSplits interest,
  String phoneE164, {
  required bool payment,
}) {
  final split = interest.splitOf(t);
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
      interest: split?.$1,
      principal: split?.$2,
    ),
  );
  final reference = t.reference?.trim();
  lines.add(
    CollectionLineRow(
      txId: t.id,
      date: t.paidOn,
      dateTime: istWallClockOf(t.clientRecordedAt),
      ref: shortTxRef(t.id),
      borrowerName: t.borrowerName,
      phoneE164: phoneE164,
      loanNo: t.loanNo,
      kind: split == null ? ContractKind.upfront : ContractKind.interest,
      mode: t.mode,
      reference: reference == null || reference.isEmpty ? null : reference,
      amount: Money(payment ? amount : -amount),
      recordedBy: t.recordedByName,
      isReversal: !payment,
      onboarding: t.isOnboarding,
      interest: split?.$1,
      principal: split?.$2,
    ),
  );
}

WaiverRow _waiver(LedgerTransaction t, int signed, _InterestSplits interest) {
  final split = interest.splitOf(t);
  return WaiverRow(
    date: t.paidOn,
    loanNo: t.loanNo,
    borrowerName: t.borrowerName,
    amount: Money(signed),
    recordedBy: t.recordedByName,
    interest: split?.$1,
    principal: split?.$2,
  );
}

/// The interest-loan replay results a report needs.
final class _InterestSplits {
  const _InterestSplits(this.contractIds, this.allocations, this.actions);

  /// Interest loans replayed.
  final Set<String> contractIds;

  /// Replay split of every non-reversed payment / waiver tx, by tx id.
  final Map<String, InterestAllocation> allocations;

  /// Waive / capitalise actions recorded in the range.
  final List<InterestActionRow> actions;

  /// (interest, principal) of [t]: null for an upfront loan, zero for an
  /// interest-loan entry the replay dropped (a reversal, or reversed).
  (Money, Money)? splitOf(LedgerTransaction t) {
    if (!contractIds.contains(t.contractId)) return null;
    final a = allocations[t.id];
    if (a == null) return (Money.zero, Money.zero);
    return (a.interest + a.deferred, a.principal);
  }
}

/// Replays every interest loan of [data] once (as of [range]'s last day;
/// allocations depend only on earlier items, so the day does not change
/// any split).
_InterestSplits _replayInterestLoans(ReportData data, ReportRange range) {
  final ids = <String>{};
  final allocations = <String, InterestAllocation>{};
  final actions = <InterestActionRow>[];
  if (data.interestLoans.isEmpty) {
    return _InterestSplits(ids, allocations, actions);
  }
  final txsByContract = <String, Map<String, LedgerTransaction>>{};
  for (final t in <LedgerTransaction>[
    ...data.interestTransactions,
    ...data.transactions,
  ]) {
    (txsByContract[t.contractId] ??= <String, LedgerTransaction>{})[t.id] = t;
  }
  final eventsByContract = <String, Map<String, ContractEvent>>{};
  for (final e in data.contractEvents) {
    (eventsByContract[e.contractId] ??= <String, ContractEvent>{})[e.id] = e;
  }
  for (final c in data.interestLoans) {
    if (!c.isInterest || !ids.add(c.id)) continue;
    final ip = projectInterestLoan(
      contract: c,
      transactions:
          txsByContract[c.id]?.values.toList() ?? const <LedgerTransaction>[],
      events:
          eventsByContract[c.id]?.values.toList() ?? const <ContractEvent>[],
      today: range.to,
    );
    for (final a in ip.allocations) {
      allocations[a.txId] = a;
    }
    for (final p in ip.periods) {
      final e = p.actionEvent;
      if (e == null) continue;
      final (kind, amount) = switch (e.type) {
        ContractEventType.interestWaive => (
          InterestActionKind.waived,
          p.interestWaived,
        ),
        ContractEventType.interestCapitalise => (
          InterestActionKind.capitalised,
          p.interestCapitalised,
        ),
        // Deferred interest is still owed; it is collected later.
        _ => (null, Money.zero),
      };
      if (kind == null || amount.isZero) continue;
      final date = istCivilDateOf(e.clientRecordedAt);
      if (!range.contains(date)) continue;
      actions.add(
        InterestActionRow(
          date: date,
          loanNo: c.loanNo,
          borrowerName: c.borrowerName,
          periodDueDate: p.dueDate,
          kind: kind,
          amount: amount,
          recordedBy: e.recordedByName,
        ),
      );
    }
  }
  actions.sort((InterestActionRow a, InterestActionRow b) {
    final byDateLoan = _byDateThenLoan(a.date, a.loanNo, b.date, b.loanNo);
    return byDateLoan != 0
        ? byDateLoan
        : a.periodDueDate.compareTo(b.periodDueDate);
  });
  return _InterestSplits(ids, allocations, actions);
}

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
