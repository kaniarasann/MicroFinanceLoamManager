import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/domain/reports/report_range.dart';
import 'package:nordic_ledger/features/reports/data/report_repository.dart';

import '../../domain/ledger/interest_fixtures.dart' as il;
import '../../domain/reports/report_fixtures.dart';

/// Fails the server read with [code]; the cache read then succeeds.
class _OfflineRepository extends ReportRepository {
  _OfflineRepository(FirebaseFirestore db, this.code) : super(firestore: db);

  final String code;
  final List<Source> sources = <Source>[];

  @override
  Future<ReportData> fetch(String cid, ReportRange range, Source source) {
    sources.add(source);
    if (source == Source.server) {
      throw FirebaseException(plugin: 'cloud_firestore', code: code);
    }
    return super.fetch(cid, range, source);
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late TypedRefs refs;
  const cid = 'co1';

  setUp(() async {
    db = FakeFirebaseFirestore();
    refs = TypedRefs(db);
    Future<void> addTx(LedgerTransaction t, [String company = cid]) =>
        refs.transaction(company, t.id).set(t);
    Future<void> addContract(Contract c, [String company = cid]) =>
        refs.contract(company, c.id).set(c);

    await addTx(
      tx(
        'in1',
        type: TxType.payment,
        amount: 100,
        on: const CivilDate(2026, 11, 1),
        mode: PaymentMode.cash,
      ),
    );
    await addTx(
      tx(
        'in2',
        type: TxType.payment,
        amount: 200,
        on: const CivilDate(2026, 11, 30),
        mode: PaymentMode.cash,
      ),
    );
    await addTx(
      tx(
        'before',
        type: TxType.payment,
        amount: 1,
        on: const CivilDate(2026, 10, 31),
        mode: PaymentMode.cash,
      ),
    );
    await addTx(
      tx(
        'after',
        type: TxType.payment,
        amount: 1,
        on: const CivilDate(2026, 12, 1),
        mode: PaymentMode.cash,
      ),
    );
    // Another company's data never leaks in.
    await addTx(
      tx(
        'other',
        type: TxType.payment,
        amount: 9,
        on: const CivilDate(2026, 11, 10),
        mode: PaymentMode.cash,
      ),
      'co2',
    );
    // 00:00 IST on 1 Nov (inside) and 00:00 IST on 1 Dec (outside).
    await addContract(
      contract('c-first', createdAt: DateTime.utc(2026, 10, 31, 18, 30)),
    );
    await addContract(
      contract('c-late', createdAt: DateTime.utc(2026, 11, 30, 18, 30)),
    );
    await addContract(
      contract(
        'c-cancel',
        status: ContractStatus.cancelled,
        createdAt: DateTime.utc(2026, 1, 5),
        closedAt: DateTime.utc(2026, 11, 3),
        cancelledReason: 'Mistake',
        cancelledByName: 'Kani',
      ),
    );
    await addContract(contract('c-other'), 'co2');
    // Q4: active transaction files only.
    Future<void> addFile(Attachment a, [String company = cid]) =>
        refs.attachment(company, a.id).set(a);
    await addFile(txAttachment('f1', txId: 'in1'));
    await addFile(txAttachment('f2', txId: 'in1', removed: true));
    await addFile(
      txAttachment(
        'f3',
        txId: 'c-first',
        parentKind: AttachmentParentKind.contract,
      ),
    );
    await addFile(txAttachment('f4', txId: 'other'), 'co2');
  });

  test(
    'server read: Q1 by paidOn, Q2 by createdAt in IST, Q3 cancelled',
    () async {
      final data = await ReportRepository(firestore: db).load(cid, november);
      expect(data.complete, isTrue);
      expect(
        data.transactions.map((LedgerTransaction t) => t.id).toSet(),
        <String>{'in1', 'in2'},
      );
      expect(data.createdContracts.map((Contract c) => c.id).toList(), <String>[
        'c-first',
      ]);
      expect(
        data.cancelledContracts.map((Contract c) => c.id).toList(),
        <String>['c-cancel'],
      );
    },
  );

  test(
    'offline: falls back to the cache and flags the data incomplete',
    () async {
      final repo = _OfflineRepository(db, 'unavailable');
      final data = await repo.load(cid, november);
      expect(repo.sources, <Source>[Source.server, Source.cache]);
      expect(data.complete, isFalse);
      expect(data.transactions, hasLength(2));
      expect(data.createdContracts, hasLength(1));
      expect(data.cancelledContracts, hasLength(1));
      expect(data.transactionAttachments, hasLength(1));
    },
  );

  test('Q4: active transaction attachments of this company only', () async {
    final data = await ReportRepository(firestore: db).load(cid, november);
    expect(
      data.transactionAttachments.map((Attachment a) => a.id).toList(),
      <String>['f1'],
    );
  });

  test('permission denied is not hidden behind the cache', () async {
    final repo = _OfflineRepository(db, 'permission-denied');
    await expectLater(
      repo.load(cid, november),
      throwsA(isA<FirebaseException>()),
    );
    expect(repo.sources, <Source>[Source.server]);
  });

  test(
    'Q5–Q7: interest loans touched in the range, with full history',
    () async {
      // ci1 has a November payment (Q1) and an October one (history only);
      // ci2 has only a November owner event; ci3 has nothing in November.
      for (final c in <Contract>[
        il.interestLoan(id: 'ci1'),
        il.interestLoan(id: 'ci2'),
        il.interestLoan(id: 'ci3'),
      ]) {
        await refs.contract(cid, c.id).set(c);
      }
      for (final t in <LedgerTransaction>[
        il.itx('old', 100, const CivilDate(2026, 10, 5), contractId: 'ci1'),
        il.itx('new', 100, const CivilDate(2026, 11, 9), contractId: 'ci1'),
        il.itx('c3', 100, const CivilDate(2026, 10, 9), contractId: 'ci3'),
      ]) {
        await refs.transaction(cid, t.id).set(t);
      }
      for (final e in <ContractEvent>[
        il.iev(
          'e2',
          ContractEventType.interestWaive,
          il.noonIst(const CivilDate(2026, 11, 12)),
          period: const CivilDate(2026, 11, 9),
          contractId: 'ci2',
        ),
        il.iev(
          'e3',
          ContractEventType.interestWaive,
          il.noonIst(const CivilDate(2026, 10, 12)),
          period: const CivilDate(2026, 10, 9),
          contractId: 'ci3',
        ),
      ]) {
        await refs.contractEvent(cid, e.id).set(e);
      }

      final data = await ReportRepository(firestore: db).load(cid, november);
      expect(data.interestLoans.map((Contract c) => c.id).toSet(), <String>{
        'ci1',
        'ci2',
      });
      expect(
        data.interestTransactions.map((LedgerTransaction t) => t.id).toSet(),
        <String>{'old', 'new'},
      );
      expect(
        data.contractEvents.map((ContractEvent e) => e.id).toList(),
        <String>['e2'],
      );

      // The cache fallback carries the same rows.
      final offline = await _OfflineRepository(
        db,
        'unavailable',
      ).load(cid, november);
      expect(offline.interestLoans, hasLength(2));
      expect(offline.interestTransactions, hasLength(2));
      expect(offline.contractEvents, hasLength(1));
    },
  );
}
