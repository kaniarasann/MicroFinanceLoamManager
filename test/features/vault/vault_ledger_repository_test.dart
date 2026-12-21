import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/vault/data/vault_ledger_repository.dart';

import '../../domain/ledger/interest_fixtures.dart' as ifx;
import '../../domain/ledger/ledger_fixtures.dart';

const String _cid = 'co1';
const CivilDate _start = CivilDate(2025, 4, 1);
const CivilDate _today = CivilDate(2026, 12, 17);

/// FY 2025-26: the window is 1 Apr 2025 to 31 Mar 2026.
const FinancialYear _fy = FinancialYear(2025);

Contract _loan(
  String id, {
  required CivilDate disbursedOn,
  ContractStatus status = ContractStatus.active,
}) => makeContract(
  id: id,
  disbursedOn: disbursedOn,
  status: status,
  firstDue: disbursedOn.addDays(30),
);

Promise _promise(String id, String contractId) => Promise(
  id: id,
  type: PromiseType.promise,
  contractId: contractId,
  borrowerId: 'b-$contractId',
  loanNo: 1,
  promisedOn: const CivilDate(2025, 7, 1),
  amount: rs(1000),
  reasonCode: PromiseReason.paymentDelayed,
  recordedOnDate: const CivilDate(2025, 6, 28),
  activityId: 'a-$id',
  recordedBy: 'uid-col',
  recordedByName: 'Suresh',
  clientRecordedAt: DateTime.utc(2025, 6, 28, 6),
);

void main() {
  group('cache fallback', offlineTests);
  late FakeFirebaseFirestore db;
  late TypedRefs refs;
  late VaultLedgerRepository repo;

  Future<void> seedLoan(
    Contract c, {
    List<LedgerTransaction> txs = const <LedgerTransaction>[],
    bool installments = true,
  }) async {
    await refs.contracts(_cid).doc(c.id).set(c);
    if (installments) {
      final i = installment(c, 1, c.firstDueDate, rs(10000));
      await refs.installments(_cid).doc(i.id).set(i);
    }
    for (final t in txs) {
      await refs.transactions(_cid).doc(t.id).set(t);
    }
  }

  setUp(() async {
    db = FakeFirebaseFirestore();
    refs = TypedRefs(db);
    repo = VaultLedgerRepository(firestore: db);

    // a: open, disbursed in the window → valued at the end.
    await seedLoan(
      _loan('a', disbursedOn: const CivilDate(2025, 5, 1)),
      txs: <LedgerTransaction>[
        tx(
          'a',
          rs(9000),
          const CivilDate(2025, 5, 1),
          type: TxType.disbursement,
          id: 'a-d',
        ),
      ],
    );
    // b: disbursed before the window, closed after it (a tx >= from).
    await seedLoan(
      _loan(
        'b',
        disbursedOn: const CivilDate(2025, 1, 1),
        status: ContractStatus.closed,
      ),
      txs: <LedgerTransaction>[
        tx(
          'b',
          rs(9000),
          const CivilDate(2025, 1, 1),
          type: TxType.disbursement,
          id: 'b-d',
        ),
        tx('b', rs(10000), const CivilDate(2026, 6, 1), id: 'b-p'),
      ],
    );
    // c: closed before the window: nothing to value, not loaded.
    await seedLoan(
      _loan(
        'c',
        disbursedOn: const CivilDate(2024, 6, 1),
        status: ContractStatus.closed,
      ),
      txs: <LedgerTransaction>[
        tx('c', rs(10000), const CivilDate(2025, 3, 1), id: 'c-p'),
      ],
    );
    // d: cancelled (its money never counts).
    await seedLoan(
      _loan(
        'd',
        disbursedOn: const CivilDate(2025, 6, 1),
        status: ContractStatus.cancelled,
      ),
      txs: <LedgerTransaction>[
        tx(
          'd',
          rs(9000),
          const CivilDate(2025, 6, 1),
          type: TxType.disbursement,
          id: 'd-d',
        ),
      ],
    );
    // f: open upfront loan whose installments are missing → skipped.
    await seedLoan(
      _loan('f', disbursedOn: const CivilDate(2025, 5, 1)),
      installments: false,
    );
    // h: disbursed after the window's end → not valued.
    await seedLoan(_loan('h', disbursedOn: const CivilDate(2026, 5, 1)));
    // A tx whose contract doc is missing → skipped.
    final ghost = tx('ghost', rs(500), const CivilDate(2025, 8, 1), id: 'g-p');
    await refs.transactions(_cid).doc(ghost.id).set(ghost);
    // g: an open interest loan with an event and a promise.
    final g = ifx.interestLoan(
      id: 'g',
      disbursedOn: const CivilDate(2025, 6, 2),
      firstDue: const CivilDate(2025, 6, 9),
    );
    await seedLoan(
      g,
      installments: false,
      txs: <LedgerTransaction>[
        tx(
          'g',
          rs(10000),
          const CivilDate(2025, 6, 2),
          type: TxType.disbursement,
          id: 'g-d',
        ),
      ],
    );
    final ev = ifx.iev(
      'ev-g',
      ContractEventType.rateChange,
      DateTime.utc(2025, 7, 1),
      from: const CivilDate(2025, 7, 7),
      before: 200,
      after: 150,
      contractId: 'g',
    );
    await refs.contractEvents(_cid).doc(ev.id).set(ev);
    final evC = ifx.iev(
      'ev-c',
      ContractEventType.rateChange,
      DateTime.utc(2025, 7, 1),
      contractId: 'c',
    );
    await refs.contractEvents(_cid).doc(evC.id).set(evC);
    final p = _promise('p-a', 'a');
    await refs.promises(_cid).doc(p.id).set(p);
    final pc = _promise('p-c', 'c');
    await refs.promises(_cid).doc(pc.id).set(pc);
  });

  test('loads the loans open in or flowing into the window, with their '
      'docs; skips and lists the incomplete ones', () async {
    final data = await repo.load(_cid, _fy, startOn: _start, today: _today);
    expect(data.complete, isTrue);
    expect(
      data.contracts.map((Contract c) => c.id),
      unorderedEquals(<String>['a', 'b', 'g']),
    );
    expect(data.skippedContractIds, unorderedEquals(<String>['ghost', 'f']));
    expect(
      data.transactions.map((LedgerTransaction t) => t.id),
      unorderedEquals(<String>['a-d', 'b-d', 'b-p', 'g-d']),
    );
    expect(
      data.installments.map((Installment i) => i.contractId),
      unorderedEquals(<String>['a', 'b']),
    );
    expect(data.events.map((ContractEvent e) => e.id), <String>['ev-g']);
    expect(data.promises.map((Promise p) => p.id), <String>['p-a']);
  });

  test('more than 30 loans are read in chunks', () async {
    for (var i = 0; i < 35; i++) {
      await seedLoan(
        _loan(
          'm$i',
          disbursedOn: const CivilDate(2024, 12, 1),
          status: ContractStatus.closed,
        ),
        txs: <LedgerTransaction>[
          tx('m$i', rs(100), const CivilDate(2025, 9, 1), id: 'm$i-p'),
        ],
      );
    }
    final data = await repo.load(_cid, _fy, startOn: _start, today: _today);
    expect(data.contracts, hasLength(3 + 35));
    expect(data.installments, hasLength(2 + 35));
    expect(data.transactions, hasLength(4 + 35));
  });

  test('an empty window loads nothing', () async {
    final data = await repo.load(
      _cid,
      const FinancialYear(2024),
      startOn: _start,
      today: _today,
    );
    expect(data.contracts, isEmpty);
    expect(data.transactions, isEmpty);
    expect(data.complete, isTrue);
  });

  test('the server and the cache answer the same queries', () async {
    final window = vaultWindow(_fy, _start, _today);
    final server = await repo.fetch(_cid, window, Source.server);
    final cache = await repo.fetch(_cid, window, Source.cache);
    expect(
      cache.contracts.map((Contract c) => c.id),
      unorderedEquals(server.contracts.map((Contract c) => c.id)),
    );
  });
}

/// Fails every server read with [code] (offline, or denied).
final class _OfflineRepo extends VaultLedgerRepository {
  _OfflineRepo(FakeFirebaseFirestore db, this.code) : super(firestore: db);

  final String code;
  final List<Source> sources = <Source>[];

  @override
  Future<VaultLedgerData> fetch(String cid, DateWindow window, Source source) {
    sources.add(source);
    if (source == Source.server) {
      throw FirebaseException(plugin: 'cloud_firestore', code: code);
    }
    return super.fetch(cid, window, source);
  }
}

void offlineTests() {
  test(
    'offline: the cache answers and the load is marked incomplete',
    () async {
      final db = FakeFirebaseFirestore();
      final c = makeContract(
        id: 'a',
        disbursedOn: const CivilDate(2025, 5, 1),
        firstDue: const CivilDate(2025, 6, 1),
      );
      final refs = TypedRefs(db);
      await refs.contracts(_cid).doc(c.id).set(c);
      final i = installment(c, 1, c.firstDueDate, rs(10000));
      await refs.installments(_cid).doc(i.id).set(i);
      final repo = _OfflineRepo(db, 'unavailable');
      final data = await repo.load(_cid, _fy, startOn: _start, today: _today);
      expect(repo.sources, <Source>[Source.server, Source.cache]);
      expect(data.complete, isFalse);
      expect(data.contracts.single.id, 'a');
    },
  );

  test('a permission error is rethrown, not answered from the cache', () {
    final repo = _OfflineRepo(FakeFirebaseFirestore(), 'permission-denied');
    expect(
      repo.load(_cid, _fy, startOn: _start, today: _today),
      throwsA(isA<FirebaseException>()),
    );
  });
}
