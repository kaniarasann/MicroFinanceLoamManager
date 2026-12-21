import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/vault_ledger.dart';
import 'package:nordic_ledger/domain/ledger/vault_statement.dart';
import 'package:nordic_ledger/domain/ledger/xirr.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../ledger/ledger_fixtures.dart';
import 'vault_fixtures.dart';

/// A mid-year Vault (start 15 Jun 2026, today 10 Jan 2027) with every
/// statement row shape: opening, capital, lender money, expenses (preset,
/// custom and reversed), a transfer, a withdrawal, a loan payout, a
/// reversed collection and a UPI collection to the default bank.
final class StatementBook {
  StatementBook({
    this.start = const CivilDate(2026, 6, 15),
    this.today = const CivilDate(2027, 1, 10),
  });

  final CivilDate start;
  final CivilDate today;

  static const String lenderId = 'l1';

  final List<VaultAccount> accounts = <VaultAccount>[
    vaultAccount('cash'),
    vaultAccount(hdfc, name: 'HDFC'),
    vaultAccount('old', name: 'Old bank', archived: true),
  ];

  final VaultCategory tea = VaultCategory(
    id: 'cat-tea',
    name: 'Office tea',
    nameLower: 'office tea',
    activityId: 'a',
    recordedBy: 'uid-owner',
    recordedByName: 'Kani',
    clientRecordedAt: vt0,
    deviceId: 'd',
  );

  final VaultLender lender = VaultLender(
    id: lenderId,
    name: 'Ramesh Capital',
    nameLower: 'ramesh capital',
    interestType: LenderInterestType.monthlyOnOutstanding,
    dueDay: 1,
    rates: <LenderRate>[
      const LenderRate(from: CivilDate(2026, 4, 1), rateBps: 150),
    ],
    activityId: 'act-l1',
    recordedBy: 'uid-owner',
    recordedByName: 'Kani',
    clientRecordedAt: vt0,
    deviceId: 'dev',
  );

  late final VaultEntry teaExpense = entry(
    VaultEntryType.expense,
    rs(250),
    d(2026, 7, 6),
    id: 'e-tea',
    categoryId: 'cat-tea',
  );

  late final List<VaultEntry> entries = <VaultEntry>[
    entry(
      VaultEntryType.openingCapital,
      rs(500000),
      d(2026, 6, 1),
      id: 'open-cash',
    ),
    entry(
      VaultEntryType.openingCapital,
      rs(2000000),
      d(2026, 6, 1),
      id: 'open-hdfc',
      accountId: hdfc,
    ),
    entry(
      VaultEntryType.capitalAdded,
      rs(100000),
      d(2026, 7, 1),
      id: 'e-cap',
      accountId: hdfc,
      note: '  Top-up  ',
    ),
    entry(
      VaultEntryType.lenderReceived,
      rs(200000),
      d(2026, 7, 1),
      id: 'e-lend',
      accountId: hdfc,
      lenderId: lenderId,
    ),
    entry(
      VaultEntryType.expense,
      rs(500),
      d(2026, 7, 5),
      id: 'e-fuel',
      categoryId: 'fuel',
      note: '=SUM(A1)',
    ),
    teaExpense,
    reversalOf(teaExpense, d(2026, 7, 7)),
    entry(
      VaultEntryType.transfer,
      rs(10000),
      d(2026, 7, 10),
      id: 'e-xfer',
      toAccountId: hdfc,
    ),
    entry(
      VaultEntryType.lenderInterestPaid,
      rs(3000),
      d(2026, 8, 1),
      id: 'e-int',
      accountId: hdfc,
      lenderId: lenderId,
    ),
    entry(
      VaultEntryType.withdrawal,
      const Money(2000050),
      d(2026, 8, 15),
      id: 'e-wd',
    ),
  ];

  final List<LedgerTransaction> txs = <LedgerTransaction>[
    tx('c1', rs(100000), d(2026, 7, 2), type: TxType.disbursement, id: 'disb'),
    tx('c1', rs(11000), d(2026, 8, 1), id: 'p1', mode: PaymentMode.cash),
    tx(
      'c1',
      rs(11000),
      d(2026, 8, 2),
      type: TxType.reversal,
      id: 'rev-p1',
      reversesTxId: 'p1',
      mode: PaymentMode.cash,
    ),
    tx('c1', rs(11000), d(2026, 9, 1), id: 'p2'),
  ];

  late final List<VaultFlow> flows = vaultFlows(
    settings: vaultSettings(start),
    accounts: accounts,
    entries: entries,
    loanTxs: txs,
    contractsById: const <String, Contract>{},
    defaultBankId: hdfc,
  );

  VaultStatement build({
    FinancialYear fy = const FinancialYear(2026),
    CivilDate? today,
    XirrResult lending = const XirrResult.ok(0.141),
    XirrResult net = const XirrResult.notEnoughData(),
    Map<String, String> namesByUid = const <String, String>{},
    List<VaultLender>? lenders,
  }) => buildVaultStatement(
    companyName: 'Test Lending Co, Madurai',
    fy: fy,
    startOn: start,
    today: today ?? this.today,
    flows: flows,
    accounts: accounts,
    entries: entries,
    lenders: lenders ?? <VaultLender>[lender],
    categories: <VaultCategory>[tea],
    xirrLending: lending,
    xirrNet: net,
    namesByUid: namesByUid,
  );
}
