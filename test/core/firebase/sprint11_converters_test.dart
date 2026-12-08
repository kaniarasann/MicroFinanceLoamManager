import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/firebase/firestore_paths.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';

void main() {
  late FakeFirebaseFirestore db;
  late TypedRefs refs;

  setUp(() {
    db = FakeFirebaseFirestore();
    refs = TypedRefs(db);
  });

  final t0 = DateTime.utc(2026, 12, 3, 8, 35, 10);
  final event = ContractEvent(
    id: 'ev-1',
    contractId: 'con-1',
    borrowerId: 'bor-1',
    type: ContractEventType.interestWaive,
    periodDueDate: const CivilDate(2026, 12, 1),
    reason: 'Hospital',
    activityId: 'act-1',
    recordedBy: 'uid-owner',
    recordedByName: 'Ravi',
    clientRecordedAt: t0,
    deviceId: 'dev-1',
  );

  test('paths', () {
    expect(FirestorePaths.contractEvents('c'), 'companies/c/contractEvents');
    expect(
      FirestorePaths.contractEvent('c', 'e'),
      'companies/c/contractEvents/e',
    );
    expect(refs.contractEvents('c').path, FirestorePaths.contractEvents('c'));
    expect(
      refs.contractEvent('c', 'e').path,
      FirestorePaths.contractEvent('c', 'e'),
    );
  });

  test(
    'toFirestore: recordedAt is the server time, client time a Timestamp',
    () {
      final data = ModelCodecs.contractEvent.toFirestore(event, null);
      expect(data['recordedAt'], FieldValue.serverTimestamp());
      expect(data['clientRecordedAt'], Timestamp.fromDate(t0));
      expect(data.containsKey('id'), isFalse);
      expect(data['type'], 'interestWaive');
      expect(data['periodDueDate'], '2026-12-01');
      expect(data.containsKey('effectiveFrom'), isFalse);
    },
  );

  test('a written event reads back', () async {
    final ref = refs.contractEvent('co-1', event.id);
    await ref.set(event);
    final body = (await db.doc(ref.path).get()).data()!;
    expect(body['clientRecordedAt'], isA<Timestamp>());
    final back = (await ref.get()).data()!;
    expect(back.id, 'ev-1');
    expect(back.type, ContractEventType.interestWaive);
    expect(back.periodDueDate, const CivilDate(2026, 12, 1));
    expect(back.clientRecordedAt, t0);
    expect(back.recordedAt, isNotNull);
  });
}
