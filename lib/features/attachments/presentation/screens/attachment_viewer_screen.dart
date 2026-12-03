import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../application/attachment_providers.dart';
import '../attachment_copy.dart';
import '../widgets/remove_attachment_dialog.dart';

/// Opens [file] (a photo of [attachment]) full screen over everything,
/// including sheets and dialogs.
Future<void> showAttachmentViewer(
  BuildContext context, {
  required Attachment attachment,
  required File file,
  Contract? contract,
  Borrower? borrower,
}) => Navigator.of(context, rootNavigator: true).push<void>(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (BuildContext _) => AttachmentViewerScreen(
      attachment: attachment,
      file: file,
      contract: contract,
      borrower: borrower,
    ),
  ),
);

/// Full-screen photo viewer with pinch-zoom (Section 2 addendum
/// 2026-12-02, §3 "Viewing"): Share for everyone, Remove for owners. The
/// photo and its caption stay inside the safe area (clear of a landscape
/// camera cutout) while the dark backdrop fills the screen.
class AttachmentViewerScreen extends ConsumerWidget {
  const AttachmentViewerScreen({
    required this.attachment,
    required this.file,
    this.contract,
    this.borrower,
    super.key,
  });

  final Attachment attachment;
  final File file;
  final Contract? contract;
  final Borrower? borrower;

  Future<void> _share(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(attachmentLauncherProvider).share(file, attachment);
    } on Object {
      messenger?.showSnackBar(
        const SnackBar(content: Text(AttachmentCopy.shareFailed)),
      );
    }
  }

  Future<void> _remove(BuildContext context) async {
    final navigator = Navigator.of(context);
    final removed = await showRemoveAttachmentDialog(
      context,
      attachment: attachment,
      contract: contract,
      borrower: borrower,
    );
    if (removed == true && navigator.mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final caption = attachment.caption;
    const onDark = AppColors.onViewerBackdrop;
    return Scaffold(
      key: const ValueKey<String>('attachment_viewer'),
      backgroundColor: AppColors.viewerBackdrop,
      appBar: AppBar(
        backgroundColor: AppColors.viewerBackdrop,
        foregroundColor: onDark,
        iconTheme: const IconThemeData(color: onDark),
        actionsIconTheme: const IconThemeData(color: onDark),
        title: Text(
          attachment.fileName,
          style: AppTextStyles.titleMdTabular.copyWith(color: onDark),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          IconButton(
            key: const ValueKey<String>('attachment_viewer_share'),
            tooltip: AttachmentCopy.share,
            onPressed: () => unawaited(_share(context, ref)),
            icon: const Icon(Icons.share_outlined),
          ),
          if (isOwner)
            IconButton(
              key: const ValueKey<String>('attachment_viewer_remove'),
              tooltip: AttachmentCopy.remove,
              onPressed: () => unawaited(_remove(context)),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: InteractiveViewer(
                key: const ValueKey<String>('attachment_viewer_zoom'),
                maxScale: AppSizes.viewerMaxScale,
                child: Center(
                  child: Image.file(
                    file,
                    fit: BoxFit.contain,
                    semanticLabel: caption ?? attachment.fileName,
                    errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                        Text(
                          AttachmentCopy.openFailed,
                          style: AppTextStyles.bodyMd.copyWith(color: onDark),
                        ),
                  ),
                ),
              ),
            ),
            if (caption != null && caption.isNotEmpty)
              Padding(
                padding: AppInsets.cardCompact,
                child: Text(
                  caption,
                  key: const ValueKey<String>('attachment_viewer_caption'),
                  style: AppTextStyles.bodyMd.copyWith(color: onDark),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: Text(
                AttachmentCopy.meta(attachment),
                style: AppTextStyles.bodySmTabular.copyWith(color: onDark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
