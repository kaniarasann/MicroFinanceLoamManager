import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../../domain/attachments/prepared_attachment.dart';

/// Picks one file from a source (Section 2 addendum 2026-12-02, §6): the
/// system camera, the photo gallery, or a PDF through the Storage Access
/// Framework. None of them needs a CAMERA or storage permission.
/// Injectable, so widget tests use a fake.
abstract interface class AttachmentSourcePicker {
  /// The picked file, or null when the user cancelled.
  Future<PickedAttachmentFile?> pick(AttachmentSource source);
}

/// [AttachmentSourcePicker] on `image_picker` (camera / gallery intents)
/// and `file_picker` (PDF only).
final class SystemAttachmentSourcePicker implements AttachmentSourcePicker {
  SystemAttachmentSourcePicker({
    required Future<Directory> Function() tempDir,
    ImagePicker? images,
  }) : _tempDir = tempDir,
       _images = images ?? ImagePicker();

  final Future<Directory> Function() _tempDir;
  final ImagePicker _images;

  @override
  Future<PickedAttachmentFile?> pick(AttachmentSource source) async {
    switch (source) {
      case AttachmentSource.camera:
      case AttachmentSource.gallery:
        final x = await _images.pickImage(
          source: source == AttachmentSource.camera
              ? ImageSource.camera
              : ImageSource.gallery,
        );
        if (x == null) return null;
        return PickedAttachmentFile(
          path: x.path,
          source: source,
          name: x.name,
          mimeType: x.mimeType,
        );
      case AttachmentSource.pdf:
        final f = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const <String>['pdf'],
        );
        if (f == null) return null;
        final path = f.path ?? await _copyToTemp(f);
        return PickedAttachmentFile(
          path: path,
          source: source,
          name: f.name,
          mimeType: 'application/pdf',
        );
    }
  }

  /// A picked document without a local path (a content URI): its bytes are
  /// copied to an app temp file so the preparer can read it.
  Future<String> _copyToTemp(PlatformFile f) async {
    final dir = Directory('${(await _tempDir()).path}/attachment_picked');
    await dir.create(recursive: true);
    final target = File('${dir.path}/${const Uuid().v4()}.pdf');
    final sink = target.openWrite();
    try {
      await sink.addStream(f.readAsByteStream());
    } finally {
      await sink.close();
    }
    return target.path;
  }
}
