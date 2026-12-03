import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../application/attachment_providers.dart';
import '../attachment_copy.dart';

/// What an attachment's upload status shows.
enum AttachmentUploadView {
  /// Uploaded: no pill.
  none,

  /// Queued on this phone.
  waiting,

  /// Queued on this phone after a failed attempt (backing off).
  retrying,

  /// Uploading from this phone now.
  uploading,

  /// This phone gave up: "Upload failed · Retry".
  failed,

  /// Added on another member's phone and not uploaded yet.
  othersPending,
}

/// The status of [attachment] given this phone's outbox entry [queued]
/// (null when not queued here) and the signed-in [uid].
AttachmentUploadView attachmentUploadView(
  Attachment attachment,
  OutboxItemStatus? queued, {
  String? uid,
}) {
  if (queued != null) {
    return switch (queued.phase) {
      OutboxPhase.failed => AttachmentUploadView.failed,
      OutboxPhase.uploading => AttachmentUploadView.uploading,
      OutboxPhase.waiting =>
        queued.isRetrying
            ? AttachmentUploadView.retrying
            : AttachmentUploadView.waiting,
    };
  }
  if (attachment.isUploaded) return AttachmentUploadView.none;
  // Not in this phone's queue: the user's own file is still waiting (the
  // queue may not have loaded yet, or it is on their other phone).
  return uid != null && attachment.createdBy == uid
      ? AttachmentUploadView.waiting
      : AttachmentUploadView.othersPending;
}

/// The upload status pill (Section 2 addendum 2026-12-02, §6). Colour is
/// never the only signal: each state has an icon and a label.
/// - Waiting to upload / retrying / uploading: amber + cloud upload.
/// - Upload failed · Retry: terracotta + error, tapping it retries.
/// - Someone else's pending file: neutral + hourglass, "Waiting for upload
///   from {name}'s phone".
/// - Uploaded: nothing.
class AttachmentStatusPill extends ConsumerWidget {
  const AttachmentStatusPill({required this.attachment, super.key});

  final Attachment attachment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = attachment;
    final view = attachmentUploadView(
      a,
      ref.watch(outboxStatusProvider(a.id)),
      uid: ref.watch(currentUidProvider),
    );
    final key = ValueKey<String>('attachment_status_${a.id}');
    switch (view) {
      case AttachmentUploadView.none:
        return SizedBox.shrink(key: key);
      case AttachmentUploadView.waiting:
      case AttachmentUploadView.retrying:
      case AttachmentUploadView.uploading:
        return StatusPill(
          key: key,
          label: switch (view) {
            AttachmentUploadView.retrying => AttachmentCopy.retrying,
            AttachmentUploadView.uploading => AttachmentCopy.uploading,
            _ => AttachmentCopy.waitingToUpload,
          },
          kind: StatusKind.upcoming,
          icon: Icons.cloud_upload_outlined,
          maxLines: 2,
        );
      case AttachmentUploadView.othersPending:
        return StatusPill(
          key: key,
          label: AttachmentCopy.othersPending(a.createdByName),
          kind: StatusKind.neutral,
          icon: Icons.hourglass_empty,
          maxLines: 2,
        );
      case AttachmentUploadView.failed:
        return Semantics(
          button: true,
          label: AttachmentCopy.uploadFailed,
          excludeSemantics: true,
          child: InkWell(
            key: ValueKey<String>('attachment_retry_${a.id}'),
            borderRadius: AppRadii.fullAll,
            onTap: () => unawaited(_retry(context, ref)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.minTouchTarget,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: 1,
                child: StatusPill(
                  key: key,
                  label: AttachmentCopy.uploadFailed,
                  kind: StatusKind.overdue,
                  icon: Icons.error_outline,
                  maxLines: 2,
                ),
              ),
            ),
          ),
        );
    }
  }

  Future<void> _retry(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(attachmentActionsProvider).retry(attachment.id);
      messenger?.showSnackBar(
        const SnackBar(content: Text(AttachmentCopy.retryQueued)),
      );
    } on Object {
      messenger?.showSnackBar(
        const SnackBar(content: Text(AttachmentCopy.addFailed)),
      );
    }
  }
}
