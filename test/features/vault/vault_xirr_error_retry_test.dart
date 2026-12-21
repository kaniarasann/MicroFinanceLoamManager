// Sprint 6 Bug 1 regression: a first-load XIRR error retries on the next Vault change.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/vault/application/vault_xirr_providers.dart';
import 'package:nordic_ledger/features/vault/data/vault_ledger_repository.dart';

import '../../domain/ledger/ledger_fixtures.dart'
    show installment, makeContract, tx;
import '../../domain/vault/vault_fixtures.dart';
import 'vault_test_support.dart' show rs;
import 'vault_ui_support.dart';

const CivilDate _start = CivilDate(2026, 4, 1);
const CivilDate _yearEnd = CivilDate(2027, 3, 31);
const FinancialYear _fy = FinancialYear(2026);

final Contract _loan = makeContract(
  id: 'c1',
  loanNo: 7,
  borrowerName: 'Anita Sharma',
  sanctioned: rs(110000),
  installment: rs(60000),
  frequency: Frequency.monthly,
  weekday: null,
  monthDay: 1,
  firstDue: const CivilDate(2026, 10, 1),
  disbursedOn: _start,
  netDisbursed: rs(100000),
);

List<LedgerTransaction> _txs() => <LedgerTransaction>[
  tx(
    'c1',
    rs(100000),
    _start,
    type: TxType.disbursement,
    id: 'c1-disb',
  ).copyWith(recordedAt: kSynced, loanNo: 7, borrowerName: 'Anita Sharma'),
  tx(
    'c1',
    rs(60000),
    const CivilDate(2026, 10, 1),
    id: 'c1-pay',
  ).copyWith(recordedAt: kSynced, loanNo: 7, borrowerName: 'Anita Sharma'),
];

VaultLedgerData _ledger({bool complete = true}) => VaultLedgerData(
  contracts: <Contract>[_loan],
  installments: <Installment>[
    installment(_loan, 1, const CivilDate(2026, 10, 1), rs(60000)),
    installment(_loan, 2, const CivilDate(2027, 4, 1), rs(50000)),
  ],
  transactions: _txs(),
  events: const <ContractEvent>[],
  promises: const <Promise>[],
  complete: complete,
);

List<VaultEntry> _entries() => <VaultEntry>[
  synced(
    entry(VaultEntryType.openingCapital, rs(500000), _start, id: 'open-cash'),
  ),
];

void main() {
  test('Q1 after a first-load error, a later Vault change retries (the '
      'banner promises "It will try again when the Vault changes")', () async {
    final entries = StreamController<List<VaultEntry>>()..add(_entries());
    addTearDown(entries.close);
    final s = VaultScenario(
      entries: _entries(),
      entriesStream: entries.stream,
      loanTxs: _txs(),
      ledger: _ledger(),
    );
    final c = ProviderContainer(overrides: s.overrides(today: _yearEnd));
    addTearDown(c.dispose);
    s.ledgerRepo.failWith = StateError('boom');
    final sub = c.listen(vaultXirrProvider(_fy), (_, _) {});
    addTearDown(sub.close);
    await expectLater(
      c.read(vaultXirrProvider(_fy).future),
      throwsA(isA<StateError>()),
    );
    expect(s.ledgerRepo.loads, 1);

    // The cause goes away and the owner records an expense.
    s.ledgerRepo.failWith = null;
    entries.add(<VaultEntry>[
      ..._entries(),
      synced(
        entry(
          VaultEntryType.capitalAdded,
          rs(1000),
          const CivilDate(2027, 1, 1),
          id: 'cap-1',
        ),
      ),
    ]);
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(s.ledgerRepo.loads, 2, reason: 'no retry after the change');
    expect(c.read(vaultXirrProvider(_fy)).value, isNotNull);
  });
}
