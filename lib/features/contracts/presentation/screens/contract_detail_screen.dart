import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/money/money.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/action_bar.dart';
import '../../../../core/widgets/detail_section.dart';
import '../../../../core/widgets/detail_tabs.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/attachments/attachment_rules.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../attachments/application/attachment_providers.dart';
import '../../../attachments/presentation/attachment_flows.dart';
import '../../../attachments/presentation/widgets/attachment_strip.dart';
import '../../../attachments/presentation/widgets/payment_attachments_sheet.dart';
import '../../../company/application/company_providers.dart';
import '../../../payments/application/payment_providers.dart';
import '../../../payments/data/payment_repository.dart';
import '../../../payments/presentation/widgets/cancel_loan_dialog.dart';
import '../../../payments/presentation/widgets/cancel_onboarded_dialog.dart';
import '../../../payments/presentation/widgets/payment_ledger_list.dart';
import '../../../payments/presentation/widgets/reverse_opening_dialog.dart';
import '../../../payments/presentation/widgets/reverse_payment_dialog.dart';
import '../../../promises/application/promise_providers.dart';
import '../../../promises/presentation/widgets/promise_sheet.dart';
import '../../../timeline/presentation/widgets/loan_timeline_view.dart';
import '../../application/contract_providers.dart';
import '../../application/interest_labels.dart';
import '../../application/loan_label.dart';
import '../../application/onboarding_resumer.dart';
import '../widgets/contract_notice_stack.dart';
import '../widgets/installment_row_card.dart';
import '../widgets/interest_events_card.dart';
import '../widgets/interest_owner_action_sheet.dart';
import '../widgets/interest_period_card.dart';
import '../widgets/interest_rate_change_sheet.dart';
import '../widgets/interest_rate_history_card.dart';
import '../widgets/interest_summary_tiles.dart';
import '../widgets/ledger_banner.dart';
import '../widgets/loan_key_terms.dart';
import '../widgets/loan_summary_header.dart';
import '../widgets/rename_loan_dialog.dart';
import '../widgets/reschedule_sheet.dart';
import '../widgets/undo_interest_event_dialog.dart';

/// `/contracts/{id}` (Stitch v2 "Loan detail", IA § 7.2), for upfront and
/// interest loans alike: a [LoanSummaryHeader], one [ContractNoticeStack],
/// a [PrimaryActionBar] (Record payment + the gated overflow) and
/// [DetailTabs] (Overview · Schedule · History · Files). Expanded windows
/// keep the loan timeline as a right pane. Owners and collectors.
class ContractDetailScreen extends ConsumerStatefulWidget {
  const ContractDetailScreen({required this.contractId, super.key});

  final String contractId;

  @override
  ConsumerState<ContractDetailScreen> createState() =>
      _ContractDetailScreenState();
}

/// The tab indexes of [DetailTabs].
abstract final class _Tab {
  static const int overview = 0;
  static const int schedule = 1;
  static const int history = 2;
}

class _ContractDetailScreenState extends ConsumerState<ContractDetailScreen> {
  TimelineFilter _filter = TimelineFilter.all;

  /// Expanded windows: the loan timeline in the right pane.
  bool _timelineOpen = false;

  /// The selected tab, and a counter that rebuilds [DetailTabs] when an
  /// overflow action jumps to a tab.
  int _tab = _Tab.overview;
  int _tabJump = 0;

  void _pay() =>
      unawaited(context.push<void>(AppRoutes.recordPayment(widget.contractId)));

  void _openTab(int tab, {TimelineFilter? filter}) => setState(() {
    _tab = tab;
    _tabJump++;
    if (filter != null) _filter = filter;
  });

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
    if (view == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Loan')),
        body: SafeArea(
          top: false,
          child: async.hasError
              ? const EmptyState(
                  title: "Couldn't load this loan",
                  message: 'Check your connection and try again.',
                  icon: Icons.error_outline,
                )
              : async.isLoading
              ? const Center(child: CircularProgressIndicator())
              : const EmptyState(
                  title: 'Loan not found',
                  message:
                      'It may have been removed or you no longer have access.',
                  icon: Icons.search_off,
                ),
        ),
      );
    }
    final actions = _overflow(view);
    final bar = _showBar(view)
        ? PrimaryActionBar(
            key: const ValueKey<String>('loan_action_bar'),
            primary: BarAction(
              key: const ValueKey<String>('record_repayment'),
              icon: Icons.payments_outlined,
              label: 'Record payment',
              onPressed: _pay,
            ),
            secondary: actions,
            overflowKey: const ValueKey<String>('action_bar_overflow'),
            overflowTooltip: 'Loan options',
            fillWidth: !WindowSize.of(context).isExpanded,
          )
        // No Record payment (closed, cancelled or settled): the same ⋮
        // stays, inline under the notices, with the same items and gates.
        : actions.isEmpty
        ? null
        : PrimaryActionBar.overflowOnly(
            key: const ValueKey<String>('loan_overflow_bar'),
            secondary: actions,
            overflowKey: const ValueKey<String>('action_bar_overflow'),
            overflowTooltip: 'Loan options',
          );
    final sticky = bar != null && bar.primary != null;
    final expanded = WindowSize.of(context).isExpanded;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${loanLabel(view.contract.loanNo)} · ${view.contract.borrowerName}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          IconButton(
            key: const ValueKey<String>('open_timeline'),
            tooltip: _timelineOpen ? 'Close timeline' : 'Timeline',
            isSelected: _timelineOpen,
            icon: const Icon(Icons.timeline),
            onPressed: _toggleTimeline,
          ),
        ],
      ),
      body: SafeArea(top: false, child: _body(view, bar: bar)),
      bottomNavigationBar: !sticky || expanded
          ? null
          : DecoratedBox(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(padding: AppInsets.cardCompact, child: bar),
              ),
            ),
    );
  }

  /// Record payment is offered where the old footer was: an active loan
  /// that is not settled (upfront) / not closed (interest).
  static bool _showBar(ContractView view) {
    final ip = view.interest;
    if (view.contract.isInterest && ip != null) {
      return view.contract.isActive && !ip.isClosed;
    }
    return view.contract.isActive && !view.projection.isSettled;
  }

  /// The loan's secondary actions, each with exactly its legacy gate.
  List<BarAction> _overflow(ContractView view) {
    final c = view.contract;
    final p = view.projection;
    final ip = view.interest;
    final interest = c.isInterest && ip != null;
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final cancelled = c.status == ContractStatus.cancelled;
    final promise = ref.watch(contractPromiseViewProvider(c.id));
    // N9b: no open promise, an active loan, something overdue or due today.
    final canPromise =
        promise != null &&
        !cancelled &&
        promise.open == null &&
        c.isActive &&
        promisableAmount(p).isPositive;
    // LO-17: the rows' Reschedule (active, an overdue installment doc).
    final canReschedule =
        !interest &&
        c.isActive &&
        p.rows.any(
          (ProjectedRow r) =>
              r.status == RowStatus.overdue && r.installmentId != null,
        );
    // LO-27: Record payment's Rollover entry points (owner, active, upfront).
    final canRollover = isOwner && c.isActive && !interest;
    final canReverse = isOwner && canReverseIn(c.status);
    final reversed = <String>{
      for (final t in view.transactions)
        if (t.type == TxType.reversal && t.reversesTxId != null)
          t.reversesTxId!,
    };
    final hasReversible = view.transactions.any(
      (LedgerTransaction t) =>
          (t.type == TxType.payment || t.type == TxType.waiver) &&
          !reversed.contains(t.id),
    );
    final interestActive = interest && c.isActive && !ip.isClosed;
    final actionable = interestActive && isOwner
        ? <InterestPeriod>[
            for (final period in ip.periods)
              if (period.status == InterestPeriodStatus.overdue &&
                  period.unpaidInterest.isPositive)
                period,
          ]
        : const <InterestPeriod>[];
    final canReverseOpening =
        isOwner &&
        canReverseIn(c.status) &&
        unreversedOpeningBalance(view.snapshot).isNotEmpty;
    // F2: a cancelled loan whose onboarding payments are not all reversed
    // yet offers "Finish cancelling".
    final finishingCancel = isCancelUnfinished(view.snapshot);
    final canCancel =
        isOwner &&
        c.isOnboarded &&
        (c.status == ContractStatus.active ||
            c.status == ContractStatus.closed ||
            finishingCancel);
    // Task 17b: standard loans get "Cancel loan"; onboarded ones "Cancel
    // onboarded loan" (exactly one of the two).
    final canCancelLoan =
        isOwner && !c.isOnboarded && c.status != ContractStatus.cancelled;
    final canChangeRate = isOwner && interestActive;
    // Active and closed loans only.
    final canRename =
        isOwner &&
        (c.status == ContractStatus.active ||
            c.status == ContractStatus.closed);
    final queuePending =
        ref.watch(onboardingQueueProvider(c.id)).value?.isPending ?? false;
    final attachments =
        ref.watch(attachmentsForContractProvider(c.id)).value ??
        const <Attachment>[];
    final own = <Attachment>[
      for (final a
          in attachmentsByParent(attachments)[c.id] ?? const <Attachment>[])
        if (a.isActive) a,
    ];
    return <BarAction>[
      if (canPromise)
        BarAction(
          key: const ValueKey<String>('promise_to_pay'),
          icon: Icons.handshake_outlined,
          label: 'Promise to pay',
          onPressed: () => unawaited(showPromiseSheet(context, c.id)),
        ),
      if (canReschedule)
        BarAction(
          key: const ValueKey<String>('menu_reschedule'),
          icon: Icons.event_repeat_outlined,
          label: 'Reschedule',
          onPressed: () =>
              _openTab(_Tab.schedule, filter: TimelineFilter.missed),
        ),
      if (actionable.isNotEmpty)
        BarAction(
          key: const ValueKey<String>('menu_interest_actions'),
          icon: Icons.tune,
          label: 'Interest actions',
          onPressed: () => actionable.length == 1
              ? unawaited(
                  showInterestOwnerActionSheet(
                    context,
                    view: view,
                    period: actionable.single,
                  ),
                )
              : _openTab(_Tab.schedule),
        ),
      if (canChangeRate)
        BarAction(
          key: const ValueKey<String>('menu_change_rate'),
          icon: Icons.percent,
          label: 'Change interest rate',
          onPressed: () =>
              unawaited(showInterestRateChangeSheet(context, view: view)),
        ),
      if (canRollover)
        BarAction(
          key: const ValueKey<String>('menu_rollover'),
          icon: Icons.autorenew,
          label: 'Roll over',
          onPressed: () =>
              unawaited(context.push<void>(AppRoutes.rollover(c.id))),
        ),
      if (canReverse && hasReversible)
        BarAction(
          key: const ValueKey<String>('menu_reverse_payment'),
          icon: Icons.undo,
          label: 'Reverse a payment',
          onPressed: () => _openTab(_Tab.history),
        ),
      BarAction(
        key: const ValueKey<String>('menu_add_attachment'),
        icon: Icons.attach_file,
        label: 'Add attachment',
        onPressed: remainingAttachmentSlots(own.length) == 0
            ? null
            : () => unawaited(
                addAttachmentTo(
                  context,
                  ref,
                  parent: AttachmentParent.contract(c),
                  current: own,
                ),
              ),
      ),
      if (canRename)
        BarAction(
          key: const ValueKey<String>('menu_rename_loan'),
          icon: Icons.edit_outlined,
          label: 'Rename loan',
          onPressed: () =>
              unawaited(showRenameLoanDialog(context, contract: c)),
        ),
      if (canReverseOpening)
        BarAction(
          key: const ValueKey<String>('reverse_opening_balance'),
          icon: Icons.history,
          label: 'Reverse opening balance',
          onPressed: () =>
              unawaited(showReverseOpeningDialog(context, view: view)),
        ),
      if (canCancel)
        BarAction(
          key: const ValueKey<String>('cancel_onboarded_loan'),
          icon: Icons.block,
          label: finishingCancel
              ? 'Finish cancelling'
              : 'Cancel onboarded loan',
          destructive: true,
          onPressed: () => unawaited(
            showCancelOnboardedDialog(
              context,
              view: view,
              queuePending: queuePending,
            ),
          ),
        ),
      if (canCancelLoan)
        BarAction(
          key: const ValueKey<String>('cancel_loan'),
          icon: Icons.block,
          label: 'Cancel loan',
          destructive: true,
          onPressed: () => unawaited(showCancelLoanDialog(context, view: view)),
        ),
    ];
  }

  Widget _body(ContractView view, {required PrimaryActionBar? bar}) {
    final ip = view.interest;
    final interest = view.contract.isInterest && ip != null;
    return _layout(
      view,
      bar: bar,
      tabs: <DetailTab>[
        DetailTab(
          label: 'Overview',
          builder: (BuildContext _) =>
              interest ? _interestOverview(view, ip) : _overview(view),
        ),
        DetailTab(
          label: 'Schedule',
          builder: (BuildContext _) =>
              interest ? _interestSchedule(view, ip) : _schedule(view),
        ),
        DetailTab(
          label: 'History',
          builder: (BuildContext _) => _history(view),
        ),
        DetailTab(label: 'Files', builder: (BuildContext _) => _files(view)),
      ],
    );
  }

  /// The shared skeleton: header, notices, action bar (inline on expanded,
  /// sticky on compact / medium) and tabs; the expanded timeline pane.
  Widget _layout(
    ContractView view, {
    required PrimaryActionBar? bar,
    required List<DetailTab> tabs,
  }) {
    final window = WindowSize.of(context);
    final margin = window.margin;
    final expanded = window.isExpanded;
    final children = <Widget>[
      LoanSummaryHeader(view: view),
      ContractNoticeStack(view: view, expanded: expanded),
      // Inline on expanded, and the ⋮-only bar of a loan with no Record
      // payment; otherwise it is the sticky bottom bar.
      if (bar != null && (expanded || bar.primary == null)) ...<Widget>[
        const SizedBox(height: AppSpacing.md),
        Align(alignment: AlignmentDirectional.centerStart, child: bar),
      ],
      const SizedBox(height: AppSpacing.lg),
      KeyedSubtree(
        key: const ValueKey<String>('loan_tabs'),
        child: DetailTabs(
          key: ValueKey<int>(_tabJump),
          initialIndex: _tab,
          onChanged: (int i) => _tab = i,
          tabs: tabs,
        ),
      ),
    ];
    if (!expanded) {
      return ListView(
        key: const ValueKey<String>('contract_timeline_pane'),
        padding: EdgeInsets.fromLTRB(
          margin,
          AppSpacing.md,
          margin,
          AppSpacing.lg,
        ),
        children: children,
      );
    }
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: WindowSize.maxContentWidth),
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
                  _timelineOpen ? AppSpacing.md : margin,
                  AppSpacing.lg,
                ),
                children: children,
              ),
            ),
            if (_timelineOpen) Expanded(child: _timelinePane(margin)),
          ],
        ),
      ),
    );
  }

  static Widget _gapped(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      for (var i = 0; i < children.length; i++) ...<Widget>[
        if (i > 0) const SizedBox(height: AppSpacing.md),
        children[i],
      ],
    ],
  );

  /// "How this loan works" (collapsed): the always-on explainer (N11 / I9).
  /// A cancelled loan has none.
  static Widget _howItWorks(Widget note) => DetailSection(
    key: const ValueKey<String>('how_this_loan_works'),
    title: 'How this loan works',
    child: note,
  );

  Widget _overview(ContractView view) => _gapped(<Widget>[
    LoanKeyTerms(projection: view.projection),
    if (view.contract.status != ContractStatus.cancelled)
      _howItWorks(
        const LedgerBanner(
          key: ValueKey<String>('extension_note'),
          text:
              'Missed or partial amounts are added to the end automatically. '
              'Late payments remove them.',
          kind: StatusKind.info,
          icon: Icons.info_outline,
        ),
      ),
  ]);

  Widget _interestOverview(ContractView view, InterestProjection ip) {
    final c = view.contract;
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final active = c.isActive && !ip.isClosed;
    final canUndo =
        isOwner &&
        (c.status == ContractStatus.active ||
            c.status == ContractStatus.closed);
    return _gapped(<Widget>[
      InterestSummaryTiles(interest: ip),
      LoanKeyTerms(projection: view.projection),
      InterestRateHistoryCard(
        interest: ip,
        onChangeRate: isOwner && active
            ? () => unawaited(showInterestRateChangeSheet(context, view: view))
            : null,
      ),
      if (view.events.isNotEmpty)
        InterestEventsCard(
          events: view.events,
          onUndo: canUndo
              ? (ContractEvent e) => unawaited(
                  showUndoInterestEventDialog(context, view: view, event: e),
                )
              : null,
        ),
      if (c.status != ContractStatus.cancelled)
        _howItWorks(
          const LedgerBanner(
            key: ValueKey<String>('interest_note'),
            text:
                'Interest is charged on the principal at the start of each '
                'period. Payments clear overdue interest first, then the '
                'current period, then principal.',
            kind: StatusKind.info,
            icon: Icons.info_outline,
          ),
        ),
    ]);
  }

  Widget _schedule(ContractView view) {
    final promise = ref.watch(contractPromiseViewProvider(view.contract.id));
    // A cancelled loan collects nothing: no auto-extension rows.
    final cancelled = view.contract.status == ContractStatus.cancelled;
    final rows = <ProjectedRow>[
      for (final r in view.projection.rows)
        if (_filter.matches(r) && !(cancelled && r.isExtension)) r,
    ];
    final cycles = view.projection.rows.where(
      (ProjectedRow r) => r.countsAsCycle,
    );
    final last = cycles.isEmpty ? null : cycles.last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _chips(),
        const SizedBox(height: AppSpacing.md),
        if (rows.isEmpty)
          Padding(
            padding: AppInsets.emptyState,
            child: Text(
              'No ${_filter.label.toLowerCase()} installments.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMd.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        for (final r in rows)
          Padding(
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
                  ? () => unawaited(
                      showRescheduleSheet(context, view: view, row: r),
                    )
                  : null,
            ),
          ),
      ],
    );
  }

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

  /// Interest periods (no installment docs, so no Reschedule).
  Widget _interestSchedule(ContractView view, InterestProjection ip) {
    final c = view.contract;
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final active = c.isActive && !ip.isClosed;
    final promise = ref.watch(contractPromiseViewProvider(c.id));
    // The overlay only when its promise holds money (else the raw figures).
    final hold = promise != null && promise.isHolding ? promise : null;
    final rowByPeriod = <int, ProjectedRow>{
      for (final r in view.projection.rows) r.seq: r,
    };
    final principalPaid = principalPaidByPeriod(ip);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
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
      ],
    );
  }

  /// The timeline link (unless the expanded pane already shows it) and the
  /// payment ledger.
  Widget _history(ContractView view) {
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final paneOpen = WindowSize.of(context).isExpanded && _timelineOpen;
    final attachmentsAsync = ref.watch(
      attachmentsForContractProvider(view.contract.id),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (!paneOpen)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              key: const ValueKey<String>('history_open_timeline'),
              onPressed: _toggleTimeline,
              icon: const Icon(Icons.timeline),
              label: const Text('View loan timeline'),
            ),
          ),
        PaymentLedgerList(
          transactions: view.transactions,
          // Not on rolled-over / cancelled loans (the repository refuses too).
          canReverse: isOwner && canReverseIn(view.contract.status),
          onReverse: (LedgerTransaction tx) =>
              unawaited(showReversePaymentDialog(context, view: view, tx: tx)),
          attachmentsByTx: attachmentsByParent(
            attachmentsAsync.value ?? const <Attachment>[],
          ),
          onAttachments: (LedgerTransaction tx, LedgerTransaction? reversal) =>
              unawaited(
                showPaymentAttachmentsSheet(
                  context,
                  contract: view.contract,
                  payment: tx,
                  reversal: reversal,
                ),
              ),
        ),
      ],
    );
  }

  /// The loan's attachments, with "Add" on the tab itself.
  Widget _files(ContractView view) {
    final attachmentsAsync = ref.watch(
      attachmentsForContractProvider(view.contract.id),
    );
    final byParent = attachmentsByParent(
      attachmentsAsync.value ?? const <Attachment>[],
    );
    return AttachmentStrip(
      key: const ValueKey<String>('contract_attachments'),
      attachments: byParent[view.contract.id] ?? const <Attachment>[],
      parent: AttachmentParent.contract(view.contract),
      loading: attachmentsAsync.isLoading && !attachmentsAsync.hasValue,
    );
  }
}

Money _heldOn(PromiseView? hold, ProjectedRow? row) =>
    hold == null || row == null ? Money.zero : hold.heldOn(row);

bool _fullyHeldOn(PromiseView? hold, ProjectedRow? row) =>
    hold != null && row != null && hold.fullyHolds(row);
