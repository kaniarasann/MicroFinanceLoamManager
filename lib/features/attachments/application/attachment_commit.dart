import '../../../core/errors/app_failure.dart';
import '../../../core/sync/attachment_outbox.dart';
import '../../../domain/attachments/prepared_attachment.dart';
import '../data/attachment_repository.dart' show attachmentsField;

/// Copy when the picked files could not be saved into the outbox.
const String attachmentCopyFailedMessage =
    "Couldn't save the attachments on this phone, so nothing was recorded. "
    'Try again.';

/// Runs an action that creates attachment docs (Section 2 addendum
/// 2026-12-02, §3 "Enqueue"):
///
/// 1. [files] are copied into [outbox] and the manifest is written;
/// 2. only then is [commit] (the Firestore batch) run;
/// 3. the outbox is kicked so the uploads start.
///
/// A copy failure throws [ValidationFailure] and [commit] never runs, so
/// nothing is written. When [commit] throws (validation, rules rejection)
/// the queued files are dropped again. [discardStaging] deletes the
/// staging copies once they are in the outbox.
Future<T> commitWithAttachments<T>({
  required AttachmentOutbox? outbox,
  required String cid,
  required List<PreparedAttachment> files,
  required Future<T> Function() commit,
  Future<void> Function(Iterable<PreparedAttachment> files)? discardStaging,
}) async {
  if (files.isEmpty) return commit();
  if (outbox == null) {
    throw const ValidationFailure(
      attachmentsField,
      attachmentCopyFailedMessage,
    );
  }
  try {
    await outbox.enqueueAll(<OutboxFile>[
      for (final f in files)
        OutboxFile(
          cid: cid,
          attachmentId: f.id,
          sourcePath: f.localPath,
          contentType: f.contentType,
          sizeBytes: f.sizeBytes,
        ),
    ]);
  } on OutboxCopyException {
    throw const ValidationFailure(
      attachmentsField,
      attachmentCopyFailedMessage,
    );
  }
  final T result;
  try {
    result = await commit();
  } on Object {
    await outbox.discard(files.map((PreparedAttachment f) => f.id));
    rethrow;
  }
  if (discardStaging != null) await discardStaging(files);
  outbox.kick();
  return result;
}
