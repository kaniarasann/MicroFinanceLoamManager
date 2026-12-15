import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../dashboard/presentation/due_row_status.dart' show promisedLabel;

/// The loan's open promise (Stitch P2): an amber "Promised · 16 Dec" pill
/// (handshake icon), "Promised ₹3,500 for 16 Dec", the reason, who recorded
/// it, collected so far against the amount, the dues it holds, and a
/// terracotta "Withdraw promise" ghost action when [onWithdraw] is set
/// (owner, or the member who recorded it).
class PromiseCard extends StatelessWidget {
  const PromiseCard({
    required this.promise,
    required this.collected,
    required this.held,
    this.onWithdraw,
    super.key,
  });

  final Promise promise;

  /// Net cash collected in the promise's window so far.
  final Money collected;

  /// Dues shown as Promised instead of overdue / due today.
  final Money held;
  final VoidCallback? onWithdraw;

  @override
  Widget build(BuildContext context) {
    final p = promise;
    final amount = p.amount ?? Money.zero;
    final on = p.promisedOn ?? p.recordedOnDate;
    final shown = collected > amount ? amount : collected;
    final share = amount.isPositive ? shown.paise / amount.paise : 0.0;
    return AppCard(
      key: const ValueKey<String>('promise_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: StatusPill(
              label: promisedLabel(p.promisedOn),
              kind: StatusKind.upcoming,
              icon: Icons.handshake_outlined,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Promised ${formatInr(amount)} for ${formatCivilDateDayMonth(on)}',
            key: const ValueKey<String>('promise_card_title'),
            style: AppTextStyles.titleMdTabular,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            promiseReasonText(p.reasonCode, p.reasonText),
            key: const ValueKey<String>('promise_card_reason'),
            style: AppTextStyles.bodyMd,
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            'Recorded by ${p.recordedByName} · '
            '${formatCivilDateDayMonth(p.recordedOnDate)}',
            style: AppTextStyles.bodySmTabular,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Collected ${formatInr(collected)} of ${formatInr(amount)}',
            key: const ValueKey<String>('promise_card_collected'),
            style: AppTextStyles.labelLgTabular,
          ),
          const SizedBox(height: AppSpacing.xs),
          Semantics(
            label:
                'Collected ${formatInr(collected)} of ${formatInr(amount)} '
                'promised',
            child: ClipRRect(
              borderRadius: AppRadii.fullAll,
              child: LinearProgressIndicator(
                value: share,
                minHeight: AppSizes.progressBarHeight,
                backgroundColor: AppColors.track,
                color: AppColors.collected,
              ),
            ),
          ),
          if (held.isPositive) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${formatInr(held)} of the dues shown as Promised',
              style: AppTextStyles.bodySmTabular,
            ),
          ],
          if (onWithdraw != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey<String>('promise_withdraw'),
                style: TextButton.styleFrom(foregroundColor: AppColors.overdue),
                onPressed: onWithdraw,
                icon: const Icon(Icons.event_busy_outlined),
                label: const Text('Withdraw promise'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
