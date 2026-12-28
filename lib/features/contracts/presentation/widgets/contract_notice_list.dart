import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/money/money.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/notice_stack.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../payments/presentation/widgets/add_onboarding_payment_sheet.dart';
import '../../../payments/presentation/widgets/cancel_onboarded_dialog.dart';
import '../../../promises/presentation/widgets/promise_card.dart';
import '../../../promises/presentation/widgets/withdraw_promise_dialog.dart';
import '../../application/contract_notices.dart';
import '../../application/contract_providers.dart';
import 'ledger_banner.dart';

/// Renders ranked [notices] (from `contractNoticesFor`) as a [NoticeStack]:
/// each notice keeps its legacy banner key ([noticeKeyOf]), colour (its
/// `NoticeTone`), icon and text (title + body); the open promise keeps its
/// [PromiseCard]. Rollover links navigate like the old
/// `RolloverLinkBanner`; Finish cancelling and Add missing onboarding
/// payment open their dialog / sheet.
class ContractNoticeList extends StatelessWidget {
  const ContractNoticeList({
    required this.view,
    required this.notices,
    this.promise,
    this.expanded = false,
    super.key,
  });

  final ContractView view;
  final List<ContractNotice> notices;

  /// The loan's promise overlay (the open promise card needs it).
  final PromiseView? promise;

  /// Start with every notice shown (expanded windows).
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    if (notices.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: NoticeStack(
        key: const ValueKey<String>('contract_notices'),
        initiallyExpanded: expanded,
        semanticsLabel: notices.first.title,
        notices: <Widget>[for (final n in notices) _notice(context, n)],
      ),
    );
  }

  Widget _notice(BuildContext context, ContractNotice n) {
    final pv = promise;
    final open = pv?.open;
    if (n.kind == ContractNoticeKind.openPromise &&
        pv != null &&
        open != null) {
      final c = view.contract;
      return PromiseCard(
        key: ValueKey<String>(noticeKeyOf(n.kind)),
        promise: open,
        collected: pv.collectedAgainst[open.id] ?? Money.zero,
        held: pv.held,
        onWithdraw: n.action == null
            ? null
            : () => unawaited(
                showWithdrawPromiseDialog(
                  context,
                  contract: c,
                  promise: open,
                  outcome: pv.outcomes[open.id] ?? PromiseOutcome.open,
                ),
              ),
      );
    }
    final body = n.body;
    final action = n.action;
    final link = action?.type == NoticeActionType.openLinkedLoan;
    final linkedId = action?.contractId;
    return LedgerBanner(
      key: ValueKey<String>(noticeKeyOf(n.kind)),
      text: body == null ? n.title : '${n.title} $body',
      kind: _kindOf(n.tone),
      icon: _iconOf(n.kind),
      onTap: link && linkedId != null
          ? () => unawaited(context.push<void>(AppRoutes.contract(linkedId)))
          : null,
      tapLabel: link ? action?.label : null,
      actionLabel: link ? null : action?.label,
      actionKey: action == null ? null : _actionKey(action.type),
      actionIcon: action == null ? null : _actionIcon(action),
      onAction: action == null || link || !action.enabled
          ? null
          : () => _run(context, action.type),
    );
  }

  void _run(BuildContext context, NoticeActionType type) {
    switch (type) {
      case NoticeActionType.finishCancelling:
        unawaited(
          showCancelOnboardedDialog(context, view: view, queuePending: false),
        );
      case NoticeActionType.addMissingOnboardingPayment:
        unawaited(showAddOnboardingPaymentSheet(context, view: view));
      case NoticeActionType.openLinkedLoan:
      case NoticeActionType.withdrawPromise:
        // Handled by the banner link and the PromiseCard.
        break;
    }
  }

  static StatusKind _kindOf(NoticeTone tone) => switch (tone) {
    NoticeTone.overdue => StatusKind.overdue,
    NoticeTone.upcoming => StatusKind.upcoming,
    NoticeTone.collected => StatusKind.collected,
    NoticeTone.info => StatusKind.info,
    NoticeTone.neutral => StatusKind.neutral,
  };

  static IconData _iconOf(ContractNoticeKind kind) => switch (kind) {
    ContractNoticeKind.cancelUnfinished => Icons.report_outlined,
    ContractNoticeKind.overdue => Icons.warning_amber_rounded,
    ContractNoticeKind.onboardingIncomplete => Icons.sync_problem_outlined,
    ContractNoticeKind.onboardingOvershoot => Icons.report_outlined,
    ContractNoticeKind.openPromise => Icons.handshake_outlined,
    ContractNoticeKind.excess => Icons.report_outlined,
    ContractNoticeKind.onboardingFinishing => Icons.cloud_sync_outlined,
    ContractNoticeKind.rolledOverTo => Icons.autorenew,
    ContractNoticeKind.rolledOverFrom => Icons.autorenew,
    ContractNoticeKind.cancelled => Icons.block,
    ContractNoticeKind.interestClosed => Icons.check_circle_outline,
    ContractNoticeKind.deferred => Icons.flag_outlined,
  };

  static Key? _actionKey(NoticeActionType type) => switch (type) {
    NoticeActionType.finishCancelling => const ValueKey<String>(
      'finish_cancelling',
    ),
    NoticeActionType.addMissingOnboardingPayment => const ValueKey<String>(
      'add_missing_onboarding_payment',
    ),
    NoticeActionType.openLinkedLoan || NoticeActionType.withdrawPromise => null,
  };

  static IconData _actionIcon(NoticeAction action) => switch (action.type) {
    NoticeActionType.finishCancelling => Icons.undo,
    NoticeActionType.addMissingOnboardingPayment =>
      action.enabled ? Icons.add : Icons.cloud_sync_outlined,
    NoticeActionType.openLinkedLoan => Icons.chevron_right,
    NoticeActionType.withdrawPromise => Icons.undo,
  };
}

/// The legacy banner key of each notice kind (tests look them up).
String noticeKeyOf(ContractNoticeKind kind) => switch (kind) {
  ContractNoticeKind.cancelUnfinished => 'cancel_unfinished_banner',
  ContractNoticeKind.overdue => 'overdue_banner',
  ContractNoticeKind.onboardingIncomplete => 'onboarding_incomplete_banner',
  ContractNoticeKind.onboardingOvershoot => 'onboarding_overshoot_banner',
  ContractNoticeKind.openPromise => 'open_promise_notice',
  ContractNoticeKind.excess => 'excess_banner',
  ContractNoticeKind.onboardingFinishing => 'onboarding_finishing_banner',
  ContractNoticeKind.rolledOverTo => 'rolled_over_to',
  ContractNoticeKind.rolledOverFrom => 'rolled_over_from',
  ContractNoticeKind.cancelled => 'cancelled_note',
  ContractNoticeKind.interestClosed => 'interest_closed_note',
  ContractNoticeKind.deferred => 'deferred_note',
};
