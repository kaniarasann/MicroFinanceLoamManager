import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../application/timeline_copy.dart';
import '../timeline_visuals.dart';

/// One timeline entry (C-2): icon + label, amount, the effect line, note,
/// "who · time" (IST) and, for a reversed / undone entry, the pill with a
/// link to its correction. [highlighted] marks the entry picked on the
/// chart. [onLink] opens the linked entry; [onTap] selects this one.
class TimelineEntryTile extends StatelessWidget {
  const TimelineEntryTile({
    required this.entry,
    required this.today,
    this.highlighted = false,
    this.onTap,
    this.onLink,
    super.key,
  });

  final TimelineEntry entry;
  final CivilDate today;
  final bool highlighted;
  final VoidCallback? onTap;
  final ValueChanged<String>? onLink;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final status = timelineEntryStatus(e.kind);
    final effect = timelineEffectLine(e, today);
    final by = timelineByLine(e);
    final link = timelineLinkLabel(e);
    final amount = e.amount;
    final struck = e.reversed || e.undone;
    final note = e.note?.trim();
    return Material(
      color: highlighted ? AppColors.primarySubtle : AppColors.transparent,
      borderRadius: AppRadii.mdAll,
      child: InkWell(
        borderRadius: AppRadii.mdAll,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
          decoration: highlighted
              ? BoxDecoration(
                  borderRadius: AppRadii.mdAll,
                  border: Border.all(
                    color: AppColors.borderFocus,
                    width: AppSizes.borderWidth,
                  ),
                )
              : null,
          padding: const EdgeInsets.symmetric(
            vertical: AppSpacing.sm,
            horizontal: AppSpacing.xs,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: AppSizes.avatarSm,
                height: AppSizes.avatarSm,
                decoration: BoxDecoration(
                  color: status.tint,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  timelineEntryIcon(e.kind),
                  size: AppSizes.iconSm,
                  color: status.foreground,
                ),
              ),
              const SizedBox(width: AppSpacing.sm + AppSpacing.xs),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            timelineEntryLabel(e),
                            style: AppTextStyles.titleMd,
                          ),
                        ),
                        if (amount != null) ...<Widget>[
                          const SizedBox(width: AppSpacing.sm),
                          MoneyText(
                            amount,
                            color: struck
                                ? AppColors.textTertiary
                                : AppColors.textPrimary,
                          ),
                        ],
                      ],
                    ),
                    if (effect != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        effect,
                        key: ValueKey<String>('effect_${e.id}'),
                        style: AppTextStyles.bodyMdTabular.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    if (note != null && note.isNotEmpty) ...<Widget>[
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        '“$note”',
                        style: AppTextStyles.bodyMd.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    if (by != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        by,
                        style: AppTextStyles.labelMdTabular.copyWith(
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                    if (struck || link != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xs),
                      Wrap(
                        spacing: AppSpacing.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          if (e.reversed)
                            const StatusPill(
                              label: 'Reversed',
                              kind: StatusKind.overdue,
                              icon: Icons.undo,
                            ),
                          if (e.undone)
                            const StatusPill(
                              label: 'Undone',
                              kind: StatusKind.neutral,
                              icon: Icons.undo,
                            ),
                          if (link != null && onLink != null)
                            TextButton(
                              key: ValueKey<String>('link_${e.id}'),
                              onPressed: () => onLink!(e.linkedId!),
                              child: Text('$link →'),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
