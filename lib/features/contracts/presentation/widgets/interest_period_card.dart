import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/activity/activity_builder.dart'
    show activityRatePercent;
import '../../../../domain/ledger/ledger.dart';
import '../../../dashboard/presentation/due_row_status.dart' show promisedLabel;
import 'interest_status_pill.dart';

/// One period of an interest loan's timeline (Stitch 11c): due date,
/// interest (+ principal part), opening principal and rate, what was paid,
/// the status pill, days late, owner-action labels and rate markers.
/// Overdue periods get the terracotta rail and, for owners, "Actions".
class InterestPeriodCard extends StatelessWidget {
  const InterestPeriodCard({
    required this.period,
    this.principalPaid = Money.zero,
    this.onActions,
    this.held = Money.zero,
    this.fullyHeld = false,
    this.promisedOn,
    super.key,
  });

  final InterestPeriod period;

  /// Principal repaid by payments dated inside this period.
  final Money principalPaid;

  /// Owner only, overdue periods: opens the action sheet.
  final VoidCallback? onActions;

  /// The part of the period an open promise covers (zero when none).
  final Money held;

  /// Whether the promise covers all of its unpaid money: the period then
  /// shows Promised (amber) instead of Overdue.
  final bool fullyHeld;

  /// The covering promise's date (with [held]).
  final CivilDate? promisedOn;

  @override
  Widget build(BuildContext context) {
    final content = _content();
    if (period.status != InterestPeriodStatus.overdue || fullyHeld) {
      return AppCard(child: content);
    }
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.lgAll,
        border: Border.fromBorderSide(
          BorderSide(color: AppColors.overdueBorder),
        ),
      ),
      child: ClipRRect(
        borderRadius: AppRadii.lgAll,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const ColoredBox(
                color: AppColors.overdue,
                child: SizedBox(width: AppSizes.timelineRail),
              ),
              Expanded(
                child: Padding(padding: AppInsets.cardCompact, child: content),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content() {
    final p = period;
    final seq = p.seq;
    final part = p.principalPart;
    var main =
        '${formatInr(p.interest)} interest'
        '${part.isPositive ? ' + ${formatInr(part)} principal' : ''}';
    if (p.status == InterestPeriodStatus.upcoming) main = '$main due';
    if (p.status == InterestPeriodStatus.overdue) {
      main =
          '$main · ${p.daysOverdue} ${p.daysOverdue == 1 ? 'day' : 'days'} '
          'late';
    }
    final paidAny = p.paidInterest.isPositive || principalPaid.isPositive;
    final lines = <String>[
      if (paidAny)
        'Paid ${formatInr(p.paidInterest)} interest'
            '${principalPaid.isPositive ? ' + ${formatInr(principalPaid)} principal' : ''}',
      if (p.status == InterestPeriodStatus.overdue && paidAny)
        '${formatInr(p.unpaidInterest + p.unpaidPrincipalPart)} unpaid',
      if (held.isPositive && !fullyHeld) 'Promised ${formatInr(held)} of it',
      if (p.interestWaived.isPositive)
        '${formatInr(p.interestWaived)} interest waived',
      if (p.interestCapitalised.isPositive)
        '${formatInr(p.interestCapitalised)} added to principal',
      if (p.interestDeferred.isPositive)
        '${formatInr(p.interestDeferred)} deferred to closing'
            '${p.deferredPaid.isPositive ? ' · ${formatInr(p.deferredPaid)} paid' : ''}',
    ];
    final labels = <String>[
      for (final l in p.eventLabels)
        // The amount lines above already say waived / added / deferred.
        if (l.startsWith('Rate')) l,
    ];
    return Column(
      key: ValueKey<String>('interest_period_$seq'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Text(
                formatCivilDateWithWeekday(p.dueDate),
                style: AppTextStyles.titleMdTabular,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: fullyHeld
                  ? StatusPill(
                      key: ValueKey<String>('period_promised_$seq'),
                      label: promisedLabel(promisedOn),
                      kind: StatusKind.upcoming,
                      icon: Icons.handshake_outlined,
                    )
                  : InterestStatusPill(
                      key: ValueKey<String>('period_status_$seq'),
                      status: p.status,
                    ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          main,
          key: ValueKey<String>('period_main_$seq'),
          style: AppTextStyles.bodyMdTabular,
        ),
        Text(
          'Opening principal ${formatInr(p.openingPrincipal)} · '
          '${activityRatePercent(p.rateBps)}',
          style: AppTextStyles.bodySmTabular,
        ),
        for (final l in lines) Text(l, style: AppTextStyles.bodySmTabular),
        for (final l in labels) ...<Widget>[
          const SizedBox(height: AppSpacing.xxs),
          Row(
            children: <Widget>[
              const Icon(
                Icons.percent,
                size: AppSizes.iconSm,
                color: AppColors.primary,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  l,
                  key: ValueKey<String>('period_rate_marker_$seq'),
                  style: AppTextStyles.labelMdTabular.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (onActions != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: OutlinedButton(
              key: ValueKey<String>('period_actions_$seq'),
              onPressed: onActions,
              child: const Text('Actions'),
            ),
          ),
        ],
      ],
    );
  }
}
