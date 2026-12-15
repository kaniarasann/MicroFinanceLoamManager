import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../../contracts/application/contract_providers.dart';
import 'promise_card.dart';
import 'promise_sheet.dart';
import 'withdraw_promise_dialog.dart';

/// The loan detail's promise slot (Stitch P2), placed right under the
/// overdue banner on both loan kinds.
///
/// - Open promise: the [PromiseCard] (amount, date, reason, recorded by,
///   collected so far), with "Withdraw promise" for an owner or the member
///   who recorded it.
/// - No open promise, an active loan and something overdue or due today:
///   a "Promise to pay" secondary button that opens the promise sheet.
/// - Otherwise (and on a cancelled loan, or while the overlay loads):
///   nothing.
class ContractPromiseSection extends ConsumerWidget {
  const ContractPromiseSection({
    required this.view,
    required this.promise,
    super.key,
  });

  final ContractView view;

  /// The loan's overlay; null while it loads (renders nothing).
  final PromiseView? promise;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pv = promise;
    final c = view.contract;
    if (pv == null || c.status == ContractStatus.cancelled) {
      return const SizedBox.shrink();
    }
    final open = pv.open;
    if (open != null) {
      final isOwner = ref.watch(currentRoleProvider) == Role.owner;
      final uid = ref.watch(currentUidProvider);
      final canWithdraw = isOwner || (uid != null && uid == open.recordedBy);
      return Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: PromiseCard(
          promise: open,
          collected: pv.collectedAgainst[open.id] ?? Money.zero,
          held: pv.held,
          onWithdraw: canWithdraw
              ? () => unawaited(
                  showWithdrawPromiseDialog(
                    context,
                    contract: c,
                    promise: open,
                    outcome: pv.outcomes[open.id] ?? PromiseOutcome.open,
                  ),
                )
              : null,
        ),
      );
    }
    if (!c.isActive || !promisableAmount(view.projection).isPositive) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: OutlinedButton.icon(
        key: const ValueKey<String>('promise_to_pay'),
        onPressed: () => unawaited(showPromiseSheet(context, c.id)),
        icon: const Icon(Icons.handshake_outlined),
        label: const Text('Promise to pay'),
      ),
    );
  }
}
