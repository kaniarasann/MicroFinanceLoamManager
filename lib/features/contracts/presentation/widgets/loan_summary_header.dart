import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../core/widgets/summary_header.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../promises/application/promise_providers.dart';
import '../../application/contract_providers.dart';
import '../../application/loan_label.dart';
import 'contract_header_card.dart';

/// Loan detail [SummaryHeader] (IA § 7.2), for both loan kinds.
///
/// - Upfront: Balance (outstanding), the status / overdue / onboarded
///   pills, the previous ref, the principal-cleared bar and line, the
///   waived line, and the status line that replaced the old footer
///   ("Immediate action · Collect …" / "Next due …").
/// - Interest: Principal outstanding, the deferred amount, the status pill,
///   the next-due row and the overdue / promised status line.
///
/// Every figure comes from the same projection fields as before.
class LoanSummaryHeader extends ConsumerWidget {
  const LoanSummaryHeader({required this.view, super.key});

  final ContractView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promise = ref.watch(contractPromiseViewProvider(view.contract.id));
    final ip = view.interest;
    if (view.contract.isInterest && ip != null) {
      return _interest(ip, promise);
    }
    return _upfront(promise);
  }

  Widget _upfront(PromiseView? promise) {
    final p = view.projection;
    final c = view.contract;
    final (label, kind) = ContractHeaderCard.statusOf(c.status);
    final cleared = Money.min(p.totalPaid, c.sanctioned);
    final purpose = c.purpose;
    final onboarded = onboardedLabel(c);
    final previousRef = c.previousRef;
    final cancelled = c.status == ContractStatus.cancelled;
    final overdueAmount = promise?.effectiveOverdue ?? p.overdueAmount;
    final showOverdue = !cancelled && overdueAmount.isPositive;
    // The old footer: shown on an active, unsettled loan.
    final live = c.isActive && !p.isSettled;
    final immediate = view.immediate;
    final next = p.nextDue;
    final hasOverdue = promise?.hasEffectiveOverdue ?? p.hasOverdue;
    final String? statusLine = !live
        ? null
        : immediate.isPositive
        ? 'Immediate action · Collect ${formatInr(immediate)}'
        : next == null
        ? null // "Outstanding …" is the hero.
        : 'Next due ${formatInr(next.remaining)} · '
              '${formatCivilDateDayMonth(next.dueDate)}';
    return SummaryHeader(
      key: const ValueKey<String>('loan_summary_header'),
      title: c.borrowerName,
      subtitle: <String>[
        if (hasLoanName(c)) loanName(c),
        loanLabel(c.loanNo),
        frequencyLabel(c.frequency),
        if (purpose != null && purpose.isNotEmpty) purpose,
      ].join(' · '),
      heroLabel: 'Balance',
      heroAmount: p.outstanding,
      stats: <SummaryStat>[
        if (live && immediate.isPositive && next != null)
          SummaryStat(
            label: 'Next due',
            text:
                '${formatCivilDateDayMonth(next.dueDate)} · '
                '${formatInr(next.remaining)}',
          ),
      ],
      pills: <StatusPill>[
        StatusPill(
          key: const ValueKey<String>('contract_status'),
          label: label,
          kind: kind,
        ),
        if (showOverdue)
          StatusPill(
            key: const ValueKey<String>('overdue_pill'),
            label: 'Overdue · ${effectiveMaxDaysOverdue(p, promise)}d',
            kind: StatusKind.overdue,
            icon: Icons.warning_amber_rounded,
          ),
        if (onboarded != null)
          StatusPill(
            key: const ValueKey<String>('onboarded_pill'),
            label: onboarded,
            kind: StatusKind.info,
            icon: Icons.history,
          ),
      ],
      footer: <Widget>[
        if (onboarded != null && previousRef != null && previousRef.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(
              'Ref $previousRef',
              key: const ValueKey<String>('previous_ref'),
              style: AppTextStyles.bodyMdTabular.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        Text(
          'Principal cleared',
          style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xs),
        Semantics(
          label: '${p.clearedBps ~/ 100}% cleared',
          child: ClipRRect(
            borderRadius: AppRadii.fullAll,
            child: LinearProgressIndicator(
              value: p.clearedBps / bpsScale,
              minHeight: AppSizes.clearedBarHeight,
              color: AppColors.collected,
              backgroundColor: AppColors.track,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${formatInr(cleared)} / ${formatInr(c.sanctioned)} · '
          '${p.cyclesPaid}/${p.cyclesTotal} cycles',
          key: const ValueKey<String>('cleared_line'),
          style: AppTextStyles.bodyMdTabular,
        ),
        if (p.totalWaived.isPositive)
          Text(
            'Waived ${formatInr(p.totalWaived)}',
            key: const ValueKey<String>('waived_line'),
            style: AppTextStyles.bodySmTabular,
          ),
        if (statusLine != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          _StatusLine(
            text: statusLine,
            color: immediate.isPositive && hasOverdue
                ? AppColors.overdue
                : AppColors.textPrimary,
          ),
        ],
      ],
    );
  }

  Widget _interest(InterestProjection ip, PromiseView? promise) {
    final c = view.contract;
    final (label, kind) = ContractHeaderCard.statusOf(c.status);
    final cancelled = c.status == ContractStatus.cancelled;
    final active = c.isActive && !ip.isClosed;
    final next = ip.nextDue;
    // The overlay only when its promise holds money (else the raw figures).
    final hold = promise != null && promise.isHolding ? promise : null;
    final isOverdue = hold?.hasEffectiveOverdue ?? ip.hasOverdue;
    final overdue =
        hold?.effectiveOverdue ?? ip.overdueInterest + ip.overduePrincipalParts;
    final days = hold == null
        ? ip.maxDaysOverdue
        : effectiveMaxDaysOverdue(view.projection, hold);
    // The old interest footer (overdue → promised); "Next due" and
    // "Principal outstanding" are already the row and the hero.
    final String? statusLine = !active
        ? null
        : isOverdue
        ? 'Overdue ${formatInr(overdue)} · ${days}d late'
        : hold != null
        ? 'Promised ${formatInr(hold.held)} · '
              '${formatCivilDateDayMonth(hold.open!.promisedOn ?? hold.open!.recordedOnDate)}'
        : null;
    return SummaryHeader(
      key: const ValueKey<String>('interest_header'),
      title: c.borrowerName,
      subtitle:
          '${hasLoanName(c) ? '${loanName(c)} · ' : ''}'
          '${loanLabel(c.loanNo)} · Interest per period · '
          '${frequencyLabel(c.frequency)}',
      heroLabel: 'Principal outstanding',
      heroAmount: ip.principalOutstanding,
      stats: <SummaryStat>[
        if (!cancelled && ip.deferredOutstanding.isPositive)
          SummaryStat(label: 'Deferred', money: ip.deferredOutstanding),
      ],
      pills: <StatusPill>[
        StatusPill(
          key: const ValueKey<String>('contract_status'),
          label: label,
          kind: kind,
        ),
        if (!cancelled && active && isOverdue)
          StatusPill(
            key: const ValueKey<String>('overdue_pill'),
            label: 'Overdue · ${days}d',
            kind: StatusKind.overdue,
            icon: Icons.warning_amber_rounded,
          ),
      ],
      footer: <Widget>[
        if (!cancelled && active && next != null)
          MergeSemantics(
            key: const ValueKey<String>('interest_next_due'),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xxs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  'Next due · ${formatCivilDateWithWeekday(next.date)}',
                  style: AppTextStyles.bodyMdTabular,
                ),
                MoneyText(next.amount),
              ],
            ),
          ),
        if (statusLine != null) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          _StatusLine(
            text: statusLine,
            color: isOverdue ? AppColors.overdue : AppColors.upcoming,
          ),
        ],
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    key: const ValueKey<String>('contract_footer_label'),
    style: AppTextStyles.labelLgTabular.copyWith(color: color),
  );
}
