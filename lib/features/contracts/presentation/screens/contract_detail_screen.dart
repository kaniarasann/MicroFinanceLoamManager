import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../attachments/application/attachment_providers.dart';
import '../../../attachments/presentation/widgets/attachment_strip.dart';
import '../../../attachments/presentation/widgets/payment_attachments_sheet.dart';
import '../../../company/application/company_providers.dart';
import '../../../payments/application/payment_providers.dart';
import '../../../payments/data/payment_repository.dart';
import '../../../payments/presentation/widgets/add_onboarding_payment_sheet.dart';
import '../../../payments/presentation/widgets/cancel_loan_dialog.dart';
import '../../../payments/presentation/widgets/cancel_onboarded_dialog.dart';
import '../../../payments/presentation/widgets/payment_ledger_list.dart';
import '../../../payments/presentation/widgets/reverse_opening_dialog.dart';
import '../../../payments/presentation/widgets/reverse_payment_dialog.dart';
import '../../../promises/application/promise_providers.dart';
import '../../../promises/presentation/widgets/contract_promise_section.dart';
import '../../../rollover/presentation/widgets/rollover_link_banner.dart';
import '../../../timeline/presentation/widgets/loan_timeline_view.dart';
import '../../application/contract_providers.dart';
import '../../application/interest_labels.dart';
import '../../application/loan_label.dart';
import '../../application/onboarding_resumer.dart';
import '../widgets/contract_header_card.dart';
import '../widgets/installment_row_card.dart';
import '../widgets/interest_events_card.dart';
import '../widgets/interest_owner_action_sheet.dart';
import '../widgets/interest_period_card.dart';
import '../widgets/interest_rate_change_sheet.dart';
import '../widgets/interest_rate_history_card.dart';
import '../widgets/interest_summary_tiles.dart';
import '../widgets/undo_interest_event_dialog.dart';
import '../widgets/ledger_banner.dart';
import '../widgets/reschedule_sheet.dart';
import '../widgets/rename_loan_dialog.dart';

/// `/contracts/{id}`: header, banners, the auto-extension note, filter
/// chips and the installment timeline (Stitch "7. Contract Installment
/// Schedule"). Expanded windows show the header left and the timeline
/// right. Owners and collectors.
class ContractDetailScreen extends ConsumerStatefulWidget {
  const ContractDetailScreen({required this.contractId, super.key});

  final String contractId;

  @override
  ConsumerState<ContractDetailScreen> createState() =>
      _ContractDetailScreenState();
}

class _ContractDetailScreenState extends ConsumerState<ContractDetailScreen> {
  TimelineFilter _filter = TimelineFilter.all;

  /// Expanded windows: the loan timeline replaces the right pane.
  bool _timelineOpen = false;

  void _pay() =>
      unawaited(context.push<void>(AppRoutes.recordPayment(widget.contractId)));

  /// C-4: a full-screen route on compact / medium windows, the right pane
  /// (toggled) on expanded ones.
  void _toggleTimeline() {
    if (WindowSize.of(context).isExpanded) {
      setState(() => _timelineOpen = !_timelineOpen);
      return;
    }
    unawaited(
      context.push<void>(AppRoutes.contractTimeline(widget.contractId)),
    );
  }

  /// The loan timeline in the expanded right pane, with a close button.
  Widget _timelinePane(double margin) => Column(
    key: const ValueKey<String>('timeline_pane'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          margin - AppSpacing.sm,
          0,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                header: true,
                child: const Text(
                  'Loan timeline',
                  style: AppTextStyles.headlineSm,
                ),
              ),
            ),
            IconButton(
              key: const ValueKey<String>('close_timeline'),
              tooltip: 'Close timeline',
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _timelineOpen = false),
            ),
          ],
        ),
      ),
      Expanded(
        child: LoanTimelineView(
          contractId: widget.contractId,
          padding: EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            margin,
            AppSpacing.lg,
          ),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(contractViewProvider(widget.contractId));
    final view = async.value;
    final Widget body;
    if (view != null) {
      body = _body(view);
    } else if (async.hasError) {
      body = const EmptyState(
        title: "Couldn't load this loan",
        message: 'Check your connection and try again.',
        icon: Icons.error_outline,
      );
    } else if (async.isLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = const EmptyState(
        title: 'Loan not found',
        message: 'It may have been removed or you no longer have access.',
        icon: Icons.search_off,
      );
    }
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final canReverseOpening =
        view != null &&
        isOwner &&
        canReverseIn(view.contract.status) &&
        unreversedOpeningBalance(view.snapshot).isNotEmpty;
    // F2: a cancelled loan whose onboarding payments are not all reversed
    // yet offers "Finish cancelling".
    final finishingCancel = view != null && isCancelUnfinished(view.snapshot);
    final canCancel =
        view != null &&
        isOwner &&
        view.contract.isOnboarded &&
        (view.contract.status == ContractStatus.active ||
            view.contract.status == ContractStatus.closed ||
            finishingCancel);
    // Task 17b: standard loans get "Cancel loan"; onboarded ones keep
    // "Cancel onboarded loan" above (exactly one of the two is offered).
    // Shown on every non-cancelled standard loan so a blocked one explains
    // why (payments recorded, rolled over).
    final canCancelLoan =
        view != null &&
        isOwner &&
        !view.contract.isOnboarded &&
        view.contract.status != ContractStatus.cancelled;
    final canChangeRate =
        view != null &&
        isOwner &&
        view.contract.isInterest &&
        view.contract.isActive &&
        view.interest != null &&
        !view.interest!.isClosed;
    // Active and closed loans only: a cancelled or rolled-over loan is
    // finished, and its page keeps no options menu.
    final canRename =
        view != null &&
        isOwner &&
        (view.contract.status == ContractStatus.active ||
            view.contract.status == ContractStatus.closed);
    final queuePending =
        ref
            .watch(onboardingQueueProvider(widget.contractId))
            .value
            ?.isPending ??
        false;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          view == null
              ? 'Loan'
              : view.contract.isInterest
              ? 'Interest loan'
              : 'Loan schedule',
        ),
        actions: <Widget>[
          if (view != null)
            IconButton(
              key: const ValueKey<String>('open_timeline'),
              tooltip: _timelineOpen ? 'Close timeline' : 'Timeline',
              isSelected: _timelineOpen,
              icon: const Icon(Icons.timeline),
              onPressed: _toggleTimeline,
            ),
          if (canRename ||
              canReverseOpening ||
              canCancel ||
              canCancelLoan ||
              canChangeRate)
            PopupMenuButton<String>(
              key: const ValueKey<String>('contract_menu'),
              tooltip: 'Loan options',
              icon: const Icon(Icons.more_vert),
              onSelected: (String v) => unawaited(switch (v) {
                'cancel_onboarded' => showCancelOnboardedDialog(
                  context,
                  view: view,
                  queuePending: queuePending,
                ),
                'cancel_loan' => showCancelLoanDialog(context, view: view),
                'rename' => showRenameLoanDialog(
                  context,
                  contract: view.contract,
                ),
                'change_rate' => showInterestRateChangeSheet(
                  context,
                  view: view,
                ),
                _ => showReverseOpeningDialog(context, view: view),
              }),
              itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                if (canRename)
                  const PopupMenuItem<String>(
                    key: ValueKey<String>('menu_rename_loan'),
                    value: 'rename',
                    child: Text('Rename loan'),
                  ),
                if (canChangeRate)
                  const PopupMenuItem<String>(
                    key: ValueKey<String>('menu_change_rate'),
                    value: 'change_rate',
                    child: Text('Change interest rate'),
                  ),
                if (canReverseOpening)
                  const PopupMenuItem<String>(
                    key: ValueKey<String>('reverse_opening_balance'),
                    value: 'reverse_opening',
                    child: Text('Reverse opening balance'),
                  ),
                if (canCancel)
                  PopupMenuItem<String>(
                    key: const ValueKey<String>('cancel_onboarded_loan'),
                    value: 'cancel_onboarded',
                    child: Text(
                      finishingCancel
                          ? 'Finish cancelling'
                          : 'Cancel onboarded loan',
                    ),
                  ),
                if (canCancelLoan)
                  const PopupMenuItem<String>(
                    key: ValueKey<String>('cancel_loan'),
                    value: 'cancel_loan',
                    child: Text('Cancel loan'),
                  ),
              ],
            ),
        ],
      ),
      body: SafeArea(top: false, child: body),
      bottomNavigationBar: view == null ? null : _footer(view),
    );
  }

  Widget _body(ContractView view) {
    final window = WindowSize.of(context);
    final margin = window.margin;
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    // A cancelled loan collects nothing: no overdue / excess banners, no
    // auto-extension note or rows (attempt 6).
    final promise = ref.watch(contractPromiseViewProvider(view.contract.id));
    final cancelled = view.contract.status == ContractStatus.cancelled;
    final summary = <Widget>[
      ContractHeaderCard(projection: view.projection),
      ..._links(view.contract),
      ..._onboardingSync(view, isOwner: isOwner),
      if (!cancelled) ..._banners(view.projection, promise),
      // Task 8 hook: the promise card and its actions grow in here.
      ContractPromiseSection(view: view, promise: promise),
      if (cancelled) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        LedgerBanner(
          key: const ValueKey<String>('cancelled_note'),
          text:
              'This loan is cancelled'
              '${_cancelledBy(view.contract)}. Nothing is due or collected '
              'on it, and it is left out of the dashboard.',
          kind: StatusKind.neutral,
          icon: Icons.block,
        ),
      ] else ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        const LedgerBanner(
          key: ValueKey<String>('extension_note'),
          text:
              'Missed or partial amounts are added to the end automatically. '
              'Late payments remove them.',
          kind: StatusKind.info,
          icon: Icons.info_outline,
        ),
      ],
    ];
    final rows = <ProjectedRow>[
      for (final r in view.projection.rows)
        if (_filter.matches(r) && !(cancelled && r.isExtension)) r,
    ];
    final cycles = view.projection.rows.where(
      (ProjectedRow r) => r.countsAsCycle,
    );
    final last = cycles.isEmpty ? null : cycles.last;
    Widget rowCard(ProjectedRow r) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: InstallmentRowCard(
        key: ValueKey<String>('row_${r.seq}'),
        row: r,
        view: view,
        isLast: identical(r, last),
        held: promise?.heldOn(r) ?? Money.zero,
        promisedOn: promise?.open?.promisedOn,
        onCollect: view.contract.isActive ? _pay : null,
        onReschedule: view.contract.isActive && r.installmentId != null
            ? () => unawaited(showRescheduleSheet(context, view: view, row: r))
            : null,
      ),
    );
    final attachmentsAsync = ref.watch(
      attachmentsForContractProvider(view.contract.id),
    );
    final byParent = attachmentsByParent(
      attachmentsAsync.value ?? const <Attachment>[],
    );
    final chips = _chips();
    final ledger = PaymentLedgerList(
      transactions: view.transactions,
      // Not on rolled-over / cancelled loans (the repository refuses too).
      canReverse: isOwner && canReverseIn(view.contract.status),
      onReverse: (LedgerTransaction tx) =>
          unawaited(showReversePaymentDialog(context, view: view, tx: tx)),
      attachmentsByTx: byParent,
      onAttachments: (LedgerTransaction tx, LedgerTransaction? reversal) =>
          unawaited(
            showPaymentAttachmentsSheet(
              context,
              contract: view.contract,
              payment: tx,
              reversal: reversal,
            ),
          ),
    );
    final attachments = Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: AttachmentStrip(
        key: const ValueKey<String>('contract_attachments'),
        attachments: byParent[view.contract.id] ?? const <Attachment>[],
        parent: AttachmentParent.contract(view.contract),
        loading: attachmentsAsync.isLoading && !attachmentsAsync.hasValue,
      ),
    );
    final ip = view.interest;
    if (view.contract.isInterest && ip != null) {
      return _interestBody(
        view,
        ip,
        isOwner: isOwner,
        ledger: ledger,
        attachments: attachments,
      );
    }
    final empty = Padding(
      padding: AppInsets.emptyState,
      child: Text(
        'No ${_filter.label.toLowerCase()} installments.',
        textAlign: TextAlign.center,
        style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
      ),
    );

    if (window.isExpanded) {
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: WindowSize.maxContentWidth,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 2,
                child: ListView(
                  key: const ValueKey<String>('contract_summary_pane'),
                  padding: EdgeInsets.fromLTRB(
                    margin,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.lg,
                  ),
                  children: <Widget>[...summary, ledger, attachments],
                ),
              ),
              Expanded(
                flex: 3,
                child: _timelineOpen
                    ? _timelinePane(margin)
                    : ListView(
                        key: const ValueKey<String>('contract_timeline_pane'),
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.md,
                          margin,
                          AppSpacing.lg,
                        ),
                        children: <Widget>[
                          chips,
                          const SizedBox(height: AppSpacing.md),
                          if (rows.isEmpty) empty,
                          for (final r in rows) rowCard(r),
                        ],
                      ),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      key: const ValueKey<String>('contract_timeline_pane'),
      padding: EdgeInsets.fromLTRB(
        margin,
        AppSpacing.md,
        margin,
        AppSpacing.lg,
      ),
      children: <Widget>[
        ...summary,
        const SizedBox(height: AppSpacing.lg),
        chips,
        const SizedBox(height: AppSpacing.md),
        if (rows.isEmpty) empty,
        for (final r in rows) rowCard(r),
        ledger,
        attachments,
      ],
    );
  }

  /// " by Ravi: Entered by mistake" when the cancel recorded who and why
  /// (Task 17b); empty on older cancelled docs.
  static String _cancelledBy(Contract c) {
    final name = c.cancelledByName;
    final reason = c.cancelledReason;
    return '${name == null ? '' : ' by $name'}'
        '${reason == null ? '' : ': $reason'}';
  }

  List<Widget> _links(Contract c) {
    final to = c.rolledOverToContractId;
    final from = c.rolledOverFromContractId;
    return <Widget>[
      if (to != null) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        RolloverLinkBanner(linkedContractId: to, forward: true),
      ],
      if (from != null) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        RolloverLinkBanner(linkedContractId: from, forward: false),
      ],
    ];
  }

  /// "Onboarding incomplete: X of Y payments synced" when fewer onboarding
  /// payments are on this device than the onboarding wrote, with the
  /// owner's "Add missing onboarding payment" action.
  List<Widget> _onboardingSync(ContractView view, {required bool isOwner}) {
    final sync = OnboardingSync.of(view.snapshot);
    if (view.contract.status == ContractStatus.cancelled) {
      if (!isCancelUnfinished(view.snapshot)) return const <Widget>[];
      final left = unreversedOnboardingPayments(view.snapshot).length;
      return <Widget>[
        const SizedBox(height: AppSpacing.md),
        LedgerBanner(
          key: const ValueKey<String>('cancel_unfinished_banner'),
          text:
              'Cancel not finished: $left onboarding '
              '${left == 1 ? 'payment is' : 'payments are'} not reversed yet.',
          kind: StatusKind.overdue,
          icon: Icons.report_outlined,
        ),
        if (isOwner) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            key: const ValueKey<String>('finish_cancelling'),
            onPressed: () => unawaited(
              showCancelOnboardedDialog(
                context,
                view: view,
                queuePending: false,
              ),
            ),
            icon: const Icon(Icons.undo),
            label: const Text('Finish cancelling'),
          ),
        ],
      ];
    }
    if (sync == null) return const <Widget>[];
    final queue = ref.watch(onboardingQueueProvider(view.contract.id)).value;
    // F4: only an active loan is "finishing"; a pending list on a closed or
    // rolled-over loan falls back to the incomplete banner (+ repair where
    // valid).
    if (queue != null &&
        queue.isPending &&
        sync.isIncomplete &&
        view.contract.isActive) {
      // The sync list is still being written (an owner device resumes it
      // once batch 1 is on the server): not an error, no repair.
      return <Widget>[
        const SizedBox(height: AppSpacing.md),
        LedgerBanner(
          key: const ValueKey<String>('onboarding_finishing_banner'),
          text:
              'Finishing onboarding sync… ${sync.synced} of '
              '${sync.expected} payments. This completes automatically on '
              "an owner's phone when it is online.",
          kind: StatusKind.info,
          icon: Icons.cloud_sync_outlined,
        ),
      ];
    }
    if (sync.isOvershoot) {
      final over = sync.overshoot;
      final by = over.isPositive
          ? formatInr(over)
          : '${sync.synced - sync.expected} '
                '${sync.synced - sync.expected == 1 ? 'payment' : 'payments'}';
      return <Widget>[
        const SizedBox(height: AppSpacing.md),
        LedgerBanner(
          key: const ValueKey<String>('onboarding_overshoot_banner'),
          text:
              'Onboarding payments exceed what was onboarded by $by. '
              'Review and reverse the duplicate.',
          kind: StatusKind.overdue,
          icon: Icons.report_outlined,
        ),
      ];
    }
    if (!sync.isIncomplete) return const <Widget>[];
    final missing = sync.missing;
    final confirmed =
        ref
            .watch(contractTransactionsConfirmedProvider(view.contract.id))
            .value ??
        false;
    final cap = sync.repairCap(view.snapshot.outstanding);
    return <Widget>[
      const SizedBox(height: AppSpacing.md),
      LedgerBanner(
        key: const ValueKey<String>('onboarding_incomplete_banner'),
        text:
            'Onboarding incomplete: ${sync.synced} of ${sync.expected} '
            'payments synced'
            '${missing.isPositive ? ' · ${formatInr(missing)} missing' : ''}. '
            'Payments still queued on the phone that onboarded this loan '
            'will appear when it syncs. Check that phone first.',
        kind: StatusKind.upcoming,
        icon: Icons.sync_problem_outlined,
      ),
      if (isOwner && view.contract.isActive && cap.isPositive) ...<Widget>[
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          key: const ValueKey<String>('add_missing_onboarding_payment'),
          // Only on a server-confirmed snapshot: a cached view may simply
          // not have the other phone's batches yet.
          onPressed: confirmed
              ? () => unawaited(
                  showAddOnboardingPaymentSheet(context, view: view),
                )
              : null,
          icon: Icon(confirmed ? Icons.add : Icons.cloud_sync_outlined),
          label: Text(
            confirmed ? 'Add missing onboarding payment' : 'Waiting for sync…',
          ),
        ),
      ],
    ];
  }

  /// The overdue banner shows what is still overdue after an open
  /// promise's hold (B-4); without one, the projection's figures.
  List<Widget> _banners(ContractProjection p, PromiseView? promise) {
    final n = effectiveOverdueCount(p, promise);
    final amount = promise?.effectiveOverdue ?? p.overdueAmount;
    final days = effectiveMaxDaysOverdue(p, promise);
    return <Widget>[
      if (amount.isPositive) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        LedgerBanner(
          key: const ValueKey<String>('overdue_banner'),
          text:
              '$n overdue '
              '${n == 1 ? 'installment' : 'installments'} · '
              '${formatInr(amount)} · ${days}d late',
          kind: StatusKind.overdue,
          icon: Icons.warning_amber_rounded,
        ),
      ],
      ..._excessBanner(p),
    ];
  }

  List<Widget> _excessBanner(ContractProjection p) => <Widget>[
    if (p.hasExcess) ...<Widget>[
      const SizedBox(height: AppSpacing.md),
      LedgerBanner(
        key: const ValueKey<String>('excess_banner'),
        text:
            'Excess collected ${formatInr(p.excess)}. Review and reverse '
            'the duplicate payment.',
        kind: StatusKind.upcoming,
        icon: Icons.report_outlined,
      ),
    ],
  ];

  Widget _chips() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: <Widget>[
        for (final f in TimelineFilter.values) ...<Widget>[
          ChoiceChip(
            key: ValueKey<String>('timeline_filter_${f.name}'),
            label: Text(f.label),
            selected: _filter == f,
            onSelected: (bool _) => setState(() => _filter = f),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ],
    ),
  );

  Widget? _footer(ContractView view) {
    final ip = view.interest;
    if (view.contract.isInterest && ip != null) {
      return _interestFooter(view, ip);
    }
    final p = view.projection;
    if (!view.contract.isActive || p.isSettled) return null;
    final immediate = view.immediate;
    final next = p.nextDue;
    final label = immediate.isPositive
        ? 'Immediate action · Collect ${formatInr(immediate)}'
        : next == null
        ? 'Outstanding ${formatInr(p.outstanding)}'
        : 'Next due ${formatInr(next.remaining)} · '
              '${formatCivilDateDayMonth(next.dueDate)}';
    // The amount to collect stays the raw one (payments ignore promises);
    // only the overdue colour follows the hold.
    final overdue =
        ref
            .watch(contractPromiseViewProvider(view.contract.id))
            ?.hasEffectiveOverdue ??
        p.hasOverdue;
    return _footerBar(
      label: label,
      color: immediate.isPositive && overdue
          ? AppColors.overdue
          : AppColors.textPrimary,
    );
  }

  Widget _footerBar({required String label, required Color color}) =>
      DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: AppInsets.cardCompact,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  label,
                  key: const ValueKey<String>('contract_footer_label'),
                  style: AppTextStyles.labelLgTabular.copyWith(color: color),
                  maxLines: 2,
                ),
                const SizedBox(height: AppSpacing.sm),
                FilledButton(
                  key: const ValueKey<String>('record_repayment'),
                  onPressed: _pay,
                  child: const Text('Record repayment'),
                ),
              ],
            ),
          ),
        ),
      );

  /// Interest loan detail (Stitch 11c): header, tiles, banners, next due,
  /// rate history, owner actions, the period timeline, ledger and
  /// attachments. No reschedule (periods have no installment docs).
  Widget _interestBody(
    ContractView view,
    InterestProjection ip, {
    required bool isOwner,
    required Widget ledger,
    required Widget attachments,
  }) {
    final window = WindowSize.of(context);
    final margin = window.margin;
    final c = view.contract;
    final p = view.projection;
    final cancelled = c.status == ContractStatus.cancelled;
    final active = c.isActive && !ip.isClosed;
    final canUndo =
        isOwner &&
        (c.status == ContractStatus.active ||
            c.status == ContractStatus.closed);
    final next = ip.nextDue;
    final promise = ref.watch(contractPromiseViewProvider(c.id));
    // The overlay only when its promise holds money (else the raw figures).
    final hold = promise != null && promise.isHolding ? promise : null;
    final rowByPeriod = <int, ProjectedRow>{for (final r in p.rows) r.seq: r};
    final summary = <Widget>[
      Column(
        key: const ValueKey<String>('interest_header'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(c.borrowerName, style: AppTextStyles.headlineSm),
          Text(
            '${hasLoanName(c) ? '${loanName(c)} · ' : ''}'
            '${loanLabel(c.loanNo)} · Interest per period · '
            '${frequencyLabel(c.frequency)}',
            style: AppTextStyles.bodyMdTabular.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      InterestSummaryTiles(interest: ip),
      ..._links(c),
      if (cancelled) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        LedgerBanner(
          key: const ValueKey<String>('cancelled_note'),
          text:
              'This loan is cancelled'
              '${_cancelledBy(c)}. Nothing is due or collected '
              'on it, and it is left out of the dashboard.',
          kind: StatusKind.neutral,
          icon: Icons.block,
        ),
      ] else ...<Widget>[
        if (hold?.hasEffectiveOverdue ?? ip.hasOverdue) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          LedgerBanner(
            key: const ValueKey<String>('overdue_banner'),
            text: hold == null
                ? interestOverdueLabel(ip)
                : _heldInterestOverdueLabel(p, hold),
            kind: StatusKind.overdue,
            icon: Icons.warning_amber_rounded,
          ),
        ],
        // Task 8 hook: the promise card and its actions grow in here.
        ContractPromiseSection(view: view, promise: promise),
        if (p.hasExcess) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          LedgerBanner(
            key: const ValueKey<String>('excess_banner'),
            text:
                'Excess collected ${formatInr(p.excess)}. Review and reverse '
                'the duplicate payment.',
            kind: StatusKind.upcoming,
            icon: Icons.report_outlined,
          ),
        ],
        if (ip.isClosed) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          LedgerBanner(
            key: const ValueKey<String>('interest_closed_note'),
            text: 'Loan closed on ${formatCivilDate(ip.closedOn!)}.',
            kind: StatusKind.collected,
            icon: Icons.check_circle_outline,
          ),
        ],
        if (active && next != null) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            key: const ValueKey<String>('interest_next_due'),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Next due · ${formatCivilDateWithWeekday(next.date)}',
                    style: AppTextStyles.bodyMdTabular,
                  ),
                ),
                MoneyText(next.amount),
              ],
            ),
          ),
        ],
        if (ip.deferredOutstanding.isPositive) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          LedgerBanner(
            key: const ValueKey<String>('deferred_note'),
            text:
                '${formatInr(ip.deferredOutstanding)} interest deferred to '
                'closing. It is collected with the final payoff.',
            kind: StatusKind.info,
            icon: Icons.flag_outlined,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        const LedgerBanner(
          key: ValueKey<String>('interest_note'),
          text:
              'Interest is charged on the principal at the start of each '
              'period. Payments clear overdue interest first, then the '
              'current period, then principal.',
          kind: StatusKind.info,
          icon: Icons.info_outline,
        ),
      ],
      const SizedBox(height: AppSpacing.md),
      InterestRateHistoryCard(
        interest: ip,
        onChangeRate: isOwner && active
            ? () => unawaited(showInterestRateChangeSheet(context, view: view))
            : null,
      ),
      if (view.events.isNotEmpty) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        InterestEventsCard(
          events: view.events,
          onUndo: canUndo
              ? (ContractEvent e) => unawaited(
                  showUndoInterestEventDialog(context, view: view, event: e),
                )
              : null,
        ),
      ],
    ];
    final principalPaid = principalPaidByPeriod(ip);
    final periods = <Widget>[
      const Text(
        'Periods',
        key: ValueKey<String>('periods_title'),
        style: AppTextStyles.headlineSm,
      ),
      const SizedBox(height: AppSpacing.sm),
      if (ip.periods.isEmpty)
        Padding(
          padding: AppInsets.emptyState,
          child: Text(
            'No periods yet.',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMd.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),
      for (final period in ip.periods)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: InterestPeriodCard(
            key: ValueKey<String>('period_${period.seq}'),
            period: period,
            principalPaid: principalPaid[period.seq] ?? Money.zero,
            held: _heldOn(hold, rowByPeriod[period.seq]),
            fullyHeld: _fullyHeldOn(hold, rowByPeriod[period.seq]),
            promisedOn: hold?.open?.promisedOn,
            onActions:
                isOwner &&
                    active &&
                    period.status == InterestPeriodStatus.overdue &&
                    period.unpaidInterest.isPositive
                ? () => unawaited(
                    showInterestOwnerActionSheet(
                      context,
                      view: view,
                      period: period,
                    ),
                  )
                : null,
          ),
        ),
    ];

    if (window.isExpanded) {
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: WindowSize.maxContentWidth,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 2,
                child: ListView(
                  key: const ValueKey<String>('contract_summary_pane'),
                  padding: EdgeInsets.fromLTRB(
                    margin,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.lg,
                  ),
                  children: <Widget>[...summary, ledger, attachments],
                ),
              ),
              Expanded(
                flex: 3,
                child: _timelineOpen
                    ? _timelinePane(margin)
                    : ListView(
                        key: const ValueKey<String>('contract_timeline_pane'),
                        padding: EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.md,
                          margin,
                          AppSpacing.lg,
                        ),
                        children: periods,
                      ),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      key: const ValueKey<String>('contract_timeline_pane'),
      padding: EdgeInsets.fromLTRB(
        margin,
        AppSpacing.md,
        margin,
        AppSpacing.lg,
      ),
      children: <Widget>[
        ...summary,
        const SizedBox(height: AppSpacing.lg),
        ...periods,
        ledger,
        attachments,
      ],
    );
  }

  /// Interest loans: overdue, else the next due, else the payoff.
  Widget? _interestFooter(ContractView view, InterestProjection ip) {
    if (!view.contract.isActive || ip.isClosed) return null;
    final next = ip.nextDue;
    final promise = ref.watch(contractPromiseViewProvider(view.contract.id));
    final hold = promise != null && promise.isHolding ? promise : null;
    final isOverdue = hold?.hasEffectiveOverdue ?? ip.hasOverdue;
    final overdue =
        hold?.effectiveOverdue ?? ip.overdueInterest + ip.overduePrincipalParts;
    final days = hold == null
        ? ip.maxDaysOverdue
        : effectiveMaxDaysOverdue(view.projection, hold);
    final label = isOverdue
        ? 'Overdue ${formatInr(overdue)} · ${days}d late'
        : hold != null
        ? 'Promised ${formatInr(hold.held)} · '
              '${formatCivilDateDayMonth(hold.open!.promisedOn ?? hold.open!.recordedOnDate)}'
        : next == null
        ? 'Principal outstanding ${formatInr(ip.principalOutstanding)}'
        : 'Next due ${formatInr(next.amount)} · '
              '${formatCivilDateDayMonth(next.date)}';
    return _footerBar(
      label: label,
      color: isOverdue
          ? AppColors.overdue
          : hold != null
          ? AppColors.upcoming
          : AppColors.textPrimary,
    );
  }
}

/// The interest overdue banner while an open promise holds part of it:
/// "₹1,200 overdue · 1 period · 12d late" (what is still overdue).
String _heldInterestOverdueLabel(ContractProjection p, PromiseView hold) {
  final n = effectiveOverdueCount(p, hold);
  return '${formatInr(hold.effectiveOverdue)} overdue · '
      '$n ${n == 1 ? 'period' : 'periods'} · '
      '${effectiveMaxDaysOverdue(p, hold)}d late';
}

Money _heldOn(PromiseView? hold, ProjectedRow? row) =>
    hold == null || row == null ? Money.zero : hold.heldOn(row);

bool _fullyHeldOn(PromiseView? hold, ProjectedRow? row) =>
    hold != null && row != null && hold.fullyHolds(row);
