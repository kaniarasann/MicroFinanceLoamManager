import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/models/models.dart';
import '../../../contracts/application/loan_label.dart';

/// A closed, rolled-over or cancelled contract. A rolled-over one links to
/// its successor ("Rolled over → #NN"); a cancelled one shows its reason.
class ClosedContractCard extends StatelessWidget {
  const ClosedContractCard({
    required this.contract,
    required this.onOpen,
    this.successor,
    this.onOpenSuccessor,
    super.key,
  });

  final Contract contract;
  final Contract? successor;
  final VoidCallback onOpen;
  final VoidCallback? onOpenSuccessor;

  @override
  Widget build(BuildContext context) {
    final c = contract;
    final rolled = c.status == ContractStatus.rolledOver;
    final cancelled = c.status == ContractStatus.cancelled;
    final reason = c.cancelledReason;
    final next = successor;
    return AppCard(
      key: ValueKey<String>(
        cancelled ? 'cancelled_card_${c.id}' : 'closed_card_${c.id}',
      ),
      onTap: onOpen,
      semanticLabel: loanLabel(c.loanNo),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  loanLabel(c.loanNo),
                  style: AppTextStyles.titleMdTabular,
                ),
              ),
              StatusPill(
                label: cancelled
                    ? 'Cancelled'
                    : rolled
                    ? 'Rolled over'
                    : 'Closed',
                kind: rolled ? StatusKind.info : StatusKind.neutral,
                icon: cancelled
                    ? Icons.block
                    : rolled
                    ? Icons.autorenew
                    : Icons.check,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            cancelled
                ? 'Sanctioned ${formatInr(c.sanctioned)}'
                : 'Sanctioned ${formatInr(c.sanctioned)} · '
                      'Paid ${formatInr(c.totalPaid)}',
            style: AppTextStyles.bodyMdTabular,
          ),
          Text(
            '${frequencyLabel(c.frequency)} · disbursed '
            '${formatCivilDate(c.disbursedOn)}',
            style: AppTextStyles.bodySmTabular,
          ),
          if (cancelled && reason != null)
            Text(
              'Reason: $reason',
              key: ValueKey<String>('cancelled_reason_${c.id}'),
              style: AppTextStyles.bodySm.copyWith(
                color: AppColors.textSecondary,
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          if (rolled && c.rolledOverToContractId != null)
            TextButton(
              key: ValueKey<String>('rolled_link_${c.id}'),
              onPressed: onOpenSuccessor,
              child: Text(
                next == null
                    ? 'Rolled over → new loan'
                    : 'Rolled over → ${loanNumber(next.loanNo)}',
              ),
            ),
        ],
      ),
    );
  }
}
