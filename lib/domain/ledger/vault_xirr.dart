import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/contract.dart';
import '../models/contract_event.dart';
import '../models/enums.dart';
import '../models/installment.dart';
import '../models/ledger_transaction.dart';
import '../models/promise.dart';
import '../models/vault_entry.dart';
import '../models/vault_lender.dart';
import 'contract_projection.dart';
import 'financial_year.dart';
import 'interest_projection.dart';
import 'lender_interest.dart';
import 'promise_overlay.dart';
import 'vault_ledger.dart';
import 'xirr.dart';

/// A loan with its oldest effective overdue row this many days old (or
/// more) at a window edge is valued at ₹0 (G-2).
const int xirrOverdueExclusionDays = 90;

/// What one [XirrExplainerRow] is.
enum XirrFlowKind {
  /// A counting disbursement inside the window (−).
  loanDisbursement,

  /// A counting collection inside the window (+).
  loanCollection,

  /// A counting loan reversal inside the window (the negation of the tx it
  /// reverses).
  loanReversal,

  /// A loan open the day before the window: − its outstanding, on the
  /// window's first day.
  loanOpeningValue,

  /// A loan open on the window's last day: + its outstanding.
  loanClosingValue,

  /// Lender money received inside the window (+).
  lenderReceived,

  /// Lender principal repaid inside the window (−).
  lenderPrincipalRepaid,

  /// Lender interest paid inside the window (−).
  lenderInterestPaid,

  /// A reversal of a lender entry inside the window.
  lenderReversal,

  /// A lender balance the day before the window: + principal outstanding
  /// plus interest due, on the window's first day.
  lenderOpeningBalance,

  /// A lender balance on the window's last day: −(principal outstanding +
  /// interest due).
  lenderClosingBalance;

  /// Whether the row is in the lending view (every row is in the
  /// net-of-funding view).
  bool get isLending => index <= loanClosingValue.index;
}

/// The window edge a valuation or exclusion belongs to.
enum XirrEdge { start, end }

/// One flow the XIRR used, for the "How is this calculated?" explainer
/// (G-5). Rows are not summed per date; [xirr] does that.
final class XirrExplainerRow {
  const XirrExplainerRow({
    required this.date,
    required this.kind,
    required this.signed,
    required this.sourceId,
    this.contractId,
    this.loanNo,
    this.borrowerName,
    this.lenderId,
    this.lenderName,
  });

  final CivilDate date;
  final XirrFlowKind kind;

  /// − out of the business, + into it.
  final Money signed;

  /// The tx / entry id behind an in-window flow; the contract or lender id
  /// for a valuation.
  final String sourceId;
  final String? contractId;
  final int? loanNo;
  final String? borrowerName;
  final String? lenderId;
  final String? lenderName;

  DatedFlow get flow => DatedFlow(date, signed);
}

/// A loan valued at ₹0 because it was 90+ days overdue at [edge]. Listed
/// separately in the explainer, never as a flow.
final class ExcludedOverdueLoan {
  const ExcludedOverdueLoan({
    required this.contractId,
    required this.loanNo,
    required this.borrowerName,
    required this.edge,
    required this.on,
    required this.daysOverdue,
    required this.outstanding,
  });

  final String contractId;
  final int loanNo;
  final String borrowerName;
  final XirrEdge edge;

  /// The valuation date (the day before the window for [XirrEdge.start]).
  final CivilDate on;

  /// Days overdue of the oldest effective overdue row on [on].
  final int daysOverdue;

  /// The value left out.
  final Money outstanding;
}

/// Everything the two XIRR views are computed from, for one window.
final class XirrInputs {
  const XirrInputs({
    required this.window,
    required this.explainerRows,
    required this.excludedOverdueLoans,
  });

  final DateWindow window;

  /// Every flow used, oldest first (start valuations, the in-window flows
  /// in Vault order, then the end valuations).
  final List<XirrExplainerRow> explainerRows;
  final List<ExcludedOverdueLoan> excludedOverdueLoans;

  /// G-2: loan money only.
  List<DatedFlow> get lending => <DatedFlow>[
    for (final r in explainerRows)
      if (r.kind.isLending) r.flow,
  ];

  /// G-3: lending plus lender money.
  List<DatedFlow> get netOfFunding => <DatedFlow>[
    for (final r in explainerRows) r.flow,
  ];
}

/// Both XIRR figures and the inputs behind them.
final class VaultXirr {
  const VaultXirr({
    required this.inputs,
    required this.lending,
    required this.netOfFunding,
  });

  final XirrInputs inputs;
  final XirrResult lending;
  final XirrResult netOfFunding;
}

/// Solves both views of [inputs].
///
/// The net-of-funding view is a return on lending after its funding, so it
/// needs a lending result: when the lending view has not enough data (e.g.
/// no loans in the window), the net view reports not enough data too.
/// Otherwise lender money alone would solve to the lender's own rate (a
/// borrowing cost) and read as a positive return.
VaultXirr vaultXirr(XirrInputs inputs) {
  final lending = xirr(inputs.lending);
  return VaultXirr(
    inputs: inputs,
    lending: lending,
    netOfFunding: lending.status == XirrStatus.notEnoughData
        ? const XirrResult.notEnoughData()
        : xirr(inputs.netOfFunding),
  );
}

/// The XIRR flows of `vaultWindow(fy, startOn, today)` (G-1 to G-3).
///
/// **Lending view.**
/// - The counting loan flows of [flows] dated inside the window (all
///   accounts; reversals net).
/// - Each loan disbursed before the window and open at the end of the day
///   before it: − its value, on the window's first day.
/// - Each loan open at the window's end: + its value, on its last day.
/// - Value = the upfront outstanding receivable, or the interest loan's
///   replayed principal outstanding, from the txs dated ≤ the valuation
///   date (and the period actions on periods due by then).
/// - A loan whose oldest effective overdue row (the [PromiseView] from
///   promises recorded by then) is [xirrOverdueExclusionDays]+ days old at
///   the valuation date is valued at ₹0 and listed in
///   [XirrInputs.excludedOverdueLoans]. The rule applies at both edges, so
///   a loan written off at one year's end starts the next year at ₹0 too.
/// - Cancelled loans are never valued (their cash does not count).
///
/// **Net of funding** adds, per lender:
/// - the lender flows of [flows] inside the window (received +, principal
///   repaid −, interest paid −, and reversals of them);
/// - + its balance on the window's first day: the opening principal when
///   the window starts on the Vault start, else principal outstanding +
///   interest due at the end of the day before;
/// - −(principal outstanding + interest due) at the window's end.
///
/// A lender reversal dated after a valuation date does not count in that
/// valuation (the cash flow books it on its own date).
///
/// Capital added, withdrawals, expenses, transfers and opening capital are
/// never included. An empty window has no flows.
XirrInputs vaultXirrFlows({
  required FinancialYear fy,
  required CivilDate startOn,
  required CivilDate today,
  required List<VaultFlow> flows,
  required List<Contract> contracts,
  required List<Installment> installments,
  required List<LedgerTransaction> loanTxs,
  List<ContractEvent> events = const <ContractEvent>[],
  List<Promise> promises = const <Promise>[],
  required List<VaultLender> lenders,
  required List<VaultEntry> entries,
}) {
  final window = vaultWindow(fy, startOn, today);
  if (window.isEmpty) {
    return XirrInputs(
      window: window,
      explainerRows: const <XirrExplainerRow>[],
      excludedOverdueLoans: const <ExcludedOverdueLoan>[],
    );
  }
  final before = window.from.addDays(-1);
  final rows = <XirrExplainerRow>[];
  final excluded = <ExcludedOverdueLoan>[];
  final closing = <XirrExplainerRow>[];

  final instBy = _groupBy(installments, (Installment i) => i.contractId);
  final txBy = _groupBy(loanTxs, (LedgerTransaction t) => t.contractId);
  final evBy = _groupBy(events, (ContractEvent e) => e.contractId);
  final prBy = _groupBy(promises, (Promise p) => p.contractId);

  _LoanValue? valueOf(Contract c, CivilDate on) {
    final txs = <LedgerTransaction>[
      for (final t in txBy[c.id] ?? const <LedgerTransaction>[])
        if (!t.paidOn.isAfter(on)) t,
    ];
    final evs = <ContractEvent>[
      for (final e in evBy[c.id] ?? const <ContractEvent>[])
        if (e.periodDueDate == null || !e.periodDueDate!.isAfter(on)) e,
    ];
    final ContractProjection p;
    final Money value;
    if (c.isInterest) {
      final ip = projectInterestLoan(
        contract: c,
        transactions: txs,
        events: evs,
        today: on,
      );
      p = toContractProjection(ip);
      value = ip.principalOutstanding;
    } else {
      p = projectContract(
        contract: c,
        installments: instBy[c.id] ?? const <Installment>[],
        transactions: txs,
        today: on,
      );
      value = p.outstanding;
    }
    if (!value.isPositive) return null;
    final view = promiseViewFor(
      p,
      <Promise>[
        for (final pr in prBy[c.id] ?? const <Promise>[])
          if (!pr.recordedOnDate.isAfter(on)) pr,
      ],
      txs,
      on,
    );
    var days = 0;
    for (final r in effectiveOverdueRows(p, view)) {
      if (r.daysOverdue > days) days = r.daysOverdue;
    }
    return _LoanValue(value, days);
  }

  void valueLoan(Contract c, XirrEdge edge) {
    final on = edge == XirrEdge.start ? before : window.to;
    final v = valueOf(c, on);
    if (v == null) return;
    if (v.daysOverdue >= xirrOverdueExclusionDays) {
      excluded.add(
        ExcludedOverdueLoan(
          contractId: c.id,
          loanNo: c.loanNo,
          borrowerName: c.borrowerName,
          edge: edge,
          on: on,
          daysOverdue: v.daysOverdue,
          outstanding: v.value,
        ),
      );
      return;
    }
    final row = XirrExplainerRow(
      date: edge == XirrEdge.start ? window.from : window.to,
      kind: edge == XirrEdge.start
          ? XirrFlowKind.loanOpeningValue
          : XirrFlowKind.loanClosingValue,
      signed: edge == XirrEdge.start ? -v.value : v.value,
      sourceId: c.id,
      contractId: c.id,
      loanNo: c.loanNo,
      borrowerName: c.borrowerName,
    );
    (edge == XirrEdge.start ? rows : closing).add(row);
  }

  // ---- Loan valuations ----
  for (final c in contracts) {
    if (c.status == ContractStatus.cancelled) continue;
    if (c.disbursedOn.isBefore(window.from)) valueLoan(c, XirrEdge.start);
    if (!c.disbursedOn.isAfter(window.to)) valueLoan(c, XirrEdge.end);
  }

  // ---- Lender balances ----
  LenderState lenderAt(VaultLender l, CivilDate on) => replayLender(
    l,
    <VaultEntry>[
      for (final e in entries)
        if (!e.isReversal || !e.on.isAfter(on)) e,
    ],
    asOf: on,
    startOn: startOn,
  );
  final lenderNames = <String, String>{for (final l in lenders) l.id: l.name};
  for (final l in lenders) {
    final Money opening;
    if (window.from == startOn) {
      opening = l.openingPrincipal;
    } else {
      final s = lenderAt(l, before);
      opening = s.outstandingPrincipal + s.interestDue;
    }
    if (opening.isPositive) {
      rows.add(
        XirrExplainerRow(
          date: window.from,
          kind: XirrFlowKind.lenderOpeningBalance,
          signed: opening,
          sourceId: l.id,
          lenderId: l.id,
          lenderName: l.name,
        ),
      );
    }
    final e = lenderAt(l, window.to);
    final owed = e.outstandingPrincipal + e.interestDue;
    if (owed.isPositive) {
      closing.add(
        XirrExplainerRow(
          date: window.to,
          kind: XirrFlowKind.lenderClosingBalance,
          signed: -owed,
          sourceId: l.id,
          lenderId: l.id,
          lenderName: l.name,
        ),
      );
    }
  }

  // ---- In-window flows ----
  final kindBySource = <String, VaultFlowKind>{
    for (final f in flows) f.sourceId: f.kind,
  };
  final entryBySource = <String, VaultEntry>{
    for (final f in flows)
      if (f.entry != null) f.sourceId: f.entry!,
  };
  for (final f in flows) {
    if (!window.contains(f.date)) continue;
    final kind = _xirrKind(f, kindBySource);
    if (kind == null) continue;
    final t = f.tx;
    if (t != null) {
      rows.add(
        XirrExplainerRow(
          date: f.date,
          kind: kind,
          signed: f.signed,
          sourceId: f.sourceId,
          contractId: t.contractId,
          loanNo: t.loanNo,
          borrowerName: t.borrowerName,
        ),
      );
    } else {
      final lenderEntry = f.reverses == null
          ? f.entry!
          : entryBySource[f.reverses]!;
      final lenderId = lenderEntry.lenderId;
      rows.add(
        XirrExplainerRow(
          date: f.date,
          kind: kind,
          signed: f.signed,
          sourceId: f.sourceId,
          lenderId: lenderId,
          lenderName: lenderNames[lenderId],
        ),
      );
    }
  }

  return XirrInputs(
    window: window,
    explainerRows: List<XirrExplainerRow>.unmodifiable(<XirrExplainerRow>[
      ...rows,
      ...closing,
    ]),
    excludedOverdueLoans: List<ExcludedOverdueLoan>.unmodifiable(excluded),
  );
}

// ---------------------------------------------------------------------------

final class _LoanValue {
  const _LoanValue(this.value, this.daysOverdue);

  final Money value;
  final int daysOverdue;
}

/// The XIRR kind of a Vault flow, or null when neither view uses it.
XirrFlowKind? _xirrKind(VaultFlow f, Map<String, VaultFlowKind> kindBySource) {
  switch (f.kind) {
    case VaultFlowKind.loanDisbursement:
      return XirrFlowKind.loanDisbursement;
    case VaultFlowKind.loanCollection:
      return XirrFlowKind.loanCollection;
    case VaultFlowKind.loanReversal:
      return XirrFlowKind.loanReversal;
    case VaultFlowKind.lenderReceived:
      return XirrFlowKind.lenderReceived;
    case VaultFlowKind.lenderPrincipalRepaid:
      return XirrFlowKind.lenderPrincipalRepaid;
    case VaultFlowKind.lenderInterestPaid:
      return XirrFlowKind.lenderInterestPaid;
    case VaultFlowKind.vaultReversal:
      return _lenderKinds.contains(kindBySource[f.reverses])
          ? XirrFlowKind.lenderReversal
          : null;
    case VaultFlowKind.openingCapital:
    case VaultFlowKind.capitalAdded:
    case VaultFlowKind.withdrawal:
    case VaultFlowKind.expense:
    case VaultFlowKind.transfer:
      return null;
  }
}

const Set<VaultFlowKind> _lenderKinds = <VaultFlowKind>{
  VaultFlowKind.lenderReceived,
  VaultFlowKind.lenderPrincipalRepaid,
  VaultFlowKind.lenderInterestPaid,
};

Map<String, List<T>> _groupBy<T>(List<T> items, String Function(T) key) {
  final map = <String, List<T>>{};
  for (final i in items) {
    (map[key(i)] ??= <T>[]).add(i);
  }
  return map;
}
