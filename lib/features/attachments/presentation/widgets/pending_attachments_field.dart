import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/attachments/attachment_rules.dart';
import '../../../../domain/models/models.dart';
import '../../application/attachment_providers.dart';
import '../attachment_copy.dart';
import 'attachment_picker_sheet.dart';

/// Attachments picked while recording (or reversing) a payment, or while
/// creating / onboarding a loan, before it is saved: one row per file with
/// Remove, "Add attachment" (disabled at the 10 cap) and the "n of 10"
/// counter. The files are written in the payment's (or new contract's) own
/// batch; the owner of [files] discards them if the form is abandoned.
class PendingAttachmentsField extends ConsumerWidget {
  const PendingAttachmentsField({
    required this.files,
    required this.onChanged,
    this.enabled = true,
    this.parentKind = AttachmentParentKind.transaction,
    this.helperText = AttachmentCopy.recordHelper,
    super.key,
  });

  final List<PreparedAttachment> files;
  final ValueChanged<List<PreparedAttachment>> onChanged;
  final bool enabled;

  /// What the files will hang off (a payment by default; a new loan's
  /// contract on the New / Existing loan forms).
  final AttachmentParentKind parentKind;

  /// The line under the button while there is room.
  final String helperText;

  Future<void> _add(BuildContext context) async {
    final picked = await showAttachmentPickerSheet(
      context,
      parentKind: parentKind,
      activeCount: files.length,
    );
    if (picked == null) return;
    onChanged(<PreparedAttachment>[...files, picked]);
  }

  void _remove(WidgetRef ref, PreparedAttachment f) {
    unawaited(
      ref.read(attachmentActionsProvider).discardPrepared(<PreparedAttachment>[
        f,
      ]),
    );
    onChanged(<PreparedAttachment>[
      for (final x in files)
        if (x.id != f.id) x,
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final full = remainingAttachmentSlots(files.length) == 0;
    final label = AppTextStyles.labelMd.copyWith(
      color: AppColors.textSecondary,
    );
    return Column(
      key: const ValueKey<String>('pending_attachments'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: Text('Attachments (optional)', style: label)),
            Text(
              AttachmentCopy.count(files.length),
              key: const ValueKey<String>('pending_attachment_count'),
              style: AppTextStyles.labelMdTabular.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final f in files)
          Padding(
            key: ValueKey<String>('pending_attachment_${f.id}'),
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadii.baseAll,
                border: Border.fromBorderSide(
                  BorderSide(color: AppColors.border),
                ),
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: AppSpacing.md),
                child: Row(
                  children: <Widget>[
                    Icon(
                      f.isImage
                          ? Icons.image_outlined
                          : Icons.picture_as_pdf_outlined,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            f.fileName,
                            style: AppTextStyles.bodyMdTabular,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            <String>[
                              formatFileSize(f.sizeBytes),
                              if (f.caption != null) f.caption!,
                            ].join(' · '),
                            style: AppTextStyles.bodySmTabular,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: ValueKey<String>(
                        'pending_attachment_remove_${f.id}',
                      ),
                      tooltip: 'Remove ${f.fileName}',
                      onPressed: enabled ? () => _remove(ref, f) : null,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            key: const ValueKey<String>('pending_attachment_add'),
            onPressed: enabled && !full ? () => unawaited(_add(context)) : null,
            icon: const Icon(Icons.attach_file),
            label: const Text(AttachmentCopy.addAttachment),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Text(
            full ? AttachmentCopy.limitReached : helperText,
            key: full
                ? const ValueKey<String>('pending_attachment_full')
                : null,
            style: AppTextStyles.bodySm,
          ),
        ),
      ],
    );
  }
}
