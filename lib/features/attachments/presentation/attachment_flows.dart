import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_failure.dart';
import '../../../domain/attachments/attachment_rules.dart';
import '../../../domain/models/models.dart';
import '../application/attachment_providers.dart';
import 'attachment_copy.dart';
import 'screens/attachment_viewer_screen.dart';
import 'widgets/attachment_picker_sheet.dart';

// UI flows shared by the strip, the tiles and the payment sheet. Every
// provider is read before the first await, so a widget that unmounts
// mid-flow does not use a disposed ref.

/// "+ Add" on an existing payment, loan or borrower: picker → one batch
/// (n docs + one `attachmentAdded` entry) → a snackbar.
Future<void> addAttachmentTo(
  BuildContext context,
  WidgetRef ref, {
  required AttachmentParent parent,
  required Iterable<Attachment> current,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final actions = ref.read(attachmentActionsProvider);
  final activeCount = activeAttachmentCount(current);
  final file = await showAttachmentPickerSheet(
    context,
    parentKind: parent.kind,
    activeCount: activeCount,
  );
  if (file == null) return;
  try {
    final outcome = await actions.add(
      parent: parent,
      files: <PreparedAttachment>[file],
      activeCount: activeCount,
    );
    messenger?.showSnackBar(
      SnackBar(
        content: Text(AttachmentCopy.saved(outcome, AttachmentCopy.added)),
      ),
    );
  } on AppFailure catch (f) {
    unawaited(actions.discardPrepared(<PreparedAttachment>[file]));
    messenger?.showSnackBar(SnackBar(content: Text(f.userMessage)));
  } on Object {
    unawaited(actions.discardPrepared(<PreparedAttachment>[file]));
    messenger?.showSnackBar(
      const SnackBar(content: Text(AttachmentCopy.addFailed)),
    );
  }
}

/// Opens [attachment]: a photo in the full-screen viewer, a PDF in the
/// device's PDF app (with a Share fallback when there is none). A file
/// that is not on this phone and cannot be fetched explains why.
Future<void> openAttachment(
  BuildContext context,
  WidgetRef ref,
  Attachment attachment, {
  Contract? contract,
  Borrower? borrower,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final actions = ref.read(attachmentActionsProvider);
  final launcher = ref.read(attachmentLauncherProvider);
  final File? file = await _fetch(actions, attachment, messenger);
  if (file == null) return;
  // A download may have filled the cache: refresh the thumbnail.
  if (context.mounted) ref.invalidate(attachmentThumbFileProvider(attachment));
  if (attachment.isImage) {
    if (!context.mounted) return;
    await showAttachmentViewer(
      context,
      attachment: attachment,
      file: file,
      contract: contract,
      borrower: borrower,
    );
    return;
  }
  var opened = false;
  try {
    opened = await launcher.openPdf(file, attachment);
  } on Object {
    opened = false;
  }
  if (opened) return;
  messenger?.showSnackBar(
    SnackBar(
      content: const Text(AttachmentCopy.noPdfViewer),
      action: SnackBarAction(
        label: AttachmentCopy.share,
        onPressed: () =>
            unawaited(_share(launcher, file, attachment, messenger)),
      ),
    ),
  );
}

/// Shares [attachment]'s file through the system share sheet.
Future<void> shareAttachment(
  BuildContext context,
  WidgetRef ref,
  Attachment attachment,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final actions = ref.read(attachmentActionsProvider);
  final launcher = ref.read(attachmentLauncherProvider);
  final file = await _fetch(actions, attachment, messenger);
  if (file == null) return;
  await _share(launcher, file, attachment, messenger);
}

/// The message for a file that is not available here.
String attachmentUnavailableMessage(
  Attachment attachment,
  AttachmentFileUnavailable reason,
) => switch (reason) {
  AttachmentFileUnavailable.notUploadedYet => AttachmentCopy.othersPending(
    attachment.createdByName,
  ),
  AttachmentFileUnavailable.offline => AttachmentCopy.availableWhenOnline,
};

Future<File?> _fetch(
  AttachmentActions actions,
  Attachment attachment,
  ScaffoldMessengerState? messenger,
) async {
  final AttachmentFileResult r;
  try {
    r = await actions.open(attachment);
  } on Object {
    messenger?.showSnackBar(
      const SnackBar(content: Text(AttachmentCopy.openFailed)),
    );
    return null;
  }
  switch (r) {
    case AttachmentFileReady(:final file):
      return file;
    case AttachmentFileMissing(:final reason):
      messenger?.showSnackBar(
        SnackBar(
          key: const ValueKey<String>('attachment_unavailable'),
          content: Text(attachmentUnavailableMessage(attachment, reason)),
        ),
      );
      return null;
  }
}

Future<void> _share(
  AttachmentLauncher launcher,
  File file,
  Attachment attachment,
  ScaffoldMessengerState? messenger,
) async {
  try {
    await launcher.share(file, attachment);
  } on Object {
    messenger?.showSnackBar(
      const SnackBar(content: Text(AttachmentCopy.shareFailed)),
    );
  }
}
