import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/domain/reports/report_range.dart';
import 'package:nordic_ledger/features/reports/data/report_repository.dart';

import '../../domain/ledger/interest_fixtures.dart' as il;
import '../../domain/ledger/promise_fixtures.dart';
import '../../domain/reports/report_fixtures.dart';

// Sprint 7 Task 15: Q8 borrowers, Q9 promises, Q10 promise loans' history.

class _OfflineRepository extends ReportRepository {
  _OfflineRepository(FirebaseFirestore db) : super(firestore: db);

  @override
  Future<ReportData> fetch(String cid, ReportRange range, Source source) {
    if (source == Source.server) {
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    }
    return super.fetch(cid, range, source);
  }
}

Borrower borrower(String id, String name, String phone) => Borrower(
  id: id,
  name: name,
  nameLower: name.toLowerCase(),
  phoneE164: phone,
  createdBy: 'u',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

void main() {
  late FakeFirebaseFirestore db;
  late TypedRefs refs;
  const cid = 'co1';

  setUp(() async {
    db = FakeFirebaseFirestore();
    refs = TypedRefs(db);
    await refs
        .borrower(cid, 'b-c1')
        .set(borrower('b-c1', 'Meena S.', '+919845012890'));
    await refs
        .borrower('co2', 'b-x')
        .set(borrower('b-x', 'Other', '+919000000000'));
    for (final p in <Promise>[
      // Before the range: not read.
      promiseDoc(
        'early',
        contractId: 'c1',
        amount: const Money(100),
        recordedOn: const CivilDate(2026, 10, 30),
      ),
      promiseDoc(
        'p1',
        contractId: 'c1',
        amount: const Money(100),
        recordedOn: const CivilDate(2026, 11, 10),
      ),
      promiseDoc(
        'pi',
        contractId: 'ci1',
        amount: const Money(100),
        recordedOn: const CivilDate(2026, 11, 12),
      ),
      // After the range: read (it may withdraw an in-range promise) but
      // its loan's history is not.
      promiseDoc(
        'late',
        contractId: 'c9',
        amount: const Money(100),
        recordedOn: const CivilDate(2026, 12, 3),
      ),
    ]) {
      await refs.promise(cid, p.id).set(p);
    }
    for (final t in <LedgerTransaction>[
      tx(
        'h1',
        type: TxType.payment,
        amount: 100,
        on: const CivilDate(2026, 10, 1),
        mode: PaymentMode.cash,
      ),
      tx(
        'h9',
        type: TxType.payment,
        amount: 100,
        on: const CivilDate(2026, 10, 1),
        contractId: 'c9',
        mode: PaymentMode.cash,
      ),
      il.itx('i1', 100, const CivilDate(2026, 11, 9), contractId: 'ci1'),
    ]) {
      await refs.transaction(cid, t.id).set(t);
    }
    await refs.contract(cid, 'ci1').set(il.interestLoan(id: 'ci1'));
  });

  test('Q8 borrowers of this company, by id', () async {
    final data = await ReportRepository(firestore: db).load(cid, november);
    expect(data.borrowers.keys, <String>['b-c1']);
    expect(data.borrowers['b-c1']!.name, 'Meena S.');
    expect(data.borrowers['b-c1']!.phoneE164, '+919845012890');
  });

  test('Q9 promises recorded on or after the first day', () async {
    final data = await ReportRepository(firestore: db).load(cid, november);
    expect(data.promises.map((Promise p) => p.id).toSet(), <String>{
      'p1',
      'pi',
      'late',
    });
  });

  test('Q10 full history of in-range promise loans not in Q7', () async {
    final data = await ReportRepository(firestore: db).load(cid, november);
    expect(
      data.promiseTransactions.map((LedgerTransaction t) => t.id).toList(),
      <String>['h1'],
    );
    // ci1 is an interest loan touched in the range: Q7 carries it.
    expect(
      data.interestTransactions.map((LedgerTransaction t) => t.id).toList(),
      <String>['i1'],
    );
  });

  test('offline: the cache read carries the new rows too', () async {
    final data = await _OfflineRepository(db).load(cid, november);
    expect(data.complete, isFalse);
    expect(data.borrowers, hasLength(1));
    expect(data.promises, hasLength(3));
    expect(data.promiseTransactions, hasLength(1));
  });
}
