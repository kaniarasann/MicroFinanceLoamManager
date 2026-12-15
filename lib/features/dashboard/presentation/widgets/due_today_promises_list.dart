import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../contracts/application/loan_label.dart';

/// The content of the "Promises due today" sheet (compact) / dialog
/// (expanded), opened from the dashboard Promises card when more than one
/// promise is due today. One 48dp row per promise: borrower name, loan
/// number, the amount still to collect (tabular) and the reason. A row
/// opens that loan through [onOpen].
class DueTodayPromisesList extends StatelessWidget {
  const DueTodayPromisesList({
    required this.items,
    required this.onOpen,
    super.key,
  });

  final List<DueTodayPromise> items;

  /// Called with the tapped row's contract id.
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey<String>('due_today_promises'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: const Text(
            'Promises due today',
            style: AppTextStyles.headlineSm,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final p in items) _Row(item: p, onOpen: onOpen),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.item, required this.onOpen});

  final DueTodayPromise item;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final p = item;
    final reason = promiseReasonText(p.reasonCode, p.reasonText);
    void open() => onOpen(p.contractId);
    return Semantics(
      container: true,
      button: true,
      onTap: open,
      label:
          '${p.borrowerName}, ${loanLabel(p.loanNo)}, '
          '${formatInr(p.remaining)} to collect, $reason',
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey<String>('due_today_promise_${p.contractId}'),
        onTap: open,
        borderRadius: AppRadii.baseAll,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.handshake_outlined,
                  size: AppSizes.iconSm,
                  color: AppColors.upcoming,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        p.borrowerName,
                        style: AppTextStyles.titleMd,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${loanLabel(p.loanNo)} · $reason',
                        style: AppTextStyles.bodySmTabular,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                MoneyText(p.remaining),
                const SizedBox(width: AppSpacing.xs),
                const Icon(Icons.chevron_right, color: AppColors.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
