import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../contracts/application/loan_label.dart';
import 'standing_pill.dart';

/// One active contract on the borrower profile (v2 compact): Loan # with
/// the frequency and standing chips (they wrap under the title when
/// narrow), "Disbursed … · n/N cycles", Sanctioned / Paid / Remaining and
/// the cleared bar, then a footer with "Next ₹X · date" and "Record ₹X". An
/// interest loan shows Principal / Outstanding / Interest collected and
/// "Next due 22 Dec ₹147" instead (no cycles: it is open-ended). Tapping
/// opens the contract.
class ActiveContractCard extends StatelessWidget {
  const ActiveContractCard({
    required this.projection,
    required this.onOpen,
    required this.onRecord,
    this.promise,
    super.key,
  });

  final ContractProjection projection;
  final VoidCallback onOpen;
  final VoidCallback onRecord;

  /// The loan's promise overlay (its standing reads Promised while an open
  /// promise covers its dues); null shows the projection's standing.
  final PromiseView? promise;

  @override
  Widget build(BuildContext context) {
    final p = projection;
    final c = p.contract;
    final next = p.nextDue;
    // Interest loans are open-ended: no cycles or cleared %.
    final ip = p.interest;
    final onboarded = onboardedLabel(c);
    final ref = c.isOnboarded ? c.previousRef : null;
    final interestDue = ip?.nextDue;
    final Widget? nextLine = ip == null
        ? (next == null
              ? null
              : Text(
                  'Next ${formatInr(next.remaining)} · '
                  '${formatCivilDateWithWeekday(next.dueDate)}',
                  key: ValueKey<String>('next_due_${c.id}'),
                  style: AppTextStyles.bodyMdTabular,
                  maxLines: 2,
                ))
        : (interestDue == null || ip.isClosed
              ? null
              : Text(
                  'Next due ${formatCivilDateDayMonth(interestDue.date)} '
                  '${formatInr(interestDue.amount)}',
                  key: ValueKey<String>('interest_next_${c.id}'),
                  style: AppTextStyles.bodyMdTabular,
                  maxLines: 2,
                ));
    final record = next == null
        ? null
        : FilledButton(
            key: ValueKey<String>('record_${c.id}'),
            onPressed: onRecord,
            child: Text('Record ${formatInr(next.remaining)}'),
          );
    final cycles = ip == null
        ? ' · ${p.cyclesPaid}/${p.cyclesTotal} cycles'
        : '';
    return AppCard(
      key: ValueKey<String>('contract_card_${c.id}'),
      onTap: onOpen,
      semanticLabel: loanName(c),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Title left, chips right; the chips wrap under it when narrow.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            children: <Widget>[
              Text(loanName(c), style: AppTextStyles.titleMdTabular),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  StatusPill(
                    label: frequencyLabel(c.frequency),
                    kind: StatusKind.info,
                    icon: Icons.repeat,
                  ),
                  StandingPill(
                    standing: contractStanding(p, promise),
                    daysOverdue: effectiveMaxDaysOverdue(p, promise),
                    promisedOn: promise?.open?.promisedOn,
                  ),
                  if (onboarded != null)
                    StatusPill(
                      key: ValueKey<String>('onboarded_${c.id}'),
                      label: onboarded,
                      kind: StatusKind.info,
                      icon: Icons.history,
                    ),
                ],
              ),
            ],
          ),
          if (ref != null && ref.isNotEmpty)
            Text('Ref $ref', style: AppTextStyles.bodySmTabular),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Disbursed ${formatCivilDate(c.disbursedOn)}$cycles',
            key: ValueKey<String>('disbursed_${c.id}'),
            style: AppTextStyles.bodyMdTabular.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (ip != null)
            _interestFigures(ip, c.sanctioned)
          else
            ..._upfrontFigures(p),
          if (nextLine != null || record != null) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            const Divider(),
            const SizedBox(height: AppSpacing.xs),
            // Next due left, Record right; stacks when it does not fit.
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[?nextLine, ?record],
            ),
          ],
        ],
      ),
    );
  }

  /// Upfront loans: Sanctioned / Paid / Remaining and the cleared bar.
  List<Widget> _upfrontFigures(ContractProjection p) {
    final pct = p.clearedBps ~/ 100;
    return <Widget>[
      Row(
        children: <Widget>[
          _Figure(label: 'Sanctioned', value: p.contract.sanctioned),
          _Figure(
            label: 'Paid',
            value: p.totalPaid - p.totalWaived,
            color: AppColors.collected,
          ),
          _Figure(label: 'Remaining', value: p.outstanding),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      Semantics(
        label: '$pct% cleared',
        child: ClipRRect(
          borderRadius: AppRadii.fullAll,
          child: LinearProgressIndicator(
            value: p.clearedBps / 10000,
            minHeight: AppSizes.clearedBarHeight,
            color: AppColors.collected,
            backgroundColor: AppColors.track,
          ),
        ),
      ),
      const SizedBox(height: AppSpacing.xs),
      Text('$pct% cleared', style: AppTextStyles.bodySmTabular),
    ];
  }

  /// Interest loans (open-ended, no cycles): Principal / Outstanding /
  /// Interest collected.
  Widget _interestFigures(InterestProjection ip, Money principal) => Row(
    key: ValueKey<String>('interest_figures_${projection.contract.id}'),
    children: <Widget>[
      _Figure(label: 'Principal', value: principal),
      _Figure(label: 'Outstanding', value: ip.principalOutstanding),
      _Figure(
        label: 'Interest collected',
        value: ip.interestCollected,
        color: AppColors.collected,
      ),
    ],
  );
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, this.color});

  final String label;
  final Money value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: MoneyText(value, color: color),
        ),
      ],
    ),
  );
}
