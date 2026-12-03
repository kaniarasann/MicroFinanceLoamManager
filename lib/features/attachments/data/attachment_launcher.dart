import 'dart:developer' as developer;
import 'dart:io';

import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../../domain/models/attachment.dart';

/// Hands an attachment's local file to other apps: the device's PDF
/// viewer and the Android share sheet. Injectable, so widget tests use a
/// fake.
abstract interface class AttachmentLauncher {
  /// Opens a PDF in the device's viewer. False when no app can open it.
  Future<bool> openPdf(File file, Attachment attachment);

  /// Shares the file through the system share sheet.
  Future<void> share(File file, Attachment attachment);
}

/// The file name a receiving app sees: [Attachment.fileName] with path
/// separators and reserved characters replaced, always ending in `.jpg`
/// or `.pdf` so the type is recognised.
String shareFileName(Attachment attachment) {
  final ext = attachment.isImage ? '.jpg' : '.pdf';
  var name = attachment.fileName
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
      .trim();
  if (name.isEmpty || name.startsWith('.')) name = 'Attachment$name';
  if (!name.toLowerCase().endsWith(ext)) {
    if (attachment.isImage && name.toLowerCase().endsWith('.jpeg')) {
      return name;
    }
    name = '$name$ext';
  }
  return name;
}

/// [AttachmentLauncher] on `open_filex` and `share_plus`.
///
/// Cached and queued files are named by attachment id with no extension,
/// so each open / share first copies the file to
/// `{temp}/attachment_share/{id}/{fileName}`. Copies older than
/// [keepFor] are deleted on the next open / share.
final class SystemAttachmentLauncher implements AttachmentLauncher {
  SystemAttachmentLauncher({
    required Future<Directory> Function() tempDir,
    this.keepFor = const Duration(hours: 1),
    DateTime Function()? now,
  }) : _tempDir = tempDir,
       // A file-age cut-off, not a civil date: the system clock is right.
       _now = now ?? DateTime.now;

  final Future<Directory> Function() _tempDir;
  final Duration keepFor;
  final DateTime Function() _now;

  @override
  Future<bool> openPdf(File file, Attachment attachment) async {
    final named = await namedCopy(file, attachment);
    final r = await OpenFilex.open(named.path, type: 'application/pdf');
    return r.type == ResultType.done;
  }

  @override
  Future<void> share(File file, Attachment attachment) async {
    final named = await namedCopy(file, attachment);
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(named.path, mimeType: attachment.contentType)],
      ),
    );
  }

  /// A copy of [file] named for other apps (see [shareFileName]).
  Future<File> namedCopy(File file, Attachment attachment) async {
    final root = Directory('${(await _tempDir()).path}/attachment_share');
    await _purge(root, keep: attachment.id);
    final dir = Directory('${root.path}/${attachment.id}');
    if (dir.existsSync()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    return file.copy('${dir.path}/${shareFileName(attachment)}');
  }

  Future<void> _purge(Directory root, {required String keep}) async {
    if (!root.existsSync()) return;
    final cutoff = _now().subtract(keepFor);
    try {
      await for (final e in root.list(followLinks: false)) {
        if (e.path.endsWith('${Platform.pathSeparator}$keep') ||
            e.path.endsWith('/$keep')) {
          continue;
        }
        final stat = await e.stat();
        if (stat.modified.isBefore(cutoff)) {
          await e.delete(recursive: true);
        }
      }
    } on FileSystemException catch (e) {
      developer.log('attachment share purge: $e', name: 'attachments');
    }
  }
}
