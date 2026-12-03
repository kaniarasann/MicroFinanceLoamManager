import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/errors/app_failure.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/attachments/attachment_rules.dart';
import '../../../../domain/models/models.dart';
import '../../../contracts/presentation/widgets/ledger_banner.dart';
import '../../application/attachment_providers.dart';
import '../attachment_copy.dart';

/// Opens the attachment picker (bottom sheet on phones, dialog on wider
/// windows). Resolves to the prepared file with its caption, or null when
/// the user cancelled (any picked file is then discarded). [activeCount]
/// is the item's active attachments plus files already picked in this
/// flow (the 10 cap).
Future<PreparedAttachment?> showAttachmentPickerSheet(
  BuildContext context, {
  required AttachmentParentKind parentKind,
  required int activeCount,
}) => showAdaptiveSheet<PreparedAttachment>(
  context,
  (BuildContext _) =>
      AttachmentPickerSheet(parentKind: parentKind, activeCount: activeCount),
);

/// "Add attachment": Take photo / Choose from gallery / Choose PDF, an
/// optional caption (≤ 80), the masked-Aadhaar hint on borrowers, and the
/// validation message inline. Photos are compressed when picked.
class AttachmentPickerSheet extends ConsumerStatefulWidget {
  const AttachmentPickerSheet({
    required this.parentKind,
    required this.activeCount,
    super.key,
  });

  final AttachmentParentKind parentKind;
  final int activeCount;

  @override
  ConsumerState<AttachmentPickerSheet> createState() =>
      _AttachmentPickerSheetState();
}

class _AttachmentPickerSheetState extends ConsumerState<AttachmentPickerSheet> {
  final TextEditingController _caption = TextEditingController();
  late final AttachmentActions _actions;
  PreparedAttachment? _prepared;
  bool _busy = false;
  bool _done = false;
  String? _error;

  bool get _full => remainingAttachmentSlots(widget.activeCount) == 0;

  @override
  void initState() {
    super.initState();
    // Bound while ref is usable: dispose discards an abandoned pick.
    _actions = ref.read(attachmentActionsProvider);
  }

  @override
  void dispose() {
    final p = _prepared;
    if (!_done && p != null) {
      unawaited(_actions.discardPrepared(<PreparedAttachment>[p]));
    }
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pick(AttachmentSource source) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await ref
          .read(attachmentSourcePickerProvider)
          .pick(source);
      if (picked == null || !mounted) return;
      final prepared = await _actions.prepare(
        picked,
        activeCount: widget.activeCount,
      );
      if (!mounted) {
        unawaited(_actions.discardPrepared(<PreparedAttachment>[prepared]));
        return;
      }
      final previous = _prepared;
      if (previous != null) {
        unawaited(_actions.discardPrepared(<PreparedAttachment>[previous]));
      }
      setState(() => _prepared = prepared);
    } on ValidationFailure catch (f) {
      if (mounted) setState(() => _error = f.message);
    } on Object {
      if (mounted) setState(() => _error = AttachmentCopy.pickFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _attach() {
    final p = _prepared;
    if (p == null) return;
    _done = true;
    Navigator.of(context).pop(p.withCaption(_caption.text));
  }

  @override
  Widget build(BuildContext context) {
    final prepared = _prepared;
    final captionError = validateAttachmentCaption(_caption.text)?.message;
    final canAttach = prepared != null && !_busy && captionError == null;
    final sourcesEnabled = !_busy && !_full;
    Widget source(AttachmentSource s, IconData icon, String label) =>
        OutlinedButton.icon(
          key: ValueKey<String>('attachment_source_${s.name}'),
          onPressed: sourcesEnabled ? () => unawaited(_pick(s)) : null,
          icon: Icon(icon),
          label: Text(label),
          style: OutlinedButton.styleFrom(
            alignment: AlignmentDirectional.centerStart,
          ),
        );
    return Column(
      key: const ValueKey<String>('attachment_picker_sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            const Expanded(
              child: Text(
                AttachmentCopy.pickerTitle,
                style: AppTextStyles.headlineSm,
              ),
            ),
            IconButton(
              key: const ValueKey<String>('attachment_picker_close'),
              tooltip: AttachmentCopy.close,
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        if (widget.parentKind == AttachmentParentKind.borrower) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          const LedgerBanner(
            key: ValueKey<String>('attachment_aadhaar_hint'),
            text: AttachmentCopy.aadhaarHint,
            kind: StatusKind.info,
            icon: Icons.shield_outlined,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        source(
          AttachmentSource.camera,
          Icons.photo_camera_outlined,
          AttachmentCopy.takePhoto,
        ),
        const SizedBox(height: AppSpacing.sm),
        source(
          AttachmentSource.gallery,
          Icons.photo_library_outlined,
          AttachmentCopy.chooseGallery,
        ),
        const SizedBox(height: AppSpacing.sm),
        source(
          AttachmentSource.pdf,
          Icons.picture_as_pdf_outlined,
          AttachmentCopy.choosePdf,
        ),
        if (_full) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Text(
            AttachmentCopy.limitReached,
            key: const ValueKey<String>('attachment_picker_full'),
            style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
          ),
        ],
        if (_busy) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          const Row(
            key: ValueKey<String>('attachment_preparing'),
            children: <Widget>[
              SizedBox.square(
                dimension: AppSizes.iconSm,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  AttachmentCopy.preparing,
                  style: AppTextStyles.bodyMd,
                ),
              ),
            ],
          ),
        ],
        if (prepared != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          _PickedFileRow(file: prepared),
        ],
        if (_error != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.error_outline,
                size: AppSizes.iconSm,
                color: AppColors.overdue,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  _error!,
                  key: const ValueKey<String>('attachment_picker_error'),
                  style: AppTextStyles.bodyMd.copyWith(
                    color: AppColors.overdue,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('attachment_caption'),
          controller: _caption,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (String _) => setState(() {}),
          decoration: InputDecoration(
            labelText: AttachmentCopy.captionLabel,
            hintText: AttachmentCopy.captionHint,
            errorText: captionError,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            TextButton(
              key: const ValueKey<String>('attachment_picker_cancel'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(AttachmentCopy.cancel),
            ),
            FilledButton.icon(
              key: const ValueKey<String>('attachment_confirm'),
              onPressed: canAttach ? _attach : null,
              icon: const Icon(Icons.attach_file),
              label: const Text(AttachmentCopy.attach),
            ),
          ],
        ),
      ],
    );
  }
}

class _PickedFileRow extends StatelessWidget {
  const _PickedFileRow({required this.file});

  final PreparedAttachment file;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey<String>('attachment_picked_file'),
    decoration: const BoxDecoration(
      color: AppColors.surface,
      borderRadius: AppRadii.baseAll,
      border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
    ),
    child: Padding(
      padding: AppInsets.cardCompact,
      child: Row(
        children: <Widget>[
          Icon(
            file.isImage ? Icons.image_outlined : Icons.picture_as_pdf_outlined,
            color: AppColors.primary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  file.fileName,
                  style: AppTextStyles.bodyMdTabular,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  formatFileSize(file.sizeBytes),
                  style: AppTextStyles.bodySmTabular,
                ),
              ],
            ),
          ),
          const Icon(
            Icons.check_circle_outline,
            size: AppSizes.iconSm,
            color: AppColors.collected,
            semanticLabel: 'Ready',
          ),
        ],
      ),
    ),
  );
}
