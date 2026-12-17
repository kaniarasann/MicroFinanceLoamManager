import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/phone/indian_phone.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../contracts/application/loan_label.dart';
import '../../../dashboard/presentation/due_row_status.dart';

/// One loan of the overdue tracker's Promised group (Stitch P2b): borrower,
/// loan and frequency, an amber "Promised · 16 Dec" pill (handshake icon),
/// "Promised ₹3,500 for 16 Dec · Not at home", the original due date and
/// days (they still count from it, B-5) and the overdue money it holds.
/// Not counted as overdue.
class PromisedLoanCard extends StatelessWidget {
  const PromisedLoanCard({required this.loan, required this.onOpen, super.key});

  final PromisedLoan loan;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l = loan;
    final reason = promiseReasonText(l.reasonCode, l.reasonText);
    final amount = l.promise.amount;
    return AppCard(
      key: ValueKey<String>('promised_loan_${l.contractId}'),
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l.borrowerName,
                      style: AppTextStyles.titleMd,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${l.loanName ?? loanLabel(l.loanNo)} · ${frequencyLabel(l.frequency)}',
                      style: AppTextStyles.bodySmTabular,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: StatusPill(
                  label: promisedLabel(l.promisedOn),
                  kind: StatusKind.upcoming,
                  icon: Icons.handshake_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Promised ${amount == null ? '' : '${formatInr(amount)} '}'
            'for ${formatCivilDateDayMonth(l.promisedOn)} · $reason',
            key: ValueKey<String>('promised_line_${l.contractId}'),
            style: AppTextStyles.bodyMdTabular,
          ),
          const SizedBox(height: AppSpacing.md),
          DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.pressed,
              borderRadius: AppRadii.mdAll,
            ),
            child: Padding(
              padding: AppInsets.cardCompact,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.sm,
                children: <Widget>[
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Scheduled ${formatCivilDate(l.oldestDueDate)}'
                        '${l.daysOverdue > 0 ? ' · ${daysLate(l.daysOverdue)}' : ''}',
                        style: AppTextStyles.bodySmTabular,
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        IndianPhone.format(l.borrowerPhoneE164),
                        style: AppTextStyles.bodyMdTabular,
                      ),
                    ],
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        'Promised',
                        style: AppTextStyles.labelMd.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      MoneyText(
                        l.heldOverdue,
                        style: AppTextStyles.headlineSmTabular,
                        color: AppColors.upcoming,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
