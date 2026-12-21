import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/xirr.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/application/ledger_providers.dart'
    show companyContractEventsProvider;
import 'package:nordic_ledger/features/promises/application/promise_providers.dart'
    show companyPromisesProvider;
import 'package:nordic_ledger/features/vault/application/vault_xirr_providers.dart';
import 'package:nordic_ledger/features/vault/data/vault_ledger_repository.dart';
import 'package:nordic_ledger/features/vault/data/vault_statement_pdf.dart'
    show vaultPdfXirr;
import 'package:nordic_ledger/core/money/inr_format.dart'
    show groupIndianDecimal;

import '../../domain/ledger/ledger_fixtures.dart'
    show installment, makeContract, tx;
import '../../domain/ledger/promise_fixtures.dart' show promiseDoc;
import '../../domain/vault/vault_fixtures.dart';
import 'vault_test_support.dart' show rs;
import 'vault_ui_support.dart';

// Task 17: the XIRR re-solves (same debounce as the other Vault changes)
// when a promise or a contract event is recorded, and collectors never
// attach those listeners through it. Also the en_IN grouping of very large
// rates.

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
  ).copyWith(recordedAt: kSynced),
  tx(
    'c1',
    rs(60000),
    const CivilDate(2026, 10, 1),
    id: 'c1-pay',
  ).copyWith(recordedAt: kSynced),
];

/// The last ₹50,000 was due 1 Dec 2026: 120 days overdue on 31 Mar 2027,
/// so the loan is valued at ₹0 (G-4: lending −63.9%).
VaultLedgerData _ledger() => VaultLedgerData(
  contracts: <Contract>[_loan],
  installments: <Installment>[
    installment(_loan, 1, const CivilDate(2026, 10, 1), rs(60000)),
    installment(_loan, 2, const CivilDate(2026, 12, 1), rs(50000)),
  ],
  transactions: _txs(),
  events: const <ContractEvent>[],
  promises: const <Promise>[],
);

List<VaultEntry> _entries() => <VaultEntry>[
  synced(
    entry(VaultEntryType.openingCapital, rs(500000), _start, id: 'open-cash'),
  ),
];

/// A promise recorded today for the whole overdue ₹50,000.
final Promise _promise = promiseDoc(
  'p1',
  contractId: 'c1',
  amount: rs(50000),
  recordedOn: _yearEnd,
  loanNo: 7,
);

Future<void> _drain() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('formatXirrRate: en_IN digit grouping', () {
    test('very large rates are grouped 2-2-3', () {
      expect(formatXirrRate(const XirrResult.ok(1234.567)), '1,23,456.7%');
      expect(formatXirrRate(const XirrResult.ok(-1234.567)), '−1,23,456.7%');
      expect(formatXirrRate(const XirrResult.ok(9.999)), '999.9%');
      expect(formatXirrRate(const XirrResult.ok(10)), '1,000.0%');
      expect(formatXirrRate(const XirrResult.ok(123456.789)), '1,23,45,678.9%');
      // The PDF prints what the screen shows.
      expect(vaultPdfXirr(const XirrResult.ok(1234.567)), '1,23,456.7%');
      expect(groupIndianDecimal('12'), '12');
      expect(groupIndianDecimal('1e+21'), '1e+21');
      // Small rates are unchanged.
      expect(formatXirrRate(const XirrResult.ok(0.14096)), '14.1%');
    });
  });

  group('vaultXirrProvider: promises and contract events', () {
    late StreamController<List<Promise>> promises;
    late StreamController<List<ContractEvent>> events;

    setUp(() {
      promises = StreamController<List<Promise>>()..add(const <Promise>[]);
      events = StreamController<List<ContractEvent>>()
        ..add(const <ContractEvent>[]);
    });
    // Not awaited: an unlistened controller (the collector case) never
    // completes its close future.
    tearDown(() {
      unawaited(promises.close());
      unawaited(events.close());
    });

    VaultScenario scenario() => VaultScenario(
      entries: _entries(),
      loanTxs: _txs(),
      ledger: _ledger(),
      promisesStream: promises.stream,
      eventsStream: events.stream,
    );

    ProviderContainer container(VaultScenario s, {Role role = Role.owner}) {
      final c = ProviderContainer(
        overrides: s.overrides(role: role, today: _yearEnd),
      );
      addTearDown(c.dispose);
      return c;
    }

    test(
      'a recorded promise re-solves: the shielded loan is valued again',
      () async {
        final s = scenario();
        final c = container(s);
        final sub = c.listen(vaultXirrProvider(_fy), (_, _) {});
        addTearDown(sub.close);
        final first = (await c.read(vaultXirrProvider(_fy).future))!;
        expect(first.excludedLoanCount, 1);
        await _drain();
        // The listeners' first delivery does not re-load.
        expect(s.ledgerRepo.loads, 1);

        // Recorded on the device: not in the FY load, only in the live list.
        promises.add(<Promise>[_promise]);
        await _drain();
        expect(s.ledgerRepo.loads, 2);
        final second = c.read(vaultXirrProvider(_fy)).value!;
        expect(second.excludedLoanCount, 0);
        expect(second.lending.rate!, isNot(closeTo(first.lending.rate!, 1e-6)));
      },
    );

    test('a recorded contract event re-loads and re-solves', () async {
      final s = scenario();
      final c = container(s);
      final sub = c.listen(vaultXirrProvider(_fy), (_, _) {});
      addTearDown(sub.close);
      await c.read(vaultXirrProvider(_fy).future);
      await _drain();
      expect(s.ledgerRepo.loads, 1);

      events.add(<ContractEvent>[]);
      await _drain();
      expect(s.ledgerRepo.loads, 2);
    });

    test('the same promise list again does not re-solve', () async {
      final s = scenario();
      final c = container(s);
      final sub = c.listen(vaultXirrProvider(_fy), (_, _) {});
      addTearDown(sub.close);
      await c.read(vaultXirrProvider(_fy).future);
      await _drain();
      final list = <Promise>[_promise];
      promises.add(list);
      await _drain();
      expect(s.ledgerRepo.loads, 2);
      promises.add(list);
      await _drain();
      expect(s.ledgerRepo.loads, 2);
    });

    test(
      'a collector: no promise or contract-event listener attached',
      () async {
        final s = scenario();
        final c = container(s, role: Role.collector);
        expect(await c.read(vaultXirrProvider(_fy).future), isNull);
        expect(c.exists(companyPromisesProvider), isFalse);
        expect(c.exists(companyContractEventsProvider), isFalse);
        expect(s.ledgerRepo.loads, 0);
      },
    );
  });
}
