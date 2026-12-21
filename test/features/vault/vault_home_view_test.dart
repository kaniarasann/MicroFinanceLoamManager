import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/vault_ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/vault/application/vault_home_view.dart';

import '../../domain/vault/vault_fixtures.dart';
import 'vault_test_support.dart' show rs;
import 'vault_ui_support.dart';

void main() {
  final s = VaultScenario();
  final flows = vaultFlows(
    settings: vaultSettings(s.startOn),
    accounts: s.accounts,
    entries: s.entries,
    loanTxs: s.loanTxs,
    contractsById: const <String, Contract>{},
    defaultBankId: hdfc,
  );
  const today = CivilDate(2026, 12, 17);
  final window = vaultWindow(const FinancialYear(2026), s.startOn, today);

  List<VaultItem> items({
    String? accountId,
    VaultItemFilter filter = VaultItemFilter.all,
    List<VaultCategory> categories = const <VaultCategory>[],
    DateWindow? w,
  }) => vaultItems(
    allFlows: flows,
    window: w ?? window,
    accounts: s.accounts,
    categories: categories,
    accountId: accountId,
    filter: filter,
  );

  test('every account: newest first, a transfer is one unsigned row', () {
    final rows = items();
    expect(rows.map((VaultItem i) => i.sourceId).toList(), <String>[
      'rev-fuel',
      'fuel',
      'move',
      'capital',
      'collect',
      'payout',
      'open-hdfc',
      'open-cash',
    ]);
    final move = rows.firstWhere((VaultItem i) => i.sourceId == 'move');
    expect(move.signed, isNull);
    expect(move.amount, rs(200000));
    expect(move.accountLabel, 'Cash → HDFC Current ··4521');
    expect(move.title, 'Transfer');
  });

  test('titles: expense category, loan money with borrower and loan no, '
      'reversal names its original', () {
    final rows = {for (final i in items()) i.sourceId: i};
    expect(rows['fuel']!.title, 'Expense · Fuel');
    expect(rows['fuel']!.note, 'Bike fuel');
    expect(rows['payout']!.title, 'Loan paid out · Meena S. · Loan #04');
    expect(rows['payout']!.signed, -rs(100000));
    expect(rows['collect']!.title, 'Collection · Meena S. · Loan #04');
    expect(rows['collect']!.accountLabel, 'HDFC Current ··4521');
    expect(rows['rev-fuel']!.title, 'Reversal · Expense · Fuel');
    expect(rows['rev-fuel']!.note, 'Entered twice');
    expect(rows['open-cash']!.title, 'Opening capital');
  });

  test('a custom category is named; an unknown one is plain "Expense"', () {
    final custom = synced(
      entry(
        VaultEntryType.expense,
        rs(500),
        const CivilDate(2026, 12, 2),
        id: 'tea',
        categoryId: 'cat-tea',
      ),
    );
    final f = vaultFlows(
      settings: vaultSettings(s.startOn),
      accounts: s.accounts,
      entries: <VaultEntry>[custom],
      loanTxs: const <LedgerTransaction>[],
      contractsById: const <String, Contract>{},
      defaultBankId: hdfc,
    );
    List<VaultItem> rows(List<VaultCategory> cats) => vaultItems(
      allFlows: f,
      window: window,
      accounts: s.accounts,
      categories: cats,
    );
    expect(rows(const <VaultCategory>[]).single.title, 'Expense');
    final tea = VaultCategory(
      id: 'cat-tea',
      name: 'Tea',
      nameLower: 'tea',
      activityId: 'a',
      recordedBy: 'u',
      recordedByName: 'K',
      clientRecordedAt: vt0,
      deviceId: 'd',
    );
    expect(rows(<VaultCategory>[tea]).single.title, 'Expense · Tea');
  });

  test('markers: Reversed / Reversal; pending = no server timestamp', () {
    final rows = {for (final i in items()) i.sourceId: i};
    expect(rows['fuel']!.marker, VaultItemMarker.reversed);
    expect(rows['fuel']!.reversible, isFalse);
    expect(rows['rev-fuel']!.marker, VaultItemMarker.reversal);
    expect(rows['rev-fuel']!.reversible, isFalse);
    expect(rows['capital']!.pending, isTrue);
    expect(rows['capital']!.reversible, isTrue);
    expect(rows['move']!.pending, isFalse);
    expect(rows['collect']!.pending, isFalse);
    expect(rows['collect']!.reversible, isFalse, reason: 'loan money');
  });

  test('one account: its legs only, signed', () {
    final cash = items(accountId: 'cash');
    final move = cash.firstWhere((VaultItem i) => i.sourceId == 'move');
    expect(move.signed, -rs(200000));
    expect(move.accountLabel, 'Cash');
    expect(cash.any((VaultItem i) => i.sourceId == 'collect'), isFalse);
    final bank = items(accountId: hdfc);
    expect(
      bank.firstWhere((VaultItem i) => i.sourceId == 'move').signed,
      rs(200000),
    );
  });

  test('type filters', () {
    List<String> ids(VaultItemFilter f) => <String>[
      for (final i in items(filter: f)) i.sourceId,
    ];
    expect(ids(VaultItemFilter.opening), <String>['open-hdfc', 'open-cash']);
    expect(ids(VaultItemFilter.capital), <String>['capital']);
    expect(ids(VaultItemFilter.expense), <String>['fuel']);
    expect(ids(VaultItemFilter.transfer), <String>['move']);
    expect(ids(VaultItemFilter.loanPayout), <String>['payout']);
    expect(ids(VaultItemFilter.collection), <String>['collect']);
    expect(ids(VaultItemFilter.reversal), <String>['rev-fuel']);
    expect(ids(VaultItemFilter.lender), isEmpty);
    expect(ids(VaultItemFilter.withdrawal), isEmpty);
    for (final f in VaultItemFilter.values) {
      expect(f.label, isNotEmpty);
      expect(f.label, isNot(f.label.toUpperCase()));
    }
  });

  test('the window bounds the list (a later reversal of a transfer is one '
      'row naming both accounts)', () {
    final move = synced(
      entry(
        VaultEntryType.transfer,
        rs(1000),
        const CivilDate(2026, 12, 1),
        id: 'm2',
        toAccountId: hdfc,
      ),
    );
    final f = vaultFlows(
      settings: vaultSettings(s.startOn),
      accounts: s.accounts,
      entries: <VaultEntry>[
        move,
        synced(reversalOf(move, const CivilDate(2026, 12, 5))),
      ],
      loanTxs: const <LedgerTransaction>[],
      contractsById: const <String, Contract>{},
      defaultBankId: hdfc,
    );
    final rows = vaultItems(
      allFlows: f,
      window: const DateWindow(CivilDate(2026, 12, 3), CivilDate(2026, 12, 9)),
      accounts: s.accounts,
      categories: const <VaultCategory>[],
    );
    expect(rows, hasLength(1));
    expect(rows.single.title, 'Reversal · Transfer');
    expect(rows.single.accountLabel, 'Cash → HDFC Current ··4521');
    expect(rows.single.signed, isNull);
  });

  test('vaultAccountsShown: Cash first, banks by name, idle archived banks '
      'hidden', () {
    final accounts = <VaultAccount>[
      vaultAccount('zeta', name: 'Zeta Bank'),
      vaultAccount('old', name: 'Old Bank', archived: true),
      vaultAccount(hdfc, name: 'HDFC Current'),
      vaultAccount('cash'),
    ];
    final summary = vaultYear(
      flows,
      const FinancialYear(2026),
      s.startOn,
      today,
      accountIds: <String>[for (final a in accounts) a.id],
    );
    expect(
      vaultAccountsShown(accounts, summary).map((VaultAccount a) => a.id),
      <String>['cash', hdfc, 'zeta'],
    );
    expect(
      vaultAccountsShown(<VaultAccount>[
        vaultAccount(hdfc, name: 'HDFC Current', archived: true),
        vaultAccount('cash'),
      ], summary).map((VaultAccount a) => a.id),
      <String>['cash', hdfc],
      reason: 'an archived bank that moved money this year stays listed',
    );
  });

  test('kind labels are sentence case and name the direction of a '
      'transfer', () {
    expect(
      vaultFlowKindLabel(VaultFlowKind.transfer, inflow: true),
      'Transfers in',
    );
    expect(
      vaultFlowKindLabel(VaultFlowKind.transfer, inflow: false),
      'Transfers out',
    );
    for (final k in VaultFlowKind.values) {
      final l = vaultFlowKindLabel(k, inflow: true);
      expect(l[0], l[0].toUpperCase());
      expect(l.substring(1), l.substring(1).toLowerCase());
    }
    expect(vaultAccountName('gone', s.accounts), 'Unknown account');
    expect(vaultAccountName('cash', const <VaultAccount>[]), 'Cash');
  });
}
