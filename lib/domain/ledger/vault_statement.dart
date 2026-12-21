import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../activity/activity_builder.dart'
    show activityLoanNumber, vaultAccountLabel, vaultEntryTypeLabel;
import '../models/ledger_transaction.dart';
import '../models/vault_account.dart';
import '../models/vault_category.dart';
import '../models/vault_entry.dart';
import '../models/vault_lender.dart';
import 'financial_year.dart';
import 'lender_interest.dart';
import 'vault_accounts.dart';
import 'vault_ledger.dart';
import 'xirr.dart';

// The Vault year statement (2026-12-17 run, Task 15; H-2 / H-3). One pure
// model that both the CSV (`vault_statement_csv.dart`) and the PDF
// (Task 16) render, so the two files always say the same thing. Built from
// `vaultFlows` (the single source) and `vaultYear`, so its totals equal
// the Vault screen exactly. Plain Dart objects only: computable in an
// isolate.

/// "Reversed" / "Reversal" marker of a statement row (H-2, C-3).
enum VaultStatementMarker {
  none,

  /// A later counting reversal cancels this row's entry / tx.
  reversed,

  /// This row is the reversal itself.
  reversal;

  /// "" / "Reversed" / "Reversal".
  String get label => switch (this) {
    VaultStatementMarker.none => '',
    VaultStatementMarker.reversed => 'Reversed',
    VaultStatementMarker.reversal => 'Reversal',
  };
}

/// Company, FY and the period covered.
final class VaultStatementHeader {
  const VaultStatementHeader({
    required this.companyName,
    required this.fy,
    required this.window,
    required this.vaultStartOn,
  });

  final String companyName;
  final FinancialYear fy;

  /// `vaultWindow(fy, startOn, today)`: the period covered.
  final DateWindow window;
  final CivilDate vaultStartOn;

  /// "FY 2026-27".
  String get fyLabel => fy.label;
  CivilDate get periodFrom => window.from;
  CivilDate get periodTo => window.to;

  /// The Vault started inside this FY (after 1 April): the period starts
  /// on the start date, which the files show (H-2).
  bool get startsMidYear => window.from.isAfter(fy.from);

  /// The period stops before 31 March (the current FY, to today).
  bool get endsBeforeFyEnd => window.to.isBefore(fy.to);
}

/// One account's opening or closing balance.
final class VaultStatementBalance {
  const VaultStatementBalance({
    required this.accountId,
    required this.accountName,
    required this.amount,
  });

  final String accountId;

  /// "Cash", "HDFC ··4521".
  final String accountName;
  final Money amount;
}

/// One money movement in one account (a transfer is two rows).
final class VaultStatementRow {
  const VaultStatementRow({
    required this.date,
    required this.kind,
    required this.typeLabel,
    required this.accountId,
    required this.accountName,
    required this.counterparty,
    required this.note,
    required this.inAmount,
    required this.outAmount,
    required this.recordedByName,
    required this.marker,
    required this.sourceId,
  });

  final CivilDate date;
  final VaultFlowKind kind;

  /// "Expense", "Collection", "Transfer out", "Reversal · Expense".
  final String typeLabel;
  final String accountId;
  final String accountName;

  /// The lender, "Meena S. · Loan #04", the expense category, "To HDFC" /
  /// "From Cash" for a transfer leg, or "Owner" for capital and
  /// withdrawals. Empty when unknown.
  final String counterparty;

  /// The entry / tx note, or a reversal's reason. Empty when none.
  final String note;

  /// Money into [accountId] (₹0 on an outflow row).
  final Money inAmount;

  /// Money out of [accountId], as a positive amount (₹0 on an inflow row).
  final Money outAmount;
  final String recordedByName;
  final VaultStatementMarker marker;

  /// The id of the entry / tx behind the row.
  final String sourceId;
}

/// One line of the totals by type: an inflow or an outflow of one kind.
final class VaultStatementTotal {
  const VaultStatementTotal({
    required this.kind,
    required this.isInflow,
    required this.label,
    required this.amount,
  });

  final VaultFlowKind kind;
  final bool isInflow;

  /// The Vault screen's label ([vaultFlowKindLabel]).
  final String label;

  /// Positive.
  final Money amount;
}

/// One capital lender as at the end of the period (D-2).
final class VaultStatementLender {
  const VaultStatementLender({
    required this.lenderId,
    required this.name,
    required this.outstanding,
    required this.interestPaidInFy,
    required this.interestDue,
  });

  final String lenderId;
  final String name;
  final Money outstanding;
  final Money interestPaidInFy;
  final Money interestDue;
}

/// The whole statement for one FY (H-2).
final class VaultStatement {
  const VaultStatement({
    required this.header,
    required this.summary,
    required this.opening,
    required this.rows,
    required this.totals,
    required this.closing,
    required this.lenders,
    required this.xirrLending,
    required this.xirrNet,
  });

  final VaultStatementHeader header;

  /// The `vaultYear` figures the statement was built from (the screen's).
  final VaultYearSummary summary;

  /// Per account, in [vaultAccountsShown] order.
  final List<VaultStatementBalance> opening;

  /// Oldest first, in `vaultFlows` order. Opening capital is not a row: it
  /// is the opening balance (as on the screen), so the rows reconcile:
  /// opening + Σ in − Σ out = closing.
  final List<VaultStatementRow> rows;

  /// Inflows (in [VaultFlowKind] order), then outflows; kinds with ₹0 are
  /// left out, as on the screen.
  final List<VaultStatementTotal> totals;

  /// Per account, same order as [opening].
  final List<VaultStatementBalance> closing;

  /// Sorted by name.
  final List<VaultStatementLender> lenders;
  final XirrResult xirrLending;
  final XirrResult xirrNet;

  Money get openingTotal => summary.total.opening;
  Money get closingTotal => summary.total.closing;
  Money get totalIn => summary.total.totalIn;
  Money get totalOut => summary.total.totalOut;

  Money get lendersOutstanding =>
      Money.sum(<Money>[for (final l in lenders) l.outstanding]);
  Money get lendersInterestPaidInFy =>
      Money.sum(<Money>[for (final l in lenders) l.interestPaidInFy]);
  Money get lendersInterestDue =>
      Money.sum(<Money>[for (final l in lenders) l.interestDue]);
}

/// Builds the [fy] statement.
///
/// - [flows] is every `vaultFlows` flow (any date): a reversal names an
///   original that may fall in another year.
/// - The figures are `vaultYear(flows, fy, startOn, today, accountIds:
///   accounts)`, exactly as the Vault screen computes them.
/// - Lenders are replayed (`replayLender`) as of the period's last day, so
///   a past year shows its year-end dues and the current year today's.
/// - [namesByUid] overrides a stored `recordedByName` (a renamed member);
///   the stored name is used otherwise.
VaultStatement buildVaultStatement({
  required String companyName,
  required FinancialYear fy,
  required CivilDate startOn,
  required CivilDate today,
  required List<VaultFlow> flows,
  required List<VaultAccount> accounts,
  required List<VaultEntry> entries,
  required List<VaultLender> lenders,
  required List<VaultCategory> categories,
  required XirrResult xirrLending,
  required XirrResult xirrNet,
  Map<String, String> namesByUid = const <String, String>{},
}) {
  final summary = vaultYear(
    flows,
    fy,
    startOn,
    today,
    accountIds: <String>[for (final a in accounts) a.id],
  );
  final window = summary.window;

  // Accounts: the screen's order, plus any id only the flows know.
  final shown = vaultAccountsShown(accounts, summary);
  final shownIds = <String>{for (final a in shown) a.id};
  final ids = <String>[
    for (final a in shown) a.id,
    for (final id in summary.byAccount.keys)
      if (!shownIds.contains(id) && !_isArchived(id, accounts)) id,
  ];
  VaultStatementBalance balance(String id, Money amount) =>
      VaultStatementBalance(
        accountId: id,
        accountName: vaultAccountName(id, accounts),
        amount: amount,
      );

  // Rows: every in-window flow that `vaultYear` books as in / out.
  final sources = <String, VaultFlow>{};
  for (final f in flows) {
    sources.putIfAbsent(f.sourceId, () => f);
  }
  final openingIds = <String>{
    for (final f in flows)
      if (f.kind == VaultFlowKind.openingCapital) f.sourceId,
  };
  final lenderNames = <String, String>{for (final l in lenders) l.id: l.name};
  final rows = <VaultStatementRow>[];
  for (final f in flows) {
    if (!window.contains(f.date)) continue;
    final isOpening =
        f.date == window.from &&
        (f.kind == VaultFlowKind.openingCapital ||
            (f.kind == VaultFlowKind.vaultReversal &&
                openingIds.contains(f.reverses)));
    if (isOpening) continue;
    rows.add(_row(f, sources, accounts, categories, lenderNames, namesByUid));
  }

  final totals = <VaultStatementTotal>[
    for (final k in VaultFlowKind.values)
      if (summary.total.inByKind[k] case final Money m when !m.isZero)
        VaultStatementTotal(
          kind: k,
          isInflow: true,
          label: vaultFlowKindLabel(k, inflow: true),
          amount: m,
        ),
    for (final k in VaultFlowKind.values)
      if (summary.total.outByKind[k] case final Money m when !m.isZero)
        VaultStatementTotal(
          kind: k,
          isInflow: false,
          label: vaultFlowKindLabel(k, inflow: false),
          amount: m,
        ),
  ];

  final sortedLenders = <VaultLender>[
    ...lenders,
  ]..sort((VaultLender a, VaultLender b) => a.nameLower.compareTo(b.nameLower));
  final lenderRows = <VaultStatementLender>[
    for (final l in sortedLenders)
      _lenderRow(
        replayLender(l, entries, asOf: window.to, startOn: startOn),
        fy,
      ),
  ];

  return VaultStatement(
    header: VaultStatementHeader(
      companyName: companyName,
      fy: fy,
      window: window,
      vaultStartOn: startOn,
    ),
    summary: summary,
    opening: <VaultStatementBalance>[
      for (final id in ids) balance(id, summary.byAccount[id]!.opening),
    ],
    rows: List<VaultStatementRow>.unmodifiable(rows),
    totals: List<VaultStatementTotal>.unmodifiable(totals),
    closing: <VaultStatementBalance>[
      for (final id in ids) balance(id, summary.byAccount[id]!.closing),
    ],
    lenders: List<VaultStatementLender>.unmodifiable(lenderRows),
    xirrLending: xirrLending,
    xirrNet: xirrNet,
  );
}

/// Sentence-case label of a flow kind in the FY in / out breakdown (the
/// Vault screen and the statement totals).
String vaultFlowKindLabel(VaultFlowKind kind, {required bool inflow}) =>
    switch (kind) {
      VaultFlowKind.openingCapital => 'Opening capital',
      VaultFlowKind.capitalAdded => 'Capital added',
      VaultFlowKind.lenderReceived => 'Lender money received',
      VaultFlowKind.lenderPrincipalRepaid => 'Lender principal repaid',
      VaultFlowKind.lenderInterestPaid => 'Lender interest paid',
      VaultFlowKind.withdrawal => 'Owner withdrawals',
      VaultFlowKind.expense => 'Expenses',
      VaultFlowKind.transfer => inflow ? 'Transfers in' : 'Transfers out',
      VaultFlowKind.vaultReversal => 'Vault reversals',
      VaultFlowKind.loanDisbursement => 'Loans paid out',
      VaultFlowKind.loanCollection => 'Collections',
      VaultFlowKind.loanReversal => 'Loan reversals',
    };

/// The name of [accountId] among [accounts] ("Cash", "HDFC ··4521").
String vaultAccountName(String accountId, Iterable<VaultAccount> accounts) {
  for (final a in accounts) {
    if (a.id == accountId) return vaultAccountLabel(a);
  }
  return accountId == cashAccountId ? 'Cash' : 'Unknown account';
}

/// The accounts listed for a FY: Cash first, then the banks by name. An
/// archived bank is listed only when it moved money in the year or opened
/// / closed it away from ₹0.
List<VaultAccount> vaultAccountsShown(
  List<VaultAccount> accounts,
  VaultYearSummary summary,
) {
  bool active(VaultAccount a) {
    if (!a.archived) return true;
    final f = summary.byAccount[a.id];
    return f != null &&
        (!f.opening.isZero ||
            !f.closing.isZero ||
            f.inByKind.isNotEmpty ||
            f.outByKind.isNotEmpty);
  }

  return <VaultAccount>[
    for (final a in accounts)
      if (active(a)) a,
  ]..sort(
    (VaultAccount a, VaultAccount b) => a.isCash != b.isCash
        ? (a.isCash ? -1 : 1)
        : a.nameLower.compareTo(b.nameLower),
  );
}

// ---------------------------------------------------------------------------

bool _isArchived(String id, List<VaultAccount> accounts) {
  for (final a in accounts) {
    if (a.id == id) return a.archived;
  }
  return false;
}

VaultStatementLender _lenderRow(LenderState s, FinancialYear fy) =>
    VaultStatementLender(
      lenderId: s.lender.id,
      name: s.lender.name,
      outstanding: s.outstandingPrincipal,
      interestPaidInFy: s.paidInFy(fy),
      interestDue: s.interestDue,
    );

VaultStatementRow _row(
  VaultFlow f,
  Map<String, VaultFlow> sources,
  List<VaultAccount> accounts,
  List<VaultCategory> categories,
  Map<String, String> lenderNames,
  Map<String, String> namesByUid,
) {
  final isReversal = f.reverses != null;
  // A reversal row describes what it cancels.
  final described = isReversal ? sources[f.reverses] : f;
  final e = f.entry;
  final t = f.tx;
  final uid = e?.recordedBy ?? t?.recordedBy;
  final storedName = e?.recordedByName ?? t?.recordedByName ?? '';
  final rawNote = e != null ? (e.isReversal ? e.reason : e.note) : t?.note;
  final p = f.signed.paise;
  return VaultStatementRow(
    date: f.date,
    kind: f.kind,
    typeLabel: isReversal
        ? (described == null
              ? 'Reversal'
              : 'Reversal · ${_typeLabel(described, f)}')
        : _typeLabel(f, f),
    accountId: f.accountId,
    accountName: vaultAccountName(f.accountId, accounts),
    counterparty: described == null
        ? ''
        : _counterparty(described, f, accounts, categories, lenderNames),
    note: rawNote?.trim() ?? '',
    inAmount: Money(p > 0 ? p : 0),
    outAmount: Money(p < 0 ? -p : 0),
    recordedByName: namesByUid[uid] ?? storedName,
    marker: isReversal
        ? VaultStatementMarker.reversal
        : (f.reversedBy != null
              ? VaultStatementMarker.reversed
              : VaultStatementMarker.none),
    sourceId: f.sourceId,
  );
}

/// The type of [d] (the row's own flow, or the original a reversal
/// cancels); [leg] is the row's flow, whose sign names a transfer leg.
String _typeLabel(VaultFlow d, VaultFlow leg) => switch (d.kind) {
  VaultFlowKind.loanDisbursement => 'Loan paid out',
  VaultFlowKind.loanCollection => 'Collection',
  VaultFlowKind.transfer =>
    leg.signed.isNegative ? 'Transfer out' : 'Transfer in',
  _ => d.entry == null ? 'Entry' : vaultEntryTypeLabel(d.entry!.type),
};

/// The counterparty of [d] (the row's flow or the original a reversal
/// cancels), seen from [leg]'s account.
String _counterparty(
  VaultFlow d,
  VaultFlow leg,
  List<VaultAccount> accounts,
  List<VaultCategory> categories,
  Map<String, String> lenderNames,
) {
  switch (d.kind) {
    case VaultFlowKind.loanDisbursement:
    case VaultFlowKind.loanCollection:
      return _loanParty(d.tx);
    case VaultFlowKind.lenderReceived:
    case VaultFlowKind.lenderPrincipalRepaid:
    case VaultFlowKind.lenderInterestPaid:
      return lenderNames[d.entry?.lenderId] ?? '';
    case VaultFlowKind.expense:
      return _categoryName(d.entry?.categoryId, categories) ?? '';
    case VaultFlowKind.transfer:
      final t = d.entry;
      if (t == null) return '';
      final other = leg.accountId == t.accountId
          ? (t.toAccountId ?? '')
          : t.accountId;
      final name = vaultAccountName(other, accounts);
      return leg.signed.isNegative ? 'To $name' : 'From $name';
    case VaultFlowKind.openingCapital:
    case VaultFlowKind.capitalAdded:
    case VaultFlowKind.withdrawal:
      return 'Owner';
    case VaultFlowKind.vaultReversal:
    case VaultFlowKind.loanReversal:
      // A reversal of a reversal never counts (`vaultFlows`).
      return '';
  }
}

String _loanParty(LedgerTransaction? t) =>
    t == null ? '' : '${t.borrowerName} · ${activityLoanNumber(t.loanNo)}';

String? _categoryName(String? id, List<VaultCategory> categories) {
  if (id == null) return null;
  final preset = presetExpenseCategory(id);
  if (preset != null) return preset.name;
  for (final c in categories) {
    if (c.id == id) return c.name;
  }
  return null;
}
