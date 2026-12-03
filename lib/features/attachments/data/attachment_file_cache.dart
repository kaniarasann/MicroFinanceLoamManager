import 'dart:developer' as developer;
import 'dart:io';

import '../../../core/sync/attachment_outbox.dart';
import '../../../domain/models/attachment.dart';

/// Why an attachment's file could not be opened.
enum AttachmentFileUnavailable {
  /// Someone else's file that has not uploaded yet: "Waiting for upload
  /// from {name}'s phone".
  notUploadedYet,

  /// Uploaded, not cached here, and the download failed (offline):
  /// "Available when online".
  offline,
}

/// The result of [AttachmentFileCache.open].
sealed class AttachmentFileResult {
  const AttachmentFileResult();
}

/// The file is on this device.
final class AttachmentFileReady extends AttachmentFileResult {
  const AttachmentFileReady(this.file);

  final File file;
}

/// The file is not available; [reason] picks the copy.
final class AttachmentFileMissing extends AttachmentFileResult {
  const AttachmentFileMissing(this.reason);

  final AttachmentFileUnavailable reason;
}

/// Local copies of attachment files (Section 2 addendum 2026-12-02, §3
/// "Viewing"): the outbox (added on this device, not uploaded yet), then
/// the view cache `attachment_cache/{id}`, then a download (`writeToFile`)
/// into the cache when online. Files viewed once open offline.
final class AttachmentFileCache {
  AttachmentFileCache({
    required Directory root,
    required StorageGateway gateway,
    AttachmentOutbox? outbox,
  }) : cacheDir = AttachmentOutbox.attachmentCacheDir(root),
       _gateway = gateway,
       _outbox = outbox;

  final Directory cacheDir;
  final StorageGateway _gateway;
  final AttachmentOutbox? _outbox;

  File _cached(String id) => File('${cacheDir.path}/$id');

  /// The file of [attachment] when it is already on this device (no
  /// network), e.g. for thumbnails.
  File? localFile(Attachment attachment) {
    final queued = _outbox?.localFile(attachment.id);
    if (queued != null) return queued;
    final cached = _cached(attachment.id);
    return cached.existsSync() ? cached : null;
  }

  /// The file of [attachment]: local when possible, else downloaded into
  /// the cache.
  Future<AttachmentFileResult> open(Attachment attachment) async {
    final local = localFile(attachment);
    if (local != null) return AttachmentFileReady(local);
    if (!attachment.isUploaded) {
      return const AttachmentFileMissing(
        AttachmentFileUnavailable.notUploadedYet,
      );
    }
    final target = _cached(attachment.id);
    final part = File('${target.path}.part');
    try {
      await cacheDir.create(recursive: true);
      await _gateway.download(attachment.storagePath, part);
      return AttachmentFileReady(await part.rename(target.path));
    } on Object catch (e, st) {
      developer.log(
        'Attachment download failed',
        name: 'attachments.cache',
        error: e,
        stackTrace: st,
      );
      try {
        if (part.existsSync()) await part.delete();
      } on Object {
        // Best effort.
      }
      return const AttachmentFileMissing(AttachmentFileUnavailable.offline);
    }
  }
}
