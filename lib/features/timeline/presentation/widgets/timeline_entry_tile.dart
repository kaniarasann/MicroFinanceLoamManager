import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../application/timeline_copy.dart';
import '../timeline_visuals.dart';

/// One timeline entry (C-2): a status dot on the month's rail, the day
/// label (first row of a day), label, amount and "Bal ₹…" when it moves
/// the balance, the effect line, note, "who · time" (IST) and, for a
/// reversed / undone entry, the pill with a link to its correction.
/// [highlighted] marks the entry picked on the chart. [onLink] opens the
/// linked entry; [onTap] selects this one.
class TimelineEntryTile extends StatelessWidget {
  const TimelineEntryTile({
    required this.entry,
    required this.today,
    this.highlighted = false,
    this.dayLabel,
    this.dayKey,
    this.railAbove = false,
    this.railBelow = false,
    this.onTap,
    this.onLink,
    super.key,
  });

  final TimelineEntry entry;
  final CivilDate today;
  final bool highlighted;

  /// "Today · 14 Dec" on a day's first row (key [dayKey]), else null.
  final String? dayLabel;
  final String? dayKey;

  /// Draw the rail line above / below this row's dot (the month's first
  /// row has none above, its last none below).
  final bool railAbove;
  final bool railBelow;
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
    final balance = timelineBalanceAfter(e);
    return Material(
      color: highlighted ? AppColors.primarySubtle : AppColors.transparent,
      borderRadius: AppRadii.mdAll,
      child: InkWell(
        borderRadius: AppRadii.mdAll,
        onTap: onTap,
        child: Stack(
          children: <Widget>[
            _rail(),
            _body(e, status, effect, by, link, amount, struck, note, balance),
          ],
        ),
      ),
    );
  }

  /// The rail segment behind the dot column, full row height.
  Widget _rail() => Positioned(
    top: railAbove ? 0 : _dotTop + AppSizes.timelineDot / 2,
    bottom: railBelow ? 0 : null,
    height: railBelow
        ? null
        : (railAbove ? _dotTop + AppSizes.timelineDot / 2 : 0),
    left: _railLeft,
    width: AppSizes.timelineLine,
    child: const ColoredBox(color: AppColors.border),
  );

  static const double _dotTop = AppSpacing.sm + AppSpacing.xs;
  static const double _railLeft =
      AppSpacing.xs + (AppSizes.timelineDotColumn - AppSizes.timelineLine) / 2;

  Widget _body(
    TimelineEntry e,
    StatusKind status,
    String? effect,
    String? by,
    String? link,
    Money? amount,
    bool struck,
    String? note,
    Money? balance,
  ) {
    return Container(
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
          SizedBox(
            width: AppSizes.timelineDotColumn,
            child: Padding(
              padding: const EdgeInsets.only(top: _dotTop - AppSpacing.sm),
              child: Center(
                child: Container(
                  key: ValueKey<String>('dot_${e.id}'),
                  width: AppSizes.timelineDot,
                  height: AppSizes.timelineDot,
                  decoration: BoxDecoration(
                    color: status.foreground,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.surface,
                      width: AppSizes.borderWidth,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (dayLabel != null) ...<Widget>[
                  Text(
                    dayLabel!,
                    key: dayKey == null ? null : ValueKey<String>(dayKey!),
                    style: AppTextStyles.labelMdStrongTabular.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // The kind's icon beside its label: the dot's colour
                    // is never the only signal.
                    Padding(
                      padding: const EdgeInsets.only(
                        top: AppSpacing.xxs,
                        right: AppSpacing.xs,
                      ),
                      child: Icon(
                        timelineEntryIcon(e.kind),
                        size: AppSizes.iconSm,
                        color: status.foreground,
                      ),
                    ),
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
                // The effect line (wraps), then "Bal ₹…" right-aligned.
                if (effect != null || balance != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.xxs),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: effect == null
                            ? const SizedBox.shrink()
                            : Text(
                                effect,
                                key: ValueKey<String>('effect_${e.id}'),
                                style: AppTextStyles.bodyMdTabular.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                      ),
                      if (balance != null) ...<Widget>[
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          'Bal ${formatInr(balance)}',
                          key: ValueKey<String>('bal_${e.id}'),
                          textAlign: TextAlign.end,
                          style: AppTextStyles.labelMdStrongTabular.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ],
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
    );
  }
}
