import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/data/contract_repository.dart';

import 'contract_test_support.dart';

/// `createContract` with a fixed tenure: ₹1,50,000 at ₹20,000 weekly.
void main() {
  late FakeFirebaseFirestore db;
  late ContractRepository repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = ContractRepository(firestore: db, clock: clockAt(d(2023, 10, 24)));
    await seedCompany(db);
  });

  CreateContractCommand cmd({int? tenure}) => CreateContractCommand(
    cid: kCid,
    borrower: anita(),
    sanctioned: rs(150000),
    upfrontMode: UpfrontMode.flat,
    upfrontInput: 1500000,
    installmentAmount: rs(20000),
    frequency: Frequency.weekly,
    preferredWeekday: 2,
    firstDueDate: d(2023, 10, 31),
    disbursedOn: d(2023, 10, 24),
    cachedNextLoanNo: 3,
    actor: kActor,
    tenure: tenure,
  );

  Future<List<Map<String, dynamic>>> all(
    String col,
  ) async => <Map<String, dynamic>>[
    for (final d in (await db.collection('companies/$kCid/$col').get()).docs)
      d.data(),
  ];

  Future<List<Map<String, dynamic>>> installments() async =>
      (await all('installments'))
        ..sort((a, b) => (a['seq'] as int).compareTo(b['seq'] as int));

  test('tenure 7: six ₹20,000 rows, a ₹30,000 last, base count 7', () async {
    final r = await repo.createContract(cmd(tenure: 7));
    final c = (await db.doc('companies/$kCid/contracts/${r.id}').get()).data()!;
    expect(c['baseInstallmentCount'], 7);
    expect(c['installmentPaise'], 2000000);
    expect(c['netDisbursedPaise'], 13500000);
    final inst = await installments();
    expect(inst, hasLength(7));
    expect(inst.map((m) => m['amountDuePaise']), <int>[
      for (var i = 0; i < 6; i++) 2000000,
      3000000,
    ]);
    expect(inst.last['dueDate'], '2023-12-12');
    expect(
      inst.fold<int>(0, (s, m) => s + (m['amountDuePaise'] as int)),
      15000000,
    );
  });

  test('blank tenure: today\'s 8 rows, the last ₹10,000', () async {
    final r = await repo.createContract(cmd());
    final c = (await db.doc('companies/$kCid/contracts/${r.id}').get()).data()!;
    expect(c['baseInstallmentCount'], 8);
    final inst = await installments();
    expect(inst, hasLength(8));
    expect(inst.last['amountDuePaise'], 1000000);
  });

  test(
    'tenure 9 (last ≤ ₹0) throws ValidationFailure; writes nothing',
    () async {
      await expectLater(
        repo.createContract(cmd(tenure: 9)),
        throwsA(
          isA<ValidationFailure>().having(
            (f) => f.field,
            'field',
            'installmentCount',
          ),
        ),
      );
      expect(await all('contracts'), isEmpty);
      expect(await all('installments'), isEmpty);
      expect(await all('transactions'), isEmpty);
      expect(await all('activity'), isEmpty);
      expect((await db.doc('companies/$kCid').get()).data()!['nextLoanNo'], 3);
    },
  );
}
