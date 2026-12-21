import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/contract.dart';
import '../models/enums.dart';
import '../models/ledger_transaction.dart';
import '../models/vault_account.dart';
import '../models/vault_entry.dart';
import '../models/vault_settings.dart';
import 'financial_year.dart';
import 'vault_accounts.dart';

/// What moved the money in one [VaultFlow]. The FY summary buckets each
/// flow by kind and sign: a positive flow is an inflow of its kind, a
/// negative one an outflow.
enum VaultFlowKind {
  /// Set-up capital. Always dated at the current Vault start and shown as
  /// the opening balance of the start's FY, never as an inflow.
  openingCapital,
  capitalAdded,
  lenderReceived,
  lenderPrincipalRepaid,
  lenderInterestPaid,
  withdrawal,
  expense,

  /// One leg of a transfer (− source, + destination).
  transfer,

  /// A leg of a Vault reversal entry: the negation of the original's leg.
  vaultReversal,

  /// A counting loan disbursement (−).
  loanDisbursement,

  /// A counting loan payment (+).
  loanCollection,

  /// A counting loan reversal: the negation of the original tx.
  loanReversal,
}

/// One signed movement of money in one account on one date. The single
/// source for balances, the FY summary, the statement and XIRR.
final class VaultFlow {
  const VaultFlow({
    required this.date,
    required this.accountId,
    required this.signed,
    required this.kind,
    required this.sourceId,
    this.entry,
    this.tx,
    this.reverses,
    this.reversedBy,
  });

  final CivilDate date;
  final String accountId;

  /// + into [accountId], − out of it.
  final Money signed;
  final VaultFlowKind kind;

  /// The id of the [entry] or [tx] behind this flow.
  final String sourceId;

  /// The Vault entry behind this flow (counterparty: lender, category,
  /// note, recorder), or null for loan money.
  final VaultEntry? entry;

  /// The loan tx behind this flow (counterparty: borrower + loan no), or
  /// null for a Vault entry.
  final LedgerTransaction? tx;

  /// Reversal flows: the id of the entry / tx this one cancels.
  final String? reverses;

  /// Set when a counting reversal cancels this flow's source: the
  /// reversal's id ("Reversed" marker).
  final String? reversedBy;

  bool get isInflow => signed.isPositive;
}

/// Balances per account as of a date, and their total.
final class VaultBalances {
  const VaultBalances(this.byAccount);

  final Map<String, Money> byAccount;

  Money get total => Money.sum(byAccount.values);

  /// The balance of [accountId] (₹0 when it has no flows).
  Money of(String accountId) => byAccount[accountId] ?? Money.zero;
}

/// One account's (or the total's) figures for a FY window.
final class VaultYearFigures {
  const VaultYearFigures({
    required this.opening,
    required this.inByKind,
    required this.outByKind,
    required this.closing,
  });

  /// Carry-forward: the closing of the day before the window, plus the
  /// set-up capital when the window starts on the Vault start (F-5, F-6).
  final Money opening;

  /// Inflows by kind (positive amounts). Never holds
  /// [VaultFlowKind.openingCapital].
  final Map<VaultFlowKind, Money> inByKind;

  /// Outflows by kind, as positive amounts.
  final Map<VaultFlowKind, Money> outByKind;

  /// As of the window's last day (today for the current FY).
  final Money closing;

  Money get totalIn => Money.sum(inByKind.values);
  Money get totalOut => Money.sum(outByKind.values);
}

/// The Vault screen / statement figures for one FY (F-7, H-2).
final class VaultYearSummary {
  const VaultYearSummary({
    required this.fy,
    required this.window,
    required this.byAccount,
    required this.total,
  });

  final FinancialYear fy;
  final DateWindow window;
  final Map<String, VaultYearFigures> byAccount;
  final VaultYearFigures total;
}

/// B-3: an outflow that takes [accountId] below ₹0 on its date. A warning
/// only; the save is never blocked.
final class NegativeBalanceWarning {
  const NegativeBalanceWarning({
    required this.accountId,
    required this.balance,
    required this.balanceAfter,
  });

  final String accountId;

  /// The balance at the end of the date before the outflow.
  final Money balance;

  /// [balance] − the outflow (< ₹0).
  final Money balanceAfter;
}

/// Every counting money movement of the Vault, oldest first (F-1).
///
/// **Vault entries.** Each entry yields its legs (+ for opening, capital
/// and lender money received; − for lender repayments and interest,
/// withdrawals and expenses; − source / + destination for a transfer).
/// `openingCapital` is always dated at [settings]' current `startOn`
/// whatever its stored date (A-3). Any other entry dated before the start
/// does not count. A reversal counts only when its original counts; its
/// legs are the negation of the original's, booked on the reversal's own
/// date (C-3, C-4), except that a reversal of opening capital follows the
/// opening to the current start (whatever its stored date), so the pair
/// always cancels from the first day. A reversal of a reversal, a second
/// reversal of one
/// entry, and a transfer with no destination are ignored.
///
/// **Loan money** (the counting rule, Section 2 §4). A loan tx counts when
/// it is a disbursement (−), payment (+) or reversal, its `paidOn` is on or
/// after the start, and its contract's [Contract.status] is not cancelled
/// (not `tx.contractActive`, which is also false on closed and rolled-over
/// loans). A contract missing from [contractsById] is treated as not
/// cancelled: its cash did move. A reversal counts only when the tx it
/// reverses counts: it takes the original's account and the opposite sign
/// and is dated on its own `paidOn` (F-3). Waivers, reschedules and
/// rollover settlements never count (E-4).
///
/// The account of a loan tx comes from [resolveTxAccount] with
/// [defaultBankId] (E-3).
List<VaultFlow> vaultFlows({
  required VaultSettings settings,
  required List<VaultAccount> accounts,
  required List<VaultEntry> entries,
  required List<LedgerTransaction> loanTxs,
  required Map<String, Contract> contractsById,
  required String? defaultBankId,
}) {
  final startOn = settings.startOn;
  final out = <_Sortable>[];

  // ---- Vault entries ----
  final countingEntries = <String, VaultEntry>{};
  for (final e in entries) {
    if (e.isReversal) continue;
    if (e.type != VaultEntryType.openingCapital && e.on.isBefore(startOn)) {
      continue;
    }
    if (e.type == VaultEntryType.transfer && e.toAccountId == null) continue;
    countingEntries[e.id] = e;
  }
  final entryReversals = <String, VaultEntry>{};
  for (final e in entries) {
    if (!e.isReversal) continue;
    final target = countingEntries[e.reversesEntryId];
    if (target == null) continue;
    final followsStart = target.type == VaultEntryType.openingCapital;
    if (!followsStart && e.on.isBefore(startOn)) continue;
    entryReversals.putIfAbsent(target.id, () => e);
  }
  for (final e in countingEntries.values) {
    final date = e.type == VaultEntryType.openingCapital ? startOn : e.on;
    final reversal = entryReversals[e.id];
    for (final leg in _entryLegs(e)) {
      out.add(
        _Sortable(
          VaultFlow(
            date: date,
            accountId: leg.accountId,
            signed: leg.signed,
            kind: leg.kind,
            sourceId: e.id,
            entry: e,
            reversedBy: reversal?.id,
          ),
          e.clientRecordedAt,
        ),
      );
    }
    if (reversal != null) {
      for (final leg in _entryLegs(e)) {
        out.add(
          _Sortable(
            VaultFlow(
              date: e.type == VaultEntryType.openingCapital
                  ? startOn
                  : reversal.on,
              accountId: leg.accountId,
              signed: -leg.signed,
              kind: VaultFlowKind.vaultReversal,
              sourceId: reversal.id,
              entry: reversal,
              reverses: e.id,
            ),
            reversal.clientRecordedAt,
          ),
        );
      }
    }
  }

  // ---- Loan money ----
  final accountIds = <String>{for (final a in accounts) a.id};
  bool counts(LedgerTransaction t) {
    if (t.paidOn.isBefore(startOn)) return false;
    return contractsById[t.contractId]?.status != ContractStatus.cancelled;
  }

  final countingTxs = <String, LedgerTransaction>{};
  for (final t in loanTxs) {
    if (t.type != TxType.disbursement && t.type != TxType.payment) continue;
    if (counts(t)) countingTxs[t.id] = t;
  }
  final txReversals = <String, LedgerTransaction>{};
  for (final t in loanTxs) {
    if (t.type != TxType.reversal || !counts(t)) continue;
    final target = t.reversesTxId;
    if (target == null || !countingTxs.containsKey(target)) continue;
    txReversals.putIfAbsent(target, () => t);
  }
  for (final t in countingTxs.values) {
    final accountId = resolveTxAccount(
      t,
      defaultBankId: defaultBankId,
      accountIds: accountIds,
    );
    final isPayout = t.type == TxType.disbursement;
    final signed = isPayout ? -t.amount : t.amount;
    final reversal = txReversals[t.id];
    out.add(
      _Sortable(
        VaultFlow(
          date: t.paidOn,
          accountId: accountId,
          signed: signed,
          kind: isPayout
              ? VaultFlowKind.loanDisbursement
              : VaultFlowKind.loanCollection,
          sourceId: t.id,
          tx: t,
          reversedBy: reversal?.id,
        ),
        t.clientRecordedAt,
      ),
    );
    if (reversal != null) {
      out.add(
        _Sortable(
          VaultFlow(
            date: reversal.paidOn,
            accountId: accountId,
            signed: -signed,
            kind: VaultFlowKind.loanReversal,
            sourceId: reversal.id,
            tx: reversal,
            reverses: t.id,
          ),
          reversal.clientRecordedAt,
        ),
      );
    }
  }

  for (var i = 0; i < out.length; i++) {
    out[i].seq = i;
  }
  out.sort(_Sortable.compare);
  return <VaultFlow>[for (final s in out) s.flow];
}

/// Balances per account as of the end of [asOf] (flows dated ≤ [asOf]).
/// Every id in [accountIds] is present (₹0 when it has no flows); an
/// account that only appears in [flows] is included too.
VaultBalances balancesAsOf(
  List<VaultFlow> flows,
  Iterable<String> accountIds,
  CivilDate asOf,
) {
  final map = <String, Money>{for (final id in accountIds) id: Money.zero};
  for (final f in flows) {
    if (f.date.isAfter(asOf)) continue;
    map[f.accountId] = (map[f.accountId] ?? Money.zero) + f.signed;
  }
  return VaultBalances(map);
}

/// The FY figures per account and in total (F-5, F-6, F-7) for
/// `vaultWindow(fy, startOn, today)`.
///
/// - **opening** = every flow dated before the window (the previous FY's
///   closing, carried forward with no stored close), plus the set-up
///   capital (net of any reversal of it, which is dated on the start too)
///   when the window starts on the Vault start, so a start's FY opens with
///   the set-up amounts (F-5);
/// - **in / out by kind** = the other flows inside the window, bucketed by
///   sign;
/// - **closing** = every flow dated ≤ the window's end; always
///   opening + in − out.
///
/// An empty window (a year wholly before the start or after today) has no
/// in / out and opening = closing = the balance at its end.
VaultYearSummary vaultYear(
  List<VaultFlow> flows,
  FinancialYear fy,
  CivilDate startOn,
  CivilDate today, {
  Iterable<String> accountIds = const <String>[],
}) {
  final window = vaultWindow(fy, startOn, today);
  final ids = <String>{...accountIds, for (final f in flows) f.accountId};
  final acc = <String, _YearAcc>{for (final id in ids) id: _YearAcc()};
  final total = _YearAcc();
  final openingIds = <String>{
    for (final f in flows)
      if (f.kind == VaultFlowKind.openingCapital) f.sourceId,
  };

  for (final f in flows) {
    final a = acc[f.accountId]!;
    if (f.date.isAfter(window.to)) continue;
    a.closing += f.signed.paise;
    total.closing += f.signed.paise;
    final inWindow = !window.isEmpty && !f.date.isBefore(window.from);
    final isOpening =
        !inWindow ||
        (f.date == window.from &&
            (f.kind == VaultFlowKind.openingCapital ||
                (f.kind == VaultFlowKind.vaultReversal &&
                    openingIds.contains(f.reverses))));
    if (isOpening) {
      a.opening += f.signed.paise;
      total.opening += f.signed.paise;
    } else {
      a.add(f);
      total.add(f);
    }
  }

  return VaultYearSummary(
    fy: fy,
    window: window,
    byAccount: <String, VaultYearFigures>{
      for (final e in acc.entries) e.key: e.value.build(),
    },
    total: total.build(),
  );
}

/// B-3: the warning for taking [outflow] out of [accountId] on [date], or
/// null when the balance stays ≥ ₹0 (or there is no outflow). The balance
/// counts every flow dated ≤ [date].
NegativeBalanceWarning? negativeBalanceWarning(
  List<VaultFlow> flows,
  String accountId,
  CivilDate date,
  Money outflow,
) {
  if (!outflow.isPositive) return null;
  final balance = balancesAsOf(flows, <String>[accountId], date).of(accountId);
  final after = balance - outflow;
  if (!after.isNegative) return null;
  return NegativeBalanceWarning(
    accountId: accountId,
    balance: balance,
    balanceAfter: after,
  );
}

/// A-3: the earliest entry that blocks moving the Vault start to
/// [newStart], or null when the change is allowed.
///
/// An entry blocks when it is not opening capital (which always follows
/// the start), is dated before [newStart], and its effect would be lost:
/// - an entry that has been reversed does not block (it and its reversal
///   drop out together, whatever the reversal's date);
/// - a reversal never blocks: a reversal of an ordinary entry drops out
///   with its original (dated no later), and a reversal of opening
///   capital follows the opening to the new start.
///
/// Ties on the date are broken by id, so the message is stable.
VaultEntry? startDateChangeBlocker(
  List<VaultEntry> entries,
  CivilDate newStart,
) {
  final reversed = <String>{
    for (final e in entries)
      if (e.isReversal && e.reversesEntryId != null) e.reversesEntryId!,
  };
  VaultEntry? earliest;
  for (final e in entries) {
    if (e.type == VaultEntryType.openingCapital) continue;
    if (!e.on.isBefore(newStart)) continue;
    if (reversed.contains(e.id)) continue;
    if (e.isReversal) continue;
    if (earliest == null ||
        e.on.isBefore(earliest.on) ||
        (e.on == earliest.on && e.id.compareTo(earliest.id) < 0)) {
      earliest = e;
    }
  }
  return earliest;
}

// ---------------------------------------------------------------------------

final class _Leg {
  const _Leg(this.accountId, this.signed, this.kind);

  final String accountId;
  final Money signed;
  final VaultFlowKind kind;
}

/// The flow kind of each non-reversal entry type.
const Map<VaultEntryType, VaultFlowKind> _kindOf =
    <VaultEntryType, VaultFlowKind>{
      VaultEntryType.openingCapital: VaultFlowKind.openingCapital,
      VaultEntryType.capitalAdded: VaultFlowKind.capitalAdded,
      VaultEntryType.lenderReceived: VaultFlowKind.lenderReceived,
      VaultEntryType.lenderPrincipalRepaid: VaultFlowKind.lenderPrincipalRepaid,
      VaultEntryType.lenderInterestPaid: VaultFlowKind.lenderInterestPaid,
      VaultEntryType.withdrawal: VaultFlowKind.withdrawal,
      VaultEntryType.expense: VaultFlowKind.expense,
      VaultEntryType.transfer: VaultFlowKind.transfer,
    };

/// The entry types that add money to their account (C-1).
const Set<VaultEntryType> _inflowTypes = <VaultEntryType>{
  VaultEntryType.openingCapital,
  VaultEntryType.capitalAdded,
  VaultEntryType.lenderReceived,
};

/// The legs of a non-reversal entry (the caller filters out reversals and
/// transfers with no destination).
List<_Leg> _entryLegs(VaultEntry e) {
  final a = e.amount;
  final kind = _kindOf[e.type]!;
  if (e.type == VaultEntryType.transfer) {
    return <_Leg>[_Leg(e.accountId, -a, kind), _Leg(e.toAccountId!, a, kind)];
  }
  return <_Leg>[
    _Leg(e.accountId, _inflowTypes.contains(e.type) ? a : -a, kind),
  ];
}

/// Sort key: date, opening capital first, then recording time, then id,
/// then leg order (stable).
final class _Sortable {
  _Sortable(this.flow, this.recordedAt);

  final VaultFlow flow;
  final DateTime recordedAt;

  /// Insertion order, set just before sorting (List.sort is not stable).
  int seq = 0;

  static int compare(_Sortable a, _Sortable b) {
    final byDate = a.flow.date.compareTo(b.flow.date);
    if (byDate != 0) return byDate;
    final aOpen = a.flow.kind == VaultFlowKind.openingCapital ? 0 : 1;
    final bOpen = b.flow.kind == VaultFlowKind.openingCapital ? 0 : 1;
    if (aOpen != bOpen) return aOpen - bOpen;
    final byTime = a.recordedAt.compareTo(b.recordedAt);
    if (byTime != 0) return byTime;
    final byId = a.flow.sourceId.compareTo(b.flow.sourceId);
    if (byId != 0) return byId;
    return a.seq - b.seq;
  }
}

final class _YearAcc {
  int opening = 0;
  int closing = 0;
  final Map<VaultFlowKind, int> ins = <VaultFlowKind, int>{};
  final Map<VaultFlowKind, int> outs = <VaultFlowKind, int>{};

  void add(VaultFlow f) {
    final p = f.signed.paise;
    if (p >= 0) {
      ins[f.kind] = (ins[f.kind] ?? 0) + p;
    } else {
      outs[f.kind] = (outs[f.kind] ?? 0) - p;
    }
  }

  VaultYearFigures build() => VaultYearFigures(
    opening: Money(opening),
    inByKind: <VaultFlowKind, Money>{
      for (final e in ins.entries) e.key: Money(e.value),
    },
    outByKind: <VaultFlowKind, Money>{
      for (final e in outs.entries) e.key: Money(e.value),
    },
    closing: Money(closing),
  );
}
