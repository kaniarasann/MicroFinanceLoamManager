import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/firebase/activity_writer.dart';
import '../../../core/firebase/chunked_batch.dart';
import '../../../core/firebase/converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/firebase/write_outcome.dart';
import '../../../core/sync/attachment_outbox.dart' show RemoteAttachmentState;
import '../../../core/time/ist_clock.dart';
import '../../../domain/activity/activity_builder.dart';
import '../../../domain/attachments/attachment_rules.dart';
import '../../../domain/attachments/prepared_attachment.dart';
import '../../../domain/models/models.dart';

export '../../../core/firebase/write_outcome.dart' show WriteOutcome;

/// Field name of attachment validation errors.
const String attachmentsField = 'attachments';

/// Longest remove reason (the rules' cap), in code points.
const int maxAttachmentRemoveReason = 200;

/// Longest stored `createdByName` / `removedByName` (the rules' cap).
const int maxAttachmentPersonName = 80;

/// What an attachment hangs off: a payment (or reversal) of a contract, a
/// contract, or a borrower. Carries what the doc and the activity entry
/// need.
final class AttachmentParent {
  /// A payment, reversal or other ledger entry [txId] of [contract].
  const AttachmentParent.transaction({
    required String txId,
    required Contract this.contract,
  }) : kind = AttachmentParentKind.transaction,
       id = txId,
       borrower = null;

  const AttachmentParent.contract(Contract this.contract)
    : kind = AttachmentParentKind.contract,
      id = null,
      borrower = null;

  const AttachmentParent.borrower(Borrower this.borrower)
    : kind = AttachmentParentKind.borrower,
      id = null,
      contract = null;

  final AttachmentParentKind kind;
  final String? id;
  final Contract? contract;
  final Borrower? borrower;

  /// The parent doc id.
  String get parentId => id ?? contract?.id ?? borrower!.id;

  /// Set for transaction and contract parents only.
  String? get contractId => contract?.id;

  String get borrowerId => contract?.borrowerId ?? borrower!.id;

  /// Set for a transaction parent only.
  String? get txId => kind == AttachmentParentKind.transaction ? id : null;
}

/// Attachment metadata writes and reads
/// (`companies/{cid}/attachments/{id}`; Section 2 addendum 2026-12-02,
/// §3). The files themselves go through `AttachmentOutbox`.
///
/// - Docs are created in the action's own batch: the payment / reversal
///   batch (see `PaymentRepository`, via [docOp]) or [addAttachments]
///   (n docs + one `attachmentAdded` entry).
/// - [remove] (owner) is a soft-hide plus one `attachmentRemoved` entry.
/// - [markUploaded] is the outbox's status update (no activity).
class AttachmentRepository {
  AttachmentRepository({
    required FirebaseFirestore firestore,
    required Clock clock,
    Uuid uuid = const Uuid(),
    this.commitGrace = const Duration(seconds: 2),
  }) : _db = firestore,
       _refs = TypedRefs(firestore),
       _activity = ActivityWriter(firestore),
       _clock = clock,
       _uuid = uuid;

  final FirebaseFirestore _db;
  final TypedRefs _refs;
  final ActivityWriter _activity;
  final Clock _clock;
  final Uuid _uuid;

  /// How long a write waits for the server ack before it counts as queued.
  final Duration commitGrace;

  // ------------------------------------------------------------- reading

  /// Every not-removed attachment of [contractId] (the contract's own and
  /// its payments'), oldest first. Index: (contractId, clientCreatedAt).
  Stream<List<Attachment>> watchForContract(String cid, String contractId) =>
      _refs
          .attachments(cid)
          .where('contractId', isEqualTo: contractId)
          .orderBy('clientCreatedAt')
          .snapshots()
          .map(_active);

  /// Every attachment of [contractId], removed ones included (the loan
  /// timeline shows "added" and "removed" entries), oldest first. Same
  /// query and index as [watchForContract].
  Stream<List<Attachment>> watchHistoryForContract(
    String cid,
    String contractId,
  ) => _refs
      .attachments(cid)
      .where('contractId', isEqualTo: contractId)
      .orderBy('clientCreatedAt')
      .snapshots()
      .map(
        (QuerySnapshot<Attachment> s) => <Attachment>[
          for (final d in s.docs) d.data(),
        ],
      );

  /// Every not-removed attachment of the borrower itself (not its loans),
  /// oldest first. Index: (borrowerId, parentKind, clientCreatedAt).
  Stream<List<Attachment>> watchForBorrower(String cid, String borrowerId) =>
      _refs
          .attachments(cid)
          .where('borrowerId', isEqualTo: borrowerId)
          .where('parentKind', isEqualTo: AttachmentParentKind.borrower.name)
          .orderBy('clientCreatedAt')
          .snapshots()
          .map(_active);

  static List<Attachment> _active(QuerySnapshot<Attachment> s) => <Attachment>[
    for (final d in s.docs)
      if (d.data().isActive) d.data(),
  ];

  // ------------------------------------------------------- doc building

  /// The create doc of [file] on [parent] (status pending, not removed,
  /// unset optional fields absent).
  static Attachment buildDoc({
    required String cid,
    required AttachmentParent parent,
    required PreparedAttachment file,
    required ActivityActor actor,
    required DateTime now,
  }) => Attachment(
    id: file.id,
    parentKind: parent.kind,
    parentId: parent.parentId,
    contractId: parent.contractId,
    borrowerId: parent.borrowerId,
    txId: parent.txId,
    kind: file.kind,
    contentType: file.contentType,
    fileName: clipAttachmentFileName(file.fileName),
    sizeBytes: file.sizeBytes,
    caption: normalizeAttachmentCaption(file.caption),
    storagePath: FirestorePaths.attachmentStoragePath(cid, file.id),
    createdBy: actor.uid,
    createdByName: clipText(actor.name, maxAttachmentPersonName),
    clientCreatedAt: now,
    deviceId: actor.deviceId,
  );

  /// [doc]'s create as a one-op [BatchOp].
  BatchOp docOp(String cid, Attachment doc) =>
      (WriteBatch b) => b.set(_refs.attachment(cid, doc.id), doc);

  /// Throws [ValidationFailure] when [files] cannot be attached to an item
  /// that already has [activeCount] active attachments.
  static void validateFiles(
    List<PreparedAttachment> files, {
    int activeCount = 0,
  }) {
    final error =
        validateAttachmentCount(activeCount, adding: files.length) ??
        files
            .map(
              (PreparedAttachment f) =>
                  validateAttachmentSize(f.kind, f.sizeBytes) ??
                  validateAttachmentCaption(f.caption) ??
                  validateAttachmentFileName(
                    clipAttachmentFileName(f.fileName),
                  ),
            )
            .nonNulls
            .firstOrNull;
    if (error != null) throw ValidationFailure(attachmentsField, error.message);
  }

  // ------------------------------------------------------------- writing

  /// Adds [files] to [parent] later (any member): one batch of n docs plus
  /// ONE `attachmentAdded` entry. [activeCount] is the parent's current
  /// number of active attachments (the 10 cap; the rules cannot count).
  /// The files must already be in the outbox. Throws [ValidationFailure].
  Future<WriteOutcome> addAttachments({
    required String cid,
    required AttachmentParent parent,
    required List<PreparedAttachment> files,
    required int activeCount,
    required ActivityActor actor,
  }) {
    if (files.isEmpty) return Future<WriteOutcome>.value(WriteOutcome.synced);
    try {
      validateFiles(files, activeCount: activeCount);
    } on ValidationFailure catch (f) {
      return Future<WriteOutcome>.error(f);
    }
    final now = _clock.nowIst().toUtc();
    final batch = _db.batch();
    for (final f in files) {
      docOp(
        cid,
        buildDoc(cid: cid, parent: parent, file: f, actor: actor, now: now),
      )(batch);
    }
    _activity.addTo(
      batch,
      cid,
      ActivityBuilder.attachmentAdded(
        id: _uuid.v4(),
        parentKind: parent.kind,
        count: files.length,
        actor: actor,
        now: now,
        contract: parent.contract,
        borrower: parent.borrower,
        txId: parent.txId,
      ),
    );
    return awaitServerAck(batch.commit(), commitGrace, 'attachments add');
  }

  /// Owner only: soft-removes [attachment] (record and file are kept) plus
  /// ONE `attachmentRemoved` entry. Pass [contract] for a transaction or
  /// contract parent, [borrower] for a borrower parent. Throws
  /// [PermissionDeniedFailure] / [ValidationFailure].
  Future<WriteOutcome> remove({
    required String cid,
    required Attachment attachment,
    required ActivityActor actor,
    Contract? contract,
    Borrower? borrower,
    String? reason,
  }) {
    if (actor.role != Role.owner) {
      return Future<WriteOutcome>.error(const PermissionDeniedFailure());
    }
    if (attachment.removed) {
      return Future<WriteOutcome>.error(
        const ValidationFailure(
          attachmentsField,
          'This attachment has already been removed.',
        ),
      );
    }
    final why = reason?.trim();
    final cleanReason = why == null || why.isEmpty ? null : why;
    if (cleanReason != null &&
        cleanReason.runes.length > maxAttachmentRemoveReason) {
      return Future<WriteOutcome>.error(
        const ValidationFailure(
          attachmentsField,
          'Keep the reason to 200 characters.',
        ),
      );
    }
    final ActivityEvent event;
    try {
      event = ActivityBuilder.attachmentRemoved(
        id: _uuid.v4(),
        attachment: attachment,
        actor: actor,
        now: _clock.nowIst().toUtc(),
        contract: contract,
        borrower: borrower,
        reason: cleanReason,
      );
    } on ArgumentError {
      return Future<WriteOutcome>.error(const NotFoundFailure());
    }
    final batch = _db.batch()
      ..update(
        _db.doc(FirestorePaths.attachment(cid, attachment.id)),
        <String, Object?>{
          'removed': true,
          'removedBy': actor.uid,
          'removedByName': clipText(actor.name, maxAttachmentPersonName),
          'removedAt': FieldValue.serverTimestamp(),
          'removeReason': ?cleanReason,
        },
      );
    _activity.addTo(batch, cid, event);
    return awaitServerAck(batch.commit(), commitGrace, 'attachment remove');
  }

  /// The uploader's status update after the file reached Storage (not a
  /// user action, so no activity). Completes on the server ack, or after
  /// [ackTimeout] with the update still queued. Firebase errors propagate.
  Future<void> markUploaded(
    String cid,
    String attachmentId, {
    Duration ackTimeout = const Duration(seconds: 20),
  }) async {
    final write = _db
        .doc(FirestorePaths.attachment(cid, attachmentId))
        .update(<String, Object?>{
          'status': AttachmentStatus.uploaded.name,
          'uploadedAt': FieldValue.serverTimestamp(),
        });
    try {
      await write.timeout(ackTimeout);
    } on TimeoutException {
      // Queued; it lands when the connection allows.
    }
  }

  /// Where the metadata doc is: on the server (pending / uploaded), only
  /// in the local cache (its batch is still queued) or nowhere. Server
  /// errors propagate.
  Future<RemoteAttachmentState> remoteState(
    String cid,
    String attachmentId,
  ) async {
    final ref = _db.doc(FirestorePaths.attachment(cid, attachmentId));
    final server = await ref.get(const GetOptions(source: Source.server));
    if (server.exists) {
      return server.data()?['status'] == AttachmentStatus.uploaded.name
          ? RemoteAttachmentState.uploaded
          : RemoteAttachmentState.pending;
    }
    try {
      final cached = await ref.get(const GetOptions(source: Source.cache));
      return cached.exists
          ? RemoteAttachmentState.localOnly
          : RemoteAttachmentState.absent;
    } on FirebaseException {
      // Not in the cache.
      return RemoteAttachmentState.absent;
    }
  }
}
