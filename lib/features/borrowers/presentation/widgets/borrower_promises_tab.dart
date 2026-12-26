import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../../domain/reports/report_model.dart' show promiseOutcomeLabel;
import '../../../company/application/company_providers.dart';
import '../../../promises/application/promise_providers.dart';
import '../../../promises/presentation/widgets/promise_card.dart';
import '../../../promises/presentation/widgets/withdraw_promise_dialog.dart';

/// The profile's Promises tab: each active loan's open promise (the
/// [PromiseCard], with "Withdraw promise" for an owner or the member who
/// recorded it), then the borrower's earlier promises, newest first, each
/// with its derived outcome (kept, broken, withdrawn). Nothing here is
/// stored: the outcomes come from the promise overlay. Promise to pay is
/// in the profile's ⋮ menu.
class BorrowerPromisesTab extends ConsumerWidget {
  const BorrowerPromisesTab({
    required this.borrowerId,
    required this.summary,
    super.key,
  });

  final String borrowerId;
  final BorrowerSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final views =
        ref.watch(activePromiseViewsProvider).value ??
        const <String, PromiseView>{};
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final uid = ref.watch(currentUidProvider);
    final promisesAsync = ref.watch(companyPromisesProvider);

    final openCards = <Widget>[];
    final openIds = <String>{};
    for (final p in summary.active) {
      final pv = views[p.contract.id];
      final open = pv?.open;
      if (pv == null || open == null) continue;
      openIds.add(open.id);
      final canWithdraw = isOwner || (uid != null && uid == open.recordedBy);
      openCards.add(
        KeyedSubtree(
          key: ValueKey<String>('open_promise_${p.contract.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(loanName(p.contract), style: AppTextStyles.titleMdTabular),
              const SizedBox(height: AppSpacing.xs),
              PromiseCard(
                promise: open,
                collected: pv.collectedAgainst[open.id] ?? Money.zero,
                held: pv.held,
                onWithdraw: canWithdraw
                    ? () => unawaited(
                        showWithdrawPromiseDialog(
                          context,
                          contract: p.contract,
                          promise: open,
                          outcome: pv.outcomes[open.id] ?? PromiseOutcome.open,
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
          ),
        ),
      );
    }

    final past =
        <Promise>[
          for (final p in promisesAsync.value ?? const <Promise>[])
            if (p.borrowerId == borrowerId &&
                !p.isWithdrawal &&
                !openIds.contains(p.id))
              p,
        ]..sort(
          (Promise a, Promise b) =>
              b.recordedOnDate.compareTo(a.recordedOnDate),
        );

    if (openCards.isEmpty && past.isEmpty) {
      return AppCard(
        key: const ValueKey<String>('borrower_promises_empty'),
        child: Text(
          promisesAsync.isLoading && !promisesAsync.hasValue
              ? 'Loading promises…'
              : 'No promises yet.',
          style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
        ),
      );
    }

    return Column(
      key: const ValueKey<String>('borrower_promises_tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ...openCards,
        if (past.isNotEmpty)
          AppCard(
            key: const ValueKey<String>('past_promises'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text('Earlier promises', style: AppTextStyles.titleMd),
                for (var i = 0; i < past.length; i++) ...<Widget>[
                  if (i > 0) const Divider(),
                  _PastPromiseRow(
                    key: ValueKey<String>('past_promise_${past[i].id}'),
                    promise: past[i],
                    loan: summary.contractsById[past[i].contractId],
                    activeView: views[past[i].contractId],
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// One earlier promise: amount and date, the loan, and its outcome pill.
class _PastPromiseRow extends ConsumerWidget {
  const _PastPromiseRow({
    required this.promise,
    required this.loan,
    required this.activeView,
    super.key,
  });

  final Promise promise;
  final Contract? loan;

  /// The overlay when the loan is active; otherwise the loan's own
  /// overlay is watched.
  final PromiseView? activeView;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = promise;
    final view =
        activeView ?? ref.watch(contractPromiseViewProvider(p.contractId));
    final outcome = view?.outcomes[p.id];
    final amount = p.amount ?? Money.zero;
    final on = p.promisedOn ?? p.recordedOnDate;
    final loan = this.loan;
    return Padding(
      padding: AppInsets.listRow,
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(
            '${formatInr(amount)} for ${formatCivilDateDayMonth(on)}',
            style: AppTextStyles.bodyMdTabular,
          ),
          if (loan != null)
            Text(loanName(loan), style: AppTextStyles.bodySmTabular),
          if (outcome != null) _OutcomePill(outcome: outcome),
        ],
      ),
    );
  }
}

class _OutcomePill extends StatelessWidget {
  const _OutcomePill({required this.outcome});

  final PromiseOutcome outcome;

  @override
  Widget build(BuildContext context) => StatusPill(
    label: promiseOutcomeLabel(outcome),
    kind: switch (outcome) {
      PromiseOutcome.kept => StatusKind.collected,
      PromiseOutcome.broken => StatusKind.overdue,
      PromiseOutcome.open => StatusKind.upcoming,
      PromiseOutcome.withdrawn => StatusKind.neutral,
    },
    icon: switch (outcome) {
      PromiseOutcome.kept => Icons.check_circle_outline,
      PromiseOutcome.broken => Icons.error_outline,
      PromiseOutcome.open => Icons.handshake_outlined,
      PromiseOutcome.withdrawn => Icons.event_busy_outlined,
    },
  );
}
