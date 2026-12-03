import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/firebase/firestore_paths.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../../helpers/model_fixtures.dart';

void main() {
  late FakeFirebaseFirestore db;
  late TypedRefs refs;

  setUp(() {
    db = FakeFirebaseFirestore();
    refs = TypedRefs(db);
  });

  final capturedAt = DateTime.utc(2026, 12, 2, 8, 35, 10);
  final location = BorrowerLocation(
    lat: 12.971599,
    lng: 77.594566,
    accuracyM: 12,
    capturedAt: capturedAt,
    capturedBy: 'uid-col',
    capturedByName: 'Suresh',
  );

  test('paths', () {
    expect(FirestorePaths.attachments('c'), 'companies/c/attachments');
    expect(FirestorePaths.attachment('c', 'a'), 'companies/c/attachments/a');
    expect(
      FirestorePaths.attachmentStoragePath('c', 'a'),
      'companies/c/attachments/a',
    );
    expect(refs.attachments('c').path, FirestorePaths.attachments('c'));
    expect(refs.attachment('c', 'a').path, FirestorePaths.attachment('c', 'a'));
  });

  test('Borrower with location: capturedAt is a nested Timestamp', () async {
    final v = Fixtures.borrower.copyWith(location: location);
    final ref = refs.borrower('co-1', v.id);
    await ref.set(v);
    final body = (await db.doc(ref.path).get()).data()!;
    final loc = body['location'] as Map<String, dynamic>;
    expect(loc['capturedAt'], isA<Timestamp>());
    expect(loc['lat'], 12.971599);
    expect(body['createdAt'], isA<Timestamp>());
    expect((await ref.get()).data(), v);
  });

  test('Borrower without location: no location key is written', () async {
    final v = Fixtures.borrower;
    final ref = refs.borrower('co-1', v.id);
    await ref.set(v);
    final body = (await db.doc(ref.path).get()).data()!;
    expect(body.containsKey('location'), isFalse);
    expect((await ref.get()).data()!.location, isNull);
  });

  test('a dotted timestamp field skips a non-map parent', () {
    final codec = ModelCodec<Map<String, dynamic>>(
      fromJson: (Map<String, dynamic> j) => j,
      toJson: (Map<String, dynamic> v) => v,
      timestampFields: const <String>{'a.b', 'c.d'},
    );
    final out = codec.toFirestore(<String, dynamic>{
      'a': 'not a map',
      'c': <String, dynamic>{'d': capturedAt.toIso8601String(), 'e': 1},
    }, null);
    expect(out['a'], 'not a map');
    final c = out['c']! as Map<String, Object?>;
    expect(c['d'], isA<Timestamp>());
    expect(c['e'], 1);
  });

  test('Attachment: timestamps, server createdAt, omitted optionals', () async {
    final v = Attachment(
      id: 'att-1',
      parentKind: AttachmentParentKind.borrower,
      parentId: 'bor-1',
      borrowerId: 'bor-1',
      kind: AttachmentKind.pdf,
      contentType: 'application/pdf',
      fileName: 'Agreement.pdf',
      sizeBytes: 120000,
      storagePath: FirestorePaths.attachmentStoragePath('co-1', 'att-1'),
      createdBy: 'uid-owner',
      createdByName: 'Ravi',
      clientCreatedAt: capturedAt,
      deviceId: 'dev-1',
    );
    final out = ModelCodecs.attachment.toFirestore(v, null);
    expect(out['createdAt'], isA<FieldValue>());
    expect(out['clientCreatedAt'], isA<Timestamp>());
    expect(out.containsKey('uploadedAt'), isFalse);
    expect(out.containsKey('caption'), isFalse);
    expect(out.containsKey('id'), isFalse);

    final ref = refs.attachment('co-1', v.id);
    await ref.set(v);
    final body = (await db.doc(ref.path).get()).data()!;
    expect(body['createdAt'], isA<Timestamp>());
    final read = (await ref.get()).data()!;
    expect(read.id, 'att-1');
    expect(read.createdAt, isNotNull);
    expect(read.copyWith(createdAt: null), v);
  });

  test('Attachment: an uploaded, removed doc reads its server times', () async {
    final t = DateTime.utc(2026, 12, 2, 10);
    await db
        .doc(FirestorePaths.attachment('co-1', 'att-2'))
        .set(<String, dynamic>{
          'parentKind': 'transaction',
          'parentId': 'tx-1',
          'contractId': 'con-1',
          'borrowerId': 'bor-1',
          'txId': 'tx-1',
          'kind': 'image',
          'contentType': 'image/jpeg',
          'fileName': 'Photo 2026-12-02 14:05.jpg',
          'sizeBytes': 1000,
          'storagePath': 'companies/co-1/attachments/att-2',
          'status': 'uploaded',
          'uploadedAt': Timestamp.fromDate(t),
          'removed': true,
          'removedBy': 'uid-owner',
          'removedByName': 'Ravi',
          'removedAt': Timestamp.fromDate(t),
          'createdBy': 'uid-col',
          'createdByName': 'Suresh',
          'createdAt': Timestamp.fromDate(t),
          'clientCreatedAt': Timestamp.fromDate(t),
          'deviceId': 'dev-2',
          'schemaVersion': 1,
        });
    final read = (await refs.attachment('co-1', 'att-2').get()).data()!;
    expect(read.status, AttachmentStatus.uploaded);
    expect(read.uploadedAt, t);
    expect(read.removedAt, t);
    expect(read.isActive, isFalse);
  });
}
