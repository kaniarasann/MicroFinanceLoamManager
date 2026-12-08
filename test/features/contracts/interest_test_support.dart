import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart';
import 'package:uuid/data.dart';
import 'package:uuid/uuid.dart';

import '../../domain/ledger/interest_fixtures.dart';
import 'contract_test_support.dart';

export '../../domain/ledger/interest_fixtures.dart';
export '../../helpers/activity_recording.dart';
export 'contract_test_support.dart';

/// Writes interest loan [contract], its [txs] and [events] to [db] under
/// [kCid], plus the company doc.
Future<void> seedInterest(
  FakeFirebaseFirestore db,
  Contract contract, {
  List<LedgerTransaction> txs = const <LedgerTransaction>[],
  List<ContractEvent> events = const <ContractEvent>[],
}) async {
  final refs = TypedRefs(db);
  await seedCompany(db);
  await refs.contract(kCid, contract.id).set(contract);
  for (final t in txs) {
    await refs.transaction(kCid, t.id).set(t);
  }
  for (final e in events) {
    await refs.contractEvent(kCid, e.id).set(e);
  }
}

/// [contractId]'s docs read back from [db], events included.
Future<ContractSnapshot> readInterestSnapshot(
  FakeFirebaseFirestore db,
  String contractId,
) async {
  final refs = TypedRefs(db);
  final c = (await refs.contract(kCid, contractId).get()).data()!;
  final txs = await refs
      .transactions(kCid)
      .where('contractId', isEqualTo: contractId)
      .get();
  final evs = await refs
      .contractEvents(kCid)
      .where('contractId', isEqualTo: contractId)
      .get();
  return ContractSnapshot(
    contract: c,
    installments: const <Installment>[],
    transactions: <LedgerTransaction>[for (final d in txs.docs) d.data()],
    events: <ContractEvent>[for (final d in evs.docs) d.data()],
  );
}

/// Raw doc at [path] (relative to the company).
Future<Map<String, dynamic>?> rawDoc(
  FakeFirebaseFirestore db,
  String path,
) async => (await db.doc('companies/$kCid/$path').get()).data();

/// Every doc of [col] in the company, raw, with its id under `id`.
Future<List<Map<String, dynamic>>> rawAll(
  FakeFirebaseFirestore db,
  String col,
) async => <Map<String, dynamic>>[
  for (final d in (await db.collection('companies/$kCid/$col').get()).docs)
    <String, dynamic>{...d.data(), 'id': d.id},
];

/// Deterministic ids: `id-0`, `id-1`, …
final class SeqUuid extends Uuid {
  SeqUuid([this.prefix = 'id']);

  final String prefix;
  int n = 0;

  @override
  // The deprecated `options` parameter is part of the overridden signature.
  // ignore: deprecated_member_use
  String v4({Map<String, dynamic>? options, V4Options? config}) =>
      '$prefix-${n++}';
}

/// The reference loan's first two payments (7 Dec ₹200, 14 Dec ₹400) plus
/// its disbursement. On 28 Dec 2026 the payoff is ₹10,192 (₹9,800
/// principal + ₹196 overdue + ₹196 current).
List<LedgerTransaction> referenceTxs() => <LedgerTransaction>[
  itx('tx-d', 10000, day(2026, 11, 30), type: TxType.disbursement),
  ...referencePayments(withLast: false),
];

/// An owner event in the shape the repository writes.
ContractEvent ownerEvent(
  String id,
  ContractEventType type,
  CivilDate on, {
  CivilDate? period,
  CivilDate? from,
  int? before,
  int? after,
  String? reverses,
}) => iev(
  id,
  type,
  noonIst(on),
  period: period,
  from: from,
  before: before,
  after: after,
  reverses: reverses,
);
