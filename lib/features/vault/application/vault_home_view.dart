import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/activity/activity_builder.dart'
    show activityLoanNumber, vaultEntryTypeLabel;
import '../../../domain/ledger/financial_year.dart';
import '../../../domain/ledger/vault_accounts.dart';
import '../../../domain/ledger/vault_ledger.dart';
import '../../../domain/ledger/vault_statement.dart' show vaultAccountName;
import '../../../domain/models/models.dart';
import 'vault_providers.dart';

// The account / kind labels moved to the domain (Task 15) so the statement
// shares them; re-exported so every screen keeps one import.
export '../../../domain/ledger/vault_statement.dart'
    show vaultAccountName, vaultAccountsShown, vaultFlowKindLabel;

part 'vault_home_view.g.dart';

// What the Vault home lists (2026-12-17 run, Task 7). Pure helpers over
// `vaultFlows` (the single source): the screen renders these rows and the
// `vaultYearSummary` figures, and does no maths of its own.

/// The type filter of the itemised list (F-7).
enum VaultItemFilter {
  all,
  opening,
  capital,
  lender,
  withdrawal,
  expense,
  transfer,
  loanPayout,
  collection,
  reversal;

  /// Sentence-case chip / menu label.
  String get label => switch (this) {
    VaultItemFilter.all => 'All types',
    VaultItemFilter.opening => 'Opening capital',
    VaultItemFilter.capital => 'Capital added',
    VaultItemFilter.lender => 'Lender money',
    VaultItemFilter.withdrawal => 'Withdrawals',
    VaultItemFilter.expense => 'Expenses',
    VaultItemFilter.transfer => 'Transfers',
    VaultItemFilter.loanPayout => 'Loans paid out',
    VaultItemFilter.collection => 'Collections',
    VaultItemFilter.reversal => 'Reversals',
  };

  bool matches(VaultFlowKind kind) => switch (this) {
    VaultItemFilter.all => true,
    VaultItemFilter.opening => kind == VaultFlowKind.openingCapital,
    VaultItemFilter.capital => kind == VaultFlowKind.capitalAdded,
    VaultItemFilter.lender =>
      kind == VaultFlowKind.lenderReceived ||
          kind == VaultFlowKind.lenderPrincipalRepaid ||
          kind == VaultFlowKind.lenderInterestPaid,
    VaultItemFilter.withdrawal => kind == VaultFlowKind.withdrawal,
    VaultItemFilter.expense => kind == VaultFlowKind.expense,
    VaultItemFilter.transfer => kind == VaultFlowKind.transfer,
    VaultItemFilter.loanPayout => kind == VaultFlowKind.loanDisbursement,
    VaultItemFilter.collection => kind == VaultFlowKind.loanCollection,
    VaultItemFilter.reversal =>
      kind == VaultFlowKind.vaultReversal || kind == VaultFlowKind.loanReversal,
  };
}

/// "Reversed" / "Reversal" marker of a row (C-3).
enum VaultItemMarker { none, reversed, reversal }

/// One row of the itemised list.
final class VaultItem {
  const VaultItem({
    required this.flow,
    required this.title,
    required this.accountLabel,
    required this.signed,
    required this.amount,
    required this.marker,
    required this.pending,
    this.note,
  });

  /// The (first) flow behind the row: its source entry / tx, for the
  /// reversal sheet (Task 8) or the loan link.
  final VaultFlow flow;

  /// "Expense · Fuel", "Collection · Meena S. · Loan #04".
  final String title;

  /// "Cash", or "Cash → HDFC Current ··4521" for a transfer shown across
  /// all accounts.
  final String accountLabel;

  /// + into / − out of the filtered account; null for a transfer listed
  /// across all accounts (money moved between the owner's own accounts).
  final Money? signed;

  /// The unsigned amount.
  final Money amount;
  final VaultItemMarker marker;

  /// Written on this phone and not yet acknowledged by the server
  /// (`recordedAt` is still the pending server timestamp).
  final bool pending;
  final String? note;

  CivilDate get date => flow.date;
  String get sourceId => flow.sourceId;
  VaultEntry? get entry => flow.entry;
  LedgerTransaction? get tx => flow.tx;

  /// A Vault entry that may still be reversed (Task 8): not loan money,
  /// not a reversal and not already reversed.
  bool get reversible =>
      entry != null && marker == VaultItemMarker.none && !entry!.isReversal;
}

/// The itemised list of [window], newest first (F-7, C-3).
///
/// - [accountId] null: every account. A transfer (or the reversal of one)
///   is then one row "A → B" with no sign: it moves money between the
///   owner's own accounts and never changes the total (B-2).
/// - [accountId] set: that account's flows only, each signed.
///
/// Opening capital is listed on the Vault start (it is the start FY's
/// opening balance, never an inflow). [allFlows] (every flow, any date)
/// names the original of a reversal that falls in another year.
List<VaultItem> vaultItems({
  required List<VaultFlow> allFlows,
  required DateWindow window,
  required List<VaultAccount> accounts,
  required List<VaultCategory> categories,
  String? accountId,
  VaultItemFilter filter = VaultItemFilter.all,
  Map<String, String> lenderNames = const <String, String>{},
}) {
  final sources = <String, VaultFlow>{};
  for (final f in allFlows) {
    sources.putIfAbsent(f.sourceId, () => f);
  }
  final rows = <VaultItem>[];
  final merged = <String>{};
  for (final f in allFlows) {
    if (!window.contains(f.date) || !filter.matches(f.kind)) continue;
    if (accountId != null && f.accountId != accountId) continue;
    final isTransferLeg = _transferOf(f, sources) != null;
    if (accountId == null && isTransferLeg) {
      // Both legs share the source id: one row for the pair.
      if (!merged.add(f.sourceId)) continue;
      final t = _transferOf(f, sources)!;
      rows.add(
        _item(
          f,
          sources,
          categories,
          lenderNames,
          accountLabel:
              '${vaultAccountName(t.accountId, accounts)} → '
              '${vaultAccountName(t.toAccountId ?? '', accounts)}',
          signed: null,
        ),
      );
      continue;
    }
    rows.add(
      _item(
        f,
        sources,
        categories,
        lenderNames,
        accountLabel: vaultAccountName(f.accountId, accounts),
        signed: f.signed,
      ),
    );
  }
  return rows.reversed.toList(growable: false);
}

/// The transfer entry behind [f] (a transfer leg, or a reversal leg of a
/// transfer), else null.
VaultEntry? _transferOf(VaultFlow f, Map<String, VaultFlow> sources) {
  if (f.kind == VaultFlowKind.transfer) return f.entry;
  if (f.kind == VaultFlowKind.vaultReversal) {
    final original = sources[f.reverses]?.entry;
    if (original?.type == VaultEntryType.transfer) return original;
  }
  return null;
}

VaultItem _item(
  VaultFlow f,
  Map<String, VaultFlow> sources,
  List<VaultCategory> categories,
  Map<String, String> lenderNames, {
  required String accountLabel,
  required Money? signed,
}) {
  final recordedAt = f.entry != null ? f.entry!.recordedAt : f.tx?.recordedAt;
  final note = f.entry?.isReversal ?? false ? f.entry!.reason : f.entry?.note;
  return VaultItem(
    flow: f,
    title: _title(f, sources, categories, lenderNames),
    accountLabel: accountLabel,
    signed: signed,
    amount: f.signed.abs(),
    marker: f.reverses != null
        ? VaultItemMarker.reversal
        : (f.reversedBy != null
              ? VaultItemMarker.reversed
              : VaultItemMarker.none),
    pending: recordedAt == null,
    note: (note == null || note.trim().isEmpty) ? null : note.trim(),
  );
}

String _title(
  VaultFlow f,
  Map<String, VaultFlow> sources,
  List<VaultCategory> categories,
  Map<String, String> lenderNames,
) {
  switch (f.kind) {
    case VaultFlowKind.vaultReversal:
    case VaultFlowKind.loanReversal:
      final original = sources[f.reverses];
      return original == null
          ? 'Reversal'
          : 'Reversal · ${_title(original, sources, categories, lenderNames)}';
    case VaultFlowKind.loanDisbursement:
      return 'Loan paid out${_loanSuffix(f.tx)}';
    case VaultFlowKind.loanCollection:
      return 'Collection${_loanSuffix(f.tx)}';
    case VaultFlowKind.expense:
      final category = _categoryName(f.entry?.categoryId, categories);
      return category == null ? 'Expense' : 'Expense · $category';
    case VaultFlowKind.lenderReceived:
    case VaultFlowKind.lenderPrincipalRepaid:
    case VaultFlowKind.lenderInterestPaid:
      final e = f.entry;
      if (e == null) return 'Entry';
      final name = lenderNames[e.lenderId];
      final label = vaultEntryTypeLabel(e.type);
      return name == null ? label : '$label · $name';
    case VaultFlowKind.openingCapital:
    case VaultFlowKind.capitalAdded:
    case VaultFlowKind.withdrawal:
    case VaultFlowKind.transfer:
      final e = f.entry;
      return e == null ? 'Entry' : vaultEntryTypeLabel(e.type);
  }
}

String _loanSuffix(LedgerTransaction? t) =>
    t == null ? '' : ' · ${t.borrowerName} · ${activityLoanNumber(t.loanNo)}';

String? _categoryName(String? id, List<VaultCategory> categories) {
  if (id == null) return null;
  final preset = presetExpenseCategory(id);
  if (preset != null) return preset.name;
  for (final c in categories) {
    if (c.id == id) return c.name;
  }
  return null;
}

/// What the itemised list shows: a FY, an account (null = all) and a type.
final class VaultItemsQuery {
  const VaultItemsQuery({
    required this.fy,
    this.accountId,
    this.filter = VaultItemFilter.all,
  });

  final FinancialYear fy;
  final String? accountId;
  final VaultItemFilter filter;

  @override
  bool operator ==(Object other) =>
      other is VaultItemsQuery &&
      other.fy == fy &&
      other.accountId == accountId &&
      other.filter == filter;

  @override
  int get hashCode => Object.hash(fy, accountId, filter);
}

/// The itemised list for [query] (F-7). Loading / error follow
/// `vaultFlowsProvider`; empty for non-owners and before set-up.
@riverpod
AsyncValue<List<VaultItem>> vaultItemsList(Ref ref, VaultItemsQuery query) {
  final flows = ref.watch(vaultFlowsProvider);
  final settings = ref.watch(vaultSettingsProvider).value;
  final accounts =
      ref.watch(vaultAccountsProvider).value ?? const <VaultAccount>[];
  final categories =
      ref.watch(vaultCategoriesProvider).value ?? const <VaultCategory>[];
  final lenders =
      ref.watch(vaultLendersProvider).value ?? const <VaultLender>[];
  final today = ref.watch(todayProvider);
  if (flows.hasError) {
    return AsyncError<List<VaultItem>>(flows.error!, flows.stackTrace!);
  }
  if (!flows.hasValue || flows.isLoading) {
    return const AsyncLoading<List<VaultItem>>();
  }
  if (settings == null) return const AsyncData<List<VaultItem>>(<VaultItem>[]);
  return AsyncData<List<VaultItem>>(
    vaultItems(
      allFlows: flows.requireValue,
      window: vaultWindow(query.fy, settings.startOn, today),
      accounts: accounts,
      categories: categories,
      accountId: query.accountId,
      filter: query.filter,
      lenderNames: <String, String>{for (final l in lenders) l.id: l.name},
    ),
  );
}
