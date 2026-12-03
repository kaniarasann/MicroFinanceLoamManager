/// Pure attachment rules (Section 2 addendum 2026-12-02, §3): which files
/// may be picked, what is stored, size and count caps, caption and file
/// name limits, and the photo file-name synthesis. The UI, the repository
/// and `firestore.rules` / `storage.rules` all mirror these numbers.
library;

import '../models/attachment.dart';

/// Stored content type of a photo (every image is re-encoded to JPEG).
const String attachmentImageContentType = 'image/jpeg';

/// Stored content type of a PDF.
const String attachmentPdfContentType = 'application/pdf';

/// Largest stored image, after compression (3 MB).
const int maxAttachmentImageBytes = 3145728;

/// Largest stored PDF (10 MB).
const int maxAttachmentPdfBytes = 10485760;

/// Most active (not removed) attachments on one payment, loan or borrower.
const int maxActiveAttachments = 10;

/// Longest caption, in code points.
const int maxAttachmentCaption = 80;

/// Longest file name, in code points.
const int maxAttachmentFileName = 120;

/// Why a picked file or its details cannot be attached. Each carries the
/// user-facing message shown inline in the picker sheet.
enum AttachmentError {
  unsupportedType(
    'Only photos (JPEG, PNG, HEIC, WebP) and PDF files can be attached.',
  ),
  emptyFile('This file is empty.'),
  imageTooLarge('This photo is larger than 3 MB, even after compressing it.'),
  pdfTooLarge('This PDF is larger than 10 MB. Choose a smaller file.'),
  tooMany('You can attach up to 10 files here. Remove one to add another.'),
  captionTooLong('Keep the caption to 80 characters or fewer.'),
  fileNameInvalid('The file name must be 1 to 120 characters.');

  const AttachmentError(this.message);

  final String message;
}

const Map<String, AttachmentKind> _byMime = <String, AttachmentKind>{
  'image/jpeg': AttachmentKind.image,
  'image/jpg': AttachmentKind.image,
  'image/pjpeg': AttachmentKind.image,
  'image/png': AttachmentKind.image,
  'image/heic': AttachmentKind.image,
  'image/heif': AttachmentKind.image,
  'image/webp': AttachmentKind.image,
  'application/pdf': AttachmentKind.pdf,
};

const Map<String, AttachmentKind> _byExtension = <String, AttachmentKind>{
  'jpg': AttachmentKind.image,
  'jpeg': AttachmentKind.image,
  'png': AttachmentKind.image,
  'heic': AttachmentKind.image,
  'heif': AttachmentKind.image,
  'webp': AttachmentKind.image,
  'pdf': AttachmentKind.pdf,
};

/// The kind of a picked file, from its MIME type when known, else its file
/// name's extension (both case-insensitive). Null when it is not an allowed
/// input type (JPEG, PNG, HEIC/HEIF, WebP or PDF).
AttachmentKind? attachmentKindOf({String? mimeType, String? fileName}) {
  final mime = mimeType?.trim().toLowerCase();
  if (mime != null && mime.isNotEmpty) {
    final byMime = _byMime[mime];
    if (byMime != null) return byMime;
  }
  final name = fileName?.trim().toLowerCase();
  if (name == null) return null;
  final dot = name.lastIndexOf('.');
  if (dot < 0) return null;
  return _byExtension[name.substring(dot + 1)];
}

/// The stored content type of [kind].
String attachmentContentType(AttachmentKind kind) => switch (kind) {
  AttachmentKind.image => attachmentImageContentType,
  AttachmentKind.pdf => attachmentPdfContentType,
};

/// The stored size cap of [kind].
int maxAttachmentBytes(AttachmentKind kind) => switch (kind) {
  AttachmentKind.image => maxAttachmentImageBytes,
  AttachmentKind.pdf => maxAttachmentPdfBytes,
};

/// Checks the input type of a picked file.
AttachmentError? validateAttachmentType({String? mimeType, String? fileName}) =>
    attachmentKindOf(mimeType: mimeType, fileName: fileName) == null
    ? AttachmentError.unsupportedType
    : null;

/// Checks a file's size (for an image, the size after compression).
AttachmentError? validateAttachmentSize(AttachmentKind kind, int sizeBytes) {
  if (sizeBytes <= 0) return AttachmentError.emptyFile;
  if (sizeBytes <= maxAttachmentBytes(kind)) return null;
  return switch (kind) {
    AttachmentKind.image => AttachmentError.imageTooLarge,
    AttachmentKind.pdf => AttachmentError.pdfTooLarge,
  };
}

/// Checks that adding [adding] files to an item with [activeCount] active
/// ones stays within [maxActiveAttachments].
AttachmentError? validateAttachmentCount(int activeCount, {int adding = 1}) =>
    activeCount + adding > maxActiveAttachments
    ? AttachmentError.tooMany
    : null;

/// How many more files an item with [activeCount] active ones can take.
int remainingAttachmentSlots(int activeCount) =>
    activeCount >= maxActiveAttachments
    ? 0
    : maxActiveAttachments - activeCount;

/// The number of not-removed attachments in [items].
int activeAttachmentCount(Iterable<Attachment> items) =>
    items.where((Attachment a) => a.isActive).length;

/// Checks an optional caption (blank counts as none).
AttachmentError? validateAttachmentCaption(String? caption) {
  final c = caption?.trim();
  if (c == null || c.isEmpty) return null;
  return c.runes.length > maxAttachmentCaption
      ? AttachmentError.captionTooLong
      : null;
}

/// Checks a stored file name.
AttachmentError? validateAttachmentFileName(String fileName) {
  final n = fileName.runes.length;
  return n == 0 || n > maxAttachmentFileName
      ? AttachmentError.fileNameInvalid
      : null;
}

/// The first problem with a file about to be attached, or null when it can
/// be attached: type (by [mimeType] / [fileName]), size, count, caption and
/// file name, in that order.
AttachmentError? validateNewAttachment({
  required String fileName,
  required int sizeBytes,
  required int activeCount,
  String? mimeType,
  String? caption,
}) {
  final kind = attachmentKindOf(mimeType: mimeType, fileName: fileName);
  if (kind == null) return AttachmentError.unsupportedType;
  return validateAttachmentSize(kind, sizeBytes) ??
      validateAttachmentCount(activeCount) ??
      validateAttachmentCaption(caption) ??
      validateAttachmentFileName(fileName);
}

/// A caption ready to store: trimmed, null when blank.
String? normalizeAttachmentCaption(String? caption) {
  final c = caption?.trim();
  return c == null || c.isEmpty ? null : c;
}

/// [fileName] trimmed and capped at [maxAttachmentFileName] code points,
/// keeping the extension (e.g. `.pdf`) when the name has to be cut. A blank
/// name becomes [fallback].
String clipAttachmentFileName(String fileName, {String fallback = 'File'}) {
  final name = fileName.trim();
  if (name.isEmpty) return fallback;
  final runes = name.runes.toList();
  if (runes.length <= maxAttachmentFileName) return name;
  final dot = name.lastIndexOf('.');
  final ext = dot > 0 ? name.substring(dot) : '';
  final extRunes = ext.runes.length;
  if (extRunes == 0 || extRunes >= maxAttachmentFileName ~/ 2) {
    return String.fromCharCodes(runes.take(maxAttachmentFileName));
  }
  final stem = runes.take(maxAttachmentFileName - extRunes);
  return '${String.fromCharCodes(stem)}$ext';
}

String _two(int v) => v.toString().padLeft(2, '0');

/// `Photo 2026-12-02 14:05.jpg`. [istWall] carries the IST wall-clock
/// fields (from `Clock.nowIst()`); its zone is ignored.
String photoFileName(DateTime istWall) =>
    'Photo ${istWall.year}-${_two(istWall.month)}-${_two(istWall.day)} '
    '${_two(istWall.hour)}:${_two(istWall.minute)}.jpg';
