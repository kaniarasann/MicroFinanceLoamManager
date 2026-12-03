// Sprint 10c Task 36: attachment write paths. Payment / reversal docs ride
// in the payment's commit; add-later = n docs + 1 activity; remove = the
// update + 1 activity; a copy failure writes nothing.
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/sync/attachment_outbox.dart';
import 'package:nordic_ledger/domain/attachments/prepared_attachment.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/attachments/application/attachment_commit.dart';
import 'package:nordic_ledger/features/attachments/data/attachment_repository.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart';

import '../../core/sync/outbox_test_support.dart';
import '../../helpers/activity_recording.dart';
import '../payments/payment_test_support.dart';

const LedgerActor _collector = LedgerActor(
  uid: 'uid-col',
  name: 'Suresh',
  deviceId: 'dev-2',
  role: Role.collector,
);

PreparedAttachment prepared(
  String id, {
  AttachmentKind kind = AttachmentKind.image,
  String? caption,
  String path = '/x',
  int size = 1000,
}) => PreparedAttachment(
  id: id,
  localPath: path,
  kind: kind,
  fileName: kind == AttachmentKind.image
      ? 'Photo 2023-11-07 10:00.jpg'
      : 'receipt.pdf',
  sizeBytes: size,
  caption: caption,
);

Future<Map<String, dynamic>> rawAttachment(
  PathRecordingFirestore db,
  String id,
) async => (await db.doc('companies/$kCid/attachments/$id').get()).data()!;

void main() {
  late PathRecordingFirestore db;

  setUp(() => db = PathRecordingFirestore());

  PaymentRepository payments() => PaymentRepository(
    firestore: db,
    clock: clockAt(d(2023, 11, 7)),
    commitGrace: const Duration(milliseconds: 50),
  );

  AttachmentRepository attachments() => AttachmentRepository(
    firestore: db,
    clock: clockAt(d(2023, 11, 7)),
    commitGrace: const Duration(milliseconds: 50),
  );

  group('Record Payment with attachments', () {
    test('3 attachments: 1 tx + 3 docs + 1 activity in ONE commit', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final snap = await readSnapshot(db, 'c1');
      final from = db.batches.length;
      final r = await payments().recordPayment(
        RecordPaymentCommand(
          cid: kCid,
          snapshot: snap,
          amount: rs(4000),
          paidOn: d(2023, 11, 7),
          mode: PaymentMode.cash,
          actor: _collector,
          attachments: <PreparedAttachment>[
            prepared('a1', caption: '  UPI screenshot '),
            prepared('a2'),
            prepared('a3', kind: AttachmentKind.pdf),
          ],
        ),
      );
      final sent = db.since(from);
      expect(sent, hasLength(1), reason: 'one commit');
      final b = sent.single;
      expect(
        b.paths.where((String p) => p.contains('/transactions/')),
        hasLength(1),
      );
      expect(
        b.paths.where((String p) => p.contains('/attachments/')),
        hasLength(3),
      );
      expect(b.activity, hasLength(1));

      final act = (await activityDocs(db, kCid)).single;
      expect(act['type'], 'paymentRecorded');
      expect((act['meta'] as Map<String, dynamic>)['attachments'], 3);

      final a1 = await rawAttachment(db, 'a1');
      expect(a1['parentKind'], 'transaction');
      expect(a1['parentId'], r.id);
      expect(a1['txId'], r.id);
      expect(a1['contractId'], 'c1');
      expect(a1['borrowerId'], 'b-c1');
      expect(a1['kind'], 'image');
      expect(a1['contentType'], 'image/jpeg');
      expect(a1['caption'], 'UPI screenshot');
      expect(a1['storagePath'], 'companies/$kCid/attachments/a1');
      expect(a1['status'], 'pending');
      expect(a1['removed'], false);
      expect(a1['createdBy'], 'uid-col');
      expect(a1['createdByName'], 'Suresh');
      expect(a1['createdAt'], isA<Timestamp>());
      expect(a1['clientCreatedAt'], isA<Timestamp>());
      expect(a1['deviceId'], 'dev-2');
      expect(a1['schemaVersion'], 1);
      // Optional fields are absent, never null (the rules' `get(f, null)`).
      final a2 = await rawAttachment(db, 'a2');
      for (final k in <String>[
        'caption',
        'uploadedAt',
        'removedBy',
        'removedByName',
        'removedAt',
        'removeReason',
      ]) {
        expect(a2.containsKey(k), isFalse, reason: k);
      }
      final a3 = await rawAttachment(db, 'a3');
      expect(a3['kind'], 'pdf');
      expect(a3['contentType'], 'application/pdf');
      expect(a3['fileName'], 'receipt.pdf');

      // The ledger transaction itself is untouched by attachments.
      final t = (await db.doc('companies/$kCid/transactions/${r.id}').get())
          .data()!;
      expect(t.keys.any((String k) => k.contains('attach')), isFalse);
    });

    test('no attachments: no meta.attachments, no attachment docs', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      await payments().recordPayment(
        RecordPaymentCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, 'c1'),
          amount: rs(4000),
          paidOn: d(2023, 11, 7),
          mode: PaymentMode.cash,
          actor: kActor,
        ),
      );
      final act = (await activityDocs(db, kCid)).single;
      expect(
        (act['meta'] as Map<String, dynamic>).containsKey('attachments'),
        isFalse,
      );
      expect(
        (await db.collection('companies/$kCid/attachments').get()).docs,
        isEmpty,
      );
    });

    test('more than 10 attachments is rejected; nothing written', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final from = db.batches.length;
      await expectLater(
        payments().recordPayment(
          RecordPaymentCommand(
            cid: kCid,
            snapshot: await readSnapshot(db, 'c1'),
            amount: rs(4000),
            paidOn: d(2023, 11, 7),
            mode: PaymentMode.cash,
            actor: kActor,
            attachments: <PreparedAttachment>[
              for (var i = 0; i < 11; i++) prepared('a$i'),
            ],
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(db.since(from), isEmpty);
    });

    test('a reversal carries its own attachments in its commit', () async {
      final l = smallLoan(paidRs: 10000);
      await seedLoan(db, l.contract, txs: l.txs);
      final from = db.batches.length;
      final r = await payments().reversePayment(
        ReversePaymentCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, 'c1'),
          transactionId: 'tx-p1',
          reason: 'Bounced',
          today: d(2023, 11, 7),
          actor: kActor,
          attachments: <PreparedAttachment>[prepared('r1'), prepared('r2')],
        ),
      );
      final b = db.since(from).single;
      expect(
        b.paths.where((String p) => p.contains('/attachments/')),
        hasLength(2),
      );
      expect(b.activity, hasLength(1));
      final act = (await activityDocs(db, kCid)).single;
      expect(act['type'], 'paymentReversed');
      expect((act['meta'] as Map<String, dynamic>)['attachments'], 2);
      expect((await rawAttachment(db, 'r1'))['txId'], r.id);
    });
  });

  group('AttachmentRepository', () {
    test(
      'add later to a payment: n docs + ONE attachmentAdded, one commit',
      () async {
        final l = smallLoan(paidRs: 10000);
        await seedLoan(db, l.contract, txs: l.txs);
        final from = db.batches.length;
        await attachments().addAttachments(
          cid: kCid,
          parent: AttachmentParent.transaction(
            txId: 'tx-p1',
            contract: l.contract,
          ),
          files: <PreparedAttachment>[prepared('x1'), prepared('x2')],
          activeCount: 3,
          actor: _collector.activity,
        );
        final b = db.since(from).single;
        expect(b.ops, 3);
        expect(b.activity, hasLength(1));
        final act = (await activityDocs(db, kCid)).single;
        expect(act['type'], 'attachmentAdded');
        expect(act['meta'], <String, dynamic>{
          'count': 2,
          'parentKind': 'transaction',
          'txId': 'tx-p1',
        });
        final x1 = await rawAttachment(db, 'x1');
        expect(x1['txId'], 'tx-p1');
        expect(x1['contractId'], 'c1');
      },
    );

    test('contract and borrower parents: ids per the rules', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      await attachments().addAttachments(
        cid: kCid,
        parent: AttachmentParent.contract(l.contract),
        files: <PreparedAttachment>[prepared('k1')],
        activeCount: 0,
        actor: kOwnerActor,
      );
      final k1 = await rawAttachment(db, 'k1');
      expect(k1['parentKind'], 'contract');
      expect(k1['parentId'], 'c1');
      expect(k1['contractId'], 'c1');
      expect(k1.containsKey('txId'), isFalse);

      await attachments().addAttachments(
        cid: kCid,
        parent: AttachmentParent.borrower(anita()),
        files: <PreparedAttachment>[prepared('b1', kind: AttachmentKind.pdf)],
        activeCount: 0,
        actor: kOwnerActor,
      );
      final b1 = await rawAttachment(db, 'b1');
      expect(b1['parentKind'], 'borrower');
      expect(b1['parentId'], 'b1');
      expect(b1['borrowerId'], 'b1');
      expect(b1.containsKey('contractId'), isFalse);
      expect(b1.containsKey('txId'), isFalse);
      final acts = await activityDocs(db, kCid);
      expect(acts, hasLength(2));
    });

    test('add past the 10 cap is rejected; nothing written', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final from = db.batches.length;
      await expectLater(
        attachments().addAttachments(
          cid: kCid,
          parent: AttachmentParent.contract(l.contract),
          files: <PreparedAttachment>[prepared('k1'), prepared('k2')],
          activeCount: 9,
          actor: kOwnerActor,
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (ValidationFailure f) => f.message,
            'message',
            contains('up to 10'),
          ),
        ),
      );
      expect(db.since(from), isEmpty);
      expect(
        await attachments().addAttachments(
          cid: kCid,
          parent: AttachmentParent.contract(l.contract),
          files: const <PreparedAttachment>[],
          activeCount: 10,
          actor: kOwnerActor,
        ),
        WriteOutcome.synced,
      );
    });

    test(
      'remove (owner): the update + ONE attachmentRemoved, one commit',
      () async {
        final l = smallLoan();
        await seedLoan(db, l.contract, txs: l.txs);
        final repo = attachments();
        await repo.addAttachments(
          cid: kCid,
          parent: AttachmentParent.contract(l.contract),
          files: <PreparedAttachment>[prepared('k1')],
          activeCount: 0,
          actor: kOwnerActor,
        );
        final att = (await repo.watchForContract(kCid, 'c1').first).single;
        final from = db.batches.length;
        await repo.remove(
          cid: kCid,
          attachment: att,
          actor: kOwnerActor,
          contract: l.contract,
          reason: '  wrong file ',
        );
        final b = db.since(from).single;
        expect(b.ops, 2);
        expect(b.activity, hasLength(1));
        final raw = await rawAttachment(db, 'k1');
        expect(raw['removed'], isTrue);
        expect(raw['removedBy'], kOwnerUid);
        expect(raw['removedByName'], kOwnerActor.name);
        expect(raw['removedAt'], isA<Timestamp>());
        expect(raw['removeReason'], 'wrong file');
        final removed = (await activityDocs(db, kCid))
            .where((Map<String, dynamic> a) => a['type'] == 'attachmentRemoved')
            .single;
        expect(removed['reason'], 'wrong file');
        expect((removed['meta'] as Map<String, dynamic>)['attachmentId'], 'k1');
        // Soft-hidden from the screens.
        expect(await repo.watchForContract(kCid, 'c1').first, isEmpty);
      },
    );

    test('remove without a reason omits removeReason', () async {
      final repo = attachments();
      await repo.addAttachments(
        cid: kCid,
        parent: AttachmentParent.borrower(anita()),
        files: <PreparedAttachment>[prepared('b1')],
        activeCount: 0,
        actor: kOwnerActor,
      );
      final att = (await repo.watchForBorrower(kCid, 'b1').first).single;
      await repo.remove(
        cid: kCid,
        attachment: att,
        actor: kOwnerActor,
        borrower: anita(),
        reason: '  ',
      );
      expect(
        (await rawAttachment(db, 'b1')).containsKey('removeReason'),
        isFalse,
      );
    });

    test('remove is refused for a collector, twice, a long reason, or a '
        'missing parent; nothing written', () async {
      final repo = attachments();
      await repo.addAttachments(
        cid: kCid,
        parent: AttachmentParent.borrower(anita()),
        files: <PreparedAttachment>[prepared('b1')],
        activeCount: 0,
        actor: kOwnerActor,
      );
      final att = (await repo.watchForBorrower(kCid, 'b1').first).single;
      final from = db.batches.length;
      await expectLater(
        repo.remove(
          cid: kCid,
          attachment: att,
          actor: _collector.activity,
          borrower: anita(),
        ),
        throwsA(isA<PermissionDeniedFailure>()),
      );
      await expectLater(
        repo.remove(
          cid: kCid,
          attachment: att.copyWith(removed: true),
          actor: kOwnerActor,
          borrower: anita(),
        ),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        repo.remove(
          cid: kCid,
          attachment: att,
          actor: kOwnerActor,
          borrower: anita(),
          reason: 'x' * 201,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        repo.remove(cid: kCid, attachment: att, actor: kOwnerActor),
        throwsA(isA<NotFoundFailure>()),
      );
      expect(db.since(from), isEmpty);
    });

    test('markUploaded and remoteState', () async {
      final repo = attachments();
      expect(await repo.remoteState(kCid, 'b1'), RemoteAttachmentState.absent);
      await repo.addAttachments(
        cid: kCid,
        parent: AttachmentParent.borrower(anita()),
        files: <PreparedAttachment>[prepared('b1')],
        activeCount: 0,
        actor: kOwnerActor,
      );
      expect(await repo.remoteState(kCid, 'b1'), RemoteAttachmentState.pending);
      final from = db.batches.length;
      await repo.markUploaded(kCid, 'b1');
      expect(db.since(from), isEmpty, reason: 'no activity batch');
      final raw = await rawAttachment(db, 'b1');
      expect(raw['status'], 'uploaded');
      expect(raw['uploadedAt'], isA<Timestamp>());
      expect(
        await repo.remoteState(kCid, 'b1'),
        RemoteAttachmentState.uploaded,
      );
      expect(await activityDocs(db, kCid), hasLength(1));
    });
  });

  group('commitWithAttachments', () {
    late Directory tmp;
    late AttachmentOutbox outbox;

    setUp(() async {
      tmp = Directory.systemTemp.createTempSync('commit_test');
      outbox = AttachmentOutbox(
        root: tmp,
        uid: kOwnerUid,
        gateway: FakeStorageGateway(),
        clock: clockAt(d(2023, 11, 7)),
        timer: TimerRecorder().call,
      );
      await outbox.load();
    });

    tearDown(() async {
      await outbox.dispose();
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    Future<PaymentWriteResult> record(
      ContractSnapshot snap,
      List<PreparedAttachment> files,
    ) => commitWithAttachments<PaymentWriteResult>(
      outbox: outbox,
      cid: kCid,
      files: files,
      commit: () => payments().recordPayment(
        RecordPaymentCommand(
          cid: kCid,
          snapshot: snap,
          amount: rs(4000),
          paidOn: d(2023, 11, 7),
          mode: PaymentMode.cash,
          actor: kActor,
          attachments: files,
        ),
      ),
    );

    test('a copy failure writes nothing', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final snap = await readSnapshot(db, 'c1');
      final from = db.batches.length;
      await expectLater(
        record(snap, <PreparedAttachment>[
          prepared('a1', path: '${tmp.path}/does-not-exist.jpg'),
        ]),
        throwsA(
          isA<ValidationFailure>().having(
            (ValidationFailure f) => f.message,
            'message',
            attachmentCopyFailedMessage,
          ),
        ),
      );
      expect(db.since(from), isEmpty, reason: 'no batch at all');
      expect(outbox.pendingCount, 0);
      expect(
        (await db.collection('companies/$kCid/transactions').get()).docs,
        hasLength(1),
        reason: 'only the seeded disbursement',
      );
    });

    test('files are queued BEFORE the batch, then kicked', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final snap = await readSnapshot(db, 'c1');
      final staged = <String>[];
      final path = sourceFile(tmp, 'photo.jpg');
      final r = await commitWithAttachments<PaymentWriteResult>(
        outbox: outbox,
        cid: kCid,
        files: <PreparedAttachment>[prepared('a1', path: path)],
        commit: () {
          expect(outbox.pendingCount, 1, reason: 'queued before commit');
          return payments().recordPayment(
            RecordPaymentCommand(
              cid: kCid,
              snapshot: snap,
              amount: rs(4000),
              paidOn: d(2023, 11, 7),
              mode: PaymentMode.cash,
              actor: kActor,
              attachments: <PreparedAttachment>[prepared('a1', path: path)],
            ),
          );
        },
        discardStaging: (Iterable<PreparedAttachment> f) async =>
            staged.addAll(f.map((PreparedAttachment p) => p.id)),
      );
      expect(r.outcome, WriteOutcome.synced);
      expect(staged, <String>['a1']);
      expect((await rawAttachment(db, 'a1'))['status'], isNotNull);
    });

    test('a rejected commit drops the queued files again', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final snap = await readSnapshot(db, 'c1');
      final path = sourceFile(tmp, 'photo.jpg');
      await expectLater(
        commitWithAttachments<void>(
          outbox: outbox,
          cid: kCid,
          files: <PreparedAttachment>[prepared('a1', path: path)],
          commit: () => throw const PermissionDeniedFailure(),
        ),
        throwsA(isA<PermissionDeniedFailure>()),
      );
      expect(outbox.pendingCount, 0);
      expect(outbox.localFile('a1'), isNull);
      // A validation failure inside the repository (amount) does the same.
      await expectLater(
        commitWithAttachments<PaymentWriteResult>(
          outbox: outbox,
          cid: kCid,
          files: <PreparedAttachment>[prepared('a2', path: path)],
          commit: () => payments().recordPayment(
            RecordPaymentCommand(
              cid: kCid,
              snapshot: snap,
              amount: rs(0),
              paidOn: d(2023, 11, 7),
              mode: PaymentMode.cash,
              actor: kActor,
            ),
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(outbox.pendingCount, 0);
    });

    test('no files: the commit runs directly; no outbox needed', () async {
      expect(
        await commitWithAttachments<int>(
          outbox: null,
          cid: kCid,
          files: const <PreparedAttachment>[],
          commit: () async => 7,
        ),
        7,
      );
      await expectLater(
        commitWithAttachments<int>(
          outbox: null,
          cid: kCid,
          files: <PreparedAttachment>[prepared('a1')],
          commit: () async => 7,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });
}
