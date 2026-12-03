import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../domain/attachments/attachment_rules.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../application/attachment_providers.dart';
import '../attachment_copy.dart';
import '../attachment_flows.dart';
import 'attachment_tile.dart';

/// An "Attachments" section: the title, the tabular "n of 10" counter,
/// "+ Add" (disabled at the 10 cap, with the reason), and one
/// [AttachmentTile] per active attachment. Any member can add; only owners
/// see Remove. [parent] null hides Add (read-only list).
class AttachmentStrip extends ConsumerWidget {
  const AttachmentStrip({
    required this.attachments,
    this.parent,
    this.title = AttachmentCopy.sectionTitle,
    this.loading = false,
    super.key,
  });

  /// The parent's attachments (removed ones are skipped).
  final List<Attachment> attachments;
  final AttachmentParent? parent;
  final String title;

  /// The list is still loading (shows a spinner instead of "none").
  final bool loading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = attachments.where((Attachment a) => a.isActive).toList();
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final parent = this.parent;
    final full = remainingAttachmentSlots(items.length) == 0;
    final contract = parent?.contract;
    final borrower = parent?.borrower;
    return Column(
      key: const ValueKey<String>('attachment_strip'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: AppInsets.sectionHeader,
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Flexible(child: Text(title, style: AppTextStyles.headlineSm)),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    AttachmentCopy.count(items.length),
                    key: const ValueKey<String>('attachment_count'),
                    style: AppTextStyles.labelMdTabular.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
              if (parent != null)
                OutlinedButton.icon(
                  key: const ValueKey<String>('attachment_add'),
                  onPressed: full
                      ? null
                      : () => unawaited(
                          addAttachmentTo(
                            context,
                            ref,
                            parent: parent,
                            current: items,
                          ),
                        ),
                  icon: const Icon(Icons.add),
                  label: const Text(AttachmentCopy.add),
                ),
            ],
          ),
        ),
        if (parent != null && full)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.info_outline,
                  size: AppSizes.iconSm,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    AttachmentCopy.limitReached,
                    key: const ValueKey<String>('attachment_limit'),
                    style: AppTextStyles.bodySmTabular,
                  ),
                ),
              ],
            ),
          ),
        if (items.isEmpty)
          AppCard(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : Text(
                    AttachmentCopy.none,
                    key: const ValueKey<String>('attachment_none'),
                    style: AppTextStyles.bodyMd.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
          )
        else
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (var i = 0; i < items.length; i++) ...<Widget>[
                  if (i > 0) const Divider(),
                  AttachmentTile(
                    attachment: items[i],
                    canRemove: isOwner,
                    contract: contract,
                    borrower: borrower,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
