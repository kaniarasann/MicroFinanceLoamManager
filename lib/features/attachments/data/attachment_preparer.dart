import 'dart:developer' as developer;
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/time/ist_clock.dart';
import '../../../domain/attachments/attachment_rules.dart';
import '../../../domain/attachments/prepared_attachment.dart';
import '../../../domain/models/attachment.dart';
import 'attachment_repository.dart' show attachmentsField;
import 'image_compressor.dart';

/// Copy when a photo cannot be read or compressed.
const String photoUnreadableMessage =
    "Couldn't read this photo. Try another one.";

/// Copy when a picked file cannot be read.
const String fileUnreadableMessage = "Couldn't read this file. Try again.";

/// Turns a picker result into a [PreparedAttachment] (Section 2 addendum
/// 2026-12-02, §3 "Enqueue", step 1): checks the type, compresses photos to
/// JPEG in [stagingDir] and checks the size cap and the caption. Every
/// problem is a [ValidationFailure] carrying the inline message.
final class AttachmentPreparer {
  AttachmentPreparer({
    required ImageCompressor compressor,
    required Future<Directory> Function() stagingDir,
    required Clock clock,
    Uuid uuid = const Uuid(),
  }) : _compressor = compressor,
       _stagingDir = stagingDir,
       _clock = clock,
       _uuid = uuid;

  final ImageCompressor _compressor;
  final Future<Directory> Function() _stagingDir;
  final Clock _clock;
  final Uuid _uuid;

  static Never _invalid(String message) =>
      throw ValidationFailure(attachmentsField, message);

  /// Validates and processes [file]. [activeCount] is the item's current
  /// number of active attachments plus those already picked in this flow.
  Future<PreparedAttachment> prepare(
    PickedAttachmentFile file, {
    String? caption,
    int activeCount = 0,
  }) async {
    final countError = validateAttachmentCount(activeCount);
    if (countError != null) _invalid(countError.message);
    final captionError = validateAttachmentCaption(caption);
    if (captionError != null) _invalid(captionError.message);
    final kind = attachmentKindOf(mimeType: file.mimeType, fileName: file.name);
    if (kind == null) _invalid(AttachmentError.unsupportedType.message);

    final id = _uuid.v4();
    final source = File(file.path);
    if (kind == AttachmentKind.pdf) {
      final int size;
      try {
        size = await source.length();
      } on FileSystemException {
        _invalid(fileUnreadableMessage);
      }
      final sizeError = validateAttachmentSize(kind, size);
      if (sizeError != null) _invalid(sizeError.message);
      return PreparedAttachment(
        id: id,
        localPath: file.path,
        kind: kind,
        fileName: clipAttachmentFileName(
          file.name ?? 'Document.pdf',
          fallback: 'Document.pdf',
        ),
        sizeBytes: size,
        caption: normalizeAttachmentCaption(caption),
      );
    }

    final dir = await _stagingDir();
    await dir.create(recursive: true);
    final target = '${dir.path}/$id.jpg';
    final int size;
    try {
      size = await _compressor.compressToJpeg(
        sourcePath: file.path,
        targetPath: target,
      );
    } on Object catch (e, st) {
      developer.log(
        'Photo compression failed',
        name: 'attachments',
        error: e,
        stackTrace: st,
      );
      await _delete(target);
      _invalid(photoUnreadableMessage);
    }
    final sizeError = validateAttachmentSize(kind, size);
    if (sizeError != null) {
      await _delete(target);
      _invalid(sizeError.message);
    }
    return PreparedAttachment(
      id: id,
      localPath: target,
      kind: kind,
      fileName: photoFileName(_clock.nowIst()),
      sizeBytes: size,
      caption: normalizeAttachmentCaption(caption),
      ownsFile: true,
    );
  }

  /// Deletes the staging files of [files] (the user abandoned the add, or
  /// they were copied to the outbox).
  Future<void> discard(Iterable<PreparedAttachment> files) async {
    for (final f in files) {
      if (f.ownsFile) await _delete(f.localPath);
    }
  }

  static Future<void> _delete(String path) async {
    try {
      final f = File(path);
      if (f.existsSync()) await f.delete();
    } on Object {
      // Best effort.
    }
  }
}
