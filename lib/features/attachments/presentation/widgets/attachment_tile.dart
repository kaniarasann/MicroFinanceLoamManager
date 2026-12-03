import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/models/models.dart';
import '../../application/attachment_providers.dart';
import '../attachment_copy.dart';
import '../attachment_flows.dart';
import 'attachment_status_pill.dart';
import 'remove_attachment_dialog.dart';

enum _Action { open, share, remove }

/// One attachment: a photo thumbnail (from the file on this phone) or a
/// PDF tile, the file name, caption, size, who added it and when, the
/// upload status, and Open / Share / Remove (owner only). Tapping opens
/// it. Pass [contract] for a payment or loan attachment, [borrower] for a
/// borrower's.
class AttachmentTile extends ConsumerWidget {
  const AttachmentTile({
    required this.attachment,
    required this.canRemove,
    this.contract,
    this.borrower,
    super.key,
  });

  final Attachment attachment;

  /// Owners only (the rules reject a collector's removal too).
  final bool canRemove;
  final Contract? contract;
  final Borrower? borrower;

  void _open(BuildContext context, WidgetRef ref) => unawaited(
    openAttachment(
      context,
      ref,
      attachment,
      contract: contract,
      borrower: borrower,
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = attachment;
    final caption = a.caption;
    return Material(
      key: ValueKey<String>('attachment_tile_${a.id}'),
      color: AppColors.transparent,
      child: InkWell(
        onTap: () => _open(context, ref),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Semantics(
                button: true,
                label: '${AttachmentCopy.open} ${a.fileName}',
                excludeSemantics: true,
                child: _Thumb(attachment: a),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      a.fileName,
                      style: AppTextStyles.bodyMdTabular.copyWith(
                        fontWeight: AppTextStyles.titleMd.fontWeight,
                        fontVariations: AppTextStyles.titleMd.fontVariations,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (caption != null && caption.isNotEmpty)
                      Text(
                        caption,
                        key: ValueKey<String>('attachment_caption_${a.id}'),
                        style: AppTextStyles.bodyMd,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    Text(
                      AttachmentCopy.meta(a),
                      style: AppTextStyles.bodySmTabular.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    AttachmentStatusPill(attachment: a),
                  ],
                ),
              ),
              PopupMenuButton<_Action>(
                key: ValueKey<String>('attachment_menu_${a.id}'),
                tooltip: 'Attachment options',
                icon: const Icon(Icons.more_vert),
                onSelected: (_Action v) => unawaited(switch (v) {
                  _Action.open => openAttachment(
                    context,
                    ref,
                    a,
                    contract: contract,
                    borrower: borrower,
                  ),
                  _Action.share => shareAttachment(context, ref, a),
                  _Action.remove => showRemoveAttachmentDialog(
                    context,
                    attachment: a,
                    contract: contract,
                    borrower: borrower,
                  ),
                }),
                itemBuilder: (BuildContext _) => <PopupMenuEntry<_Action>>[
                  PopupMenuItem<_Action>(
                    key: ValueKey<String>('attachment_open_${a.id}'),
                    value: _Action.open,
                    child: const ListTile(
                      leading: Icon(Icons.open_in_new),
                      title: Text(AttachmentCopy.open),
                    ),
                  ),
                  PopupMenuItem<_Action>(
                    key: ValueKey<String>('attachment_share_${a.id}'),
                    value: _Action.share,
                    child: const ListTile(
                      leading: Icon(Icons.share_outlined),
                      title: Text(AttachmentCopy.share),
                    ),
                  ),
                  if (canRemove)
                    PopupMenuItem<_Action>(
                      key: ValueKey<String>('attachment_remove_${a.id}'),
                      value: _Action.remove,
                      child: const ListTile(
                        leading: Icon(
                          Icons.delete_outline,
                          color: AppColors.overdue,
                        ),
                        title: Text(AttachmentCopy.remove),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 72dp square: the photo from this phone (decoded at 144px), else a
/// photo / PDF icon with its kind written under it.
class _Thumb extends ConsumerWidget {
  const _Thumb({required this.attachment});

  final Attachment attachment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = attachment;
    final file = a.isImage
        ? ref.watch(attachmentThumbFileProvider(a)).value
        : null;
    final Widget child;
    if (file != null) {
      child = Image.file(
        file,
        key: ValueKey<String>('attachment_thumb_image_${a.id}'),
        cacheWidth: AppSizes.attachmentThumbCacheWidth,
        fit: BoxFit.cover,
        errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
            _placeholder(a),
      );
    } else {
      child = _placeholder(a);
    }
    return SizedBox.square(
      dimension: AppSizes.attachmentThumb,
      child: ClipRRect(
        borderRadius: AppRadii.baseAll,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: const BoxDecoration(
            borderRadius: AppRadii.baseAll,
            border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
          ),
          child: child,
        ),
      ),
    );
  }

  static Widget _placeholder(Attachment a) => ColoredBox(
    color: a.isImage ? AppColors.track : AppColors.primarySubtle,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            a.isImage ? Icons.image_outlined : Icons.picture_as_pdf_outlined,
            color: a.isImage ? AppColors.textSecondary : AppColors.primary,
          ),
          Text(
            a.isImage ? 'Photo' : 'PDF',
            style: AppTextStyles.labelMd.copyWith(
              color: AppColors.textSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
          ),
        ],
      ),
    ),
  );
}
