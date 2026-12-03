/// Picked and processed attachment files, before they are attached
/// (Section 2 addendum 2026-12-02, §3 "Enqueue"). Pure values: the file I/O
/// lives in `features/attachments/data`.
library;

import '../models/attachment.dart';
import 'attachment_rules.dart';

/// Where a picked file came from.
enum AttachmentSource { camera, gallery, pdf }

/// What a picker returned: a local file path plus what is known about it.
final class PickedAttachmentFile {
  const PickedAttachmentFile({
    required this.path,
    required this.source,
    this.name,
    this.mimeType,
  });

  /// A readable local path (the picker's own cached copy).
  final String path;
  final AttachmentSource source;

  /// The original file name, when the picker reports one.
  final String? name;

  /// The MIME type, when the picker reports one.
  final String? mimeType;
}

/// A picked file that has been compressed (photos) or size-checked (PDFs)
/// and validated, ready to be enqueued and attached. [id] is the client
/// uuid v4 that becomes the attachment doc id and the Storage object name.
final class PreparedAttachment {
  const PreparedAttachment({
    required this.id,
    required this.localPath,
    required this.kind,
    required this.fileName,
    required this.sizeBytes,
    this.caption,
    this.ownsFile = false,
  });

  final String id;

  /// The processed file on this device.
  final String localPath;
  final AttachmentKind kind;

  /// The stored file name (`Photo 2026-12-02 14:05.jpg` or the PDF's name).
  final String fileName;

  /// The stored size (after compression).
  final int sizeBytes;

  /// Optional, trimmed, ≤ [maxAttachmentCaption] code points.
  final String? caption;

  /// [localPath] is a staging file this app created (a compressed photo),
  /// deleted once it is copied to the outbox or the add is abandoned.
  final bool ownsFile;

  /// `image/jpeg` or `application/pdf`.
  String get contentType => attachmentContentType(kind);

  bool get isImage => kind == AttachmentKind.image;

  /// A copy with [caption] (normalised: trimmed, null when blank).
  PreparedAttachment withCaption(String? caption) => PreparedAttachment(
    id: id,
    localPath: localPath,
    kind: kind,
    fileName: fileName,
    sizeBytes: sizeBytes,
    caption: normalizeAttachmentCaption(caption),
    ownsFile: ownsFile,
  );
}
