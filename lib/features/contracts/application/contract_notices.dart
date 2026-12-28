import '../../../core/money/inr_format.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../payments/data/payment_repository.dart'
    show
        ContractSnapshot,
        OnboardingSync,
        isCancelUnfinished,
        unreversedOnboardingPayments;
import 'contract_providers.dart' show ContractView;
import 'interest_labels.dart' show interestOverdueLabel;
import 'loan_label.dart' show loanLabel;

/// One conditional notice on Loan detail (UX redesign Sprint 4, Task 10).
///
/// Each value replaces one legacy `LedgerBanner` / `RolloverLinkBanner` /
/// promise-card condition of `contract_detail_screen.dart` (functionality
/// inventory § 3: N1–N10, I1–I8). Declared in the IA NoticeStack priority
/// order (`ia-redesign.md` § 7.2), which is the tie-break within a
/// [NoticeSeverity].
///
/// Not notices: the always-on explainers N11 `extension_note` and I9
/// `interest_note` (they move to Overview › "How this loan works"), I7
/// `interest_next_due` (SummaryHeader), N9b "Promise to pay" (overflow),
/// and the I10 / I11 cards.
enum ContractNoticeKind {
  /// N3 `cancel_unfinished_banner`: a cancelled onboarded loan with
  /// unreversed onboarding payments.
  cancelUnfinished,

  /// N7 / I3 `overdue_banner` (promise-adjusted).
  overdue,

  /// N6 `onboarding_incomplete_banner`.
  onboardingIncomplete,

  /// N5 `onboarding_overshoot_banner`.
  onboardingOvershoot,

  /// N9a / I4 the open `PromiseCard`.
  openPromise,

  /// N8 / I5 `excess_banner`.
  excess,

  /// N4 `onboarding_finishing_banner`.
  onboardingFinishing,

  /// N1 / I1 `rolled_over_to`.
  rolledOverTo,

  /// N2 / I1 `rolled_over_from`.
  rolledOverFrom,

  /// N10 / I2 `cancelled_note`.
  cancelled,

  /// I6 `interest_closed_note`.
  interestClosed,

  /// I8 `deferred_note`.
  deferred,
}

/// Notice priority, highest first: the NoticeStack shows the top one
/// inline and the rest under "n more".
enum NoticeSeverity { terminal, risk, promise, review, provenance, info }

/// The legacy banner's colour (its `StatusKind`), so the stack can keep
/// today's tones without this file importing Flutter.
enum NoticeTone { overdue, upcoming, collected, info, neutral }

/// What a notice's button does.
enum NoticeActionType {
  /// Open [NoticeAction.contractId] (rollover links).
  openLinkedLoan,

  /// Owner: `showCancelOnboardedDialog` (queuePending: false).
  finishCancelling,

  /// Owner: `showAddOnboardingPaymentSheet`.
  addMissingOnboardingPayment,

  /// Owner or the promise's recorder: `showWithdrawPromiseDialog`.
  withdrawPromise,
}

/// A notice's single action. [enabled] false renders it disabled (the
/// "Waiting for sync…" state of "Add missing onboarding payment").
final class NoticeAction {
  const NoticeAction({
    required this.type,
    required this.label,
    this.contractId,
    this.promiseId,
    this.enabled = true,
  });

  final NoticeActionType type;
  final String label;

  /// The linked loan ([NoticeActionType.openLinkedLoan]).
  final String? contractId;

  /// The open promise ([NoticeActionType.withdrawPromise]).
  final String? promiseId;
  final bool enabled;
}

/// One entry of the Loan detail NoticeStack. `title` + `body` (joined by a
/// space, or a line break on the promise) is the legacy banner text,
/// verbatim.
final class ContractNotice {
  const ContractNotice({
    required this.kind,
    required this.severity,
    required this.tone,
    required this.title,
    this.body,
    this.action,
  });

  final ContractNoticeKind kind;
  final NoticeSeverity severity;
  final NoticeTone tone;
  final String title;
  final String? body;

  /// Null when the notice is informational only.
  final NoticeAction? action;

  @override
  String toString() => 'ContractNotice(${kind.name}, ${severity.name})';
}

/// The Loan detail notices for [view], highest priority first.
///
/// Pure: every provider-derived input of the legacy screen is a parameter.
/// - [promise]: `contractPromiseViewProvider` (null while it loads).
/// - [uid]: `currentUidProvider` (may withdraw a promise they recorded).
/// - [rolledOverTo] / [rolledOverFrom]: the linked contract docs
///   (`contractDocProvider`), null while loading ("another loan").
/// - [onboardingQueuePending]: `onboardingQueueProvider(...).value?.isPending`.
/// - [transactionsConfirmed]: `contractTransactionsConfirmedProvider`.
/// - [today] is accepted for date-relative copy; the projection in [view]
///   is already computed on it.
List<ContractNotice> contractNoticesFor(
  ContractView view, {
  required Role role,
  required CivilDate today,
  PromiseView? promise,
  String? uid,
  Contract? rolledOverTo,
  Contract? rolledOverFrom,
  bool onboardingQueuePending = false,
  bool transactionsConfirmed = false,
}) {
  final c = view.contract;
  final isOwner = role == Role.owner;
  final cancelled = c.status == ContractStatus.cancelled;
  final ip = view.interest;
  final notices = <ContractNotice>[
    ..._links(c, rolledOverTo: rolledOverTo, rolledOverFrom: rolledOverFrom),
    if (cancelled) _cancelledNote(c),
    if (!cancelled) ...?_promise(promise, isOwner: isOwner, uid: uid),
    if (!cancelled && view.projection.hasExcess) _excess(view.projection),
  ];
  if (c.isInterest && ip != null) {
    if (!cancelled) {
      final hold = promise != null && promise.isHolding ? promise : null;
      if (hold?.hasEffectiveOverdue ?? ip.hasOverdue) {
        notices.add(
          _notice(
            ContractNoticeKind.overdue,
            hold == null
                ? interestOverdueLabel(ip)
                : _heldInterestOverdueLabel(view.projection, hold),
          ),
        );
      }
      final closedOn = ip.closedOn;
      if (closedOn != null) {
        notices.add(
          _notice(
            ContractNoticeKind.interestClosed,
            'Loan closed on ${formatCivilDate(closedOn)}.',
          ),
        );
      }
      if (ip.deferredOutstanding.isPositive) {
        notices.add(
          _notice(
            ContractNoticeKind.deferred,
            '${formatInr(ip.deferredOutstanding)} interest deferred to '
            'closing.',
            body: 'It is collected with the final payoff.',
          ),
        );
      }
    }
  } else {
    notices.addAll(
      _onboarding(
        view,
        isOwner: isOwner,
        queuePending: onboardingQueuePending,
        confirmed: transactionsConfirmed,
      ),
    );
    if (!cancelled) {
      final p = view.projection;
      final amount = promise?.effectiveOverdue ?? p.overdueAmount;
      if (amount.isPositive) {
        final n = effectiveOverdueCount(p, promise);
        notices.add(
          _notice(
            ContractNoticeKind.overdue,
            '$n overdue '
            '${n == 1 ? 'installment' : 'installments'} · '
            '${formatInr(amount)} · '
            '${effectiveMaxDaysOverdue(p, promise)}d late',
          ),
        );
      }
    }
  }
  // Each kind appears at most once, so (severity, IA order) is a total,
  // stable order.
  return notices..sort((ContractNotice a, ContractNotice b) {
    final s = a.severity.index.compareTo(b.severity.index);
    return s != 0 ? s : a.kind.index.compareTo(b.kind.index);
  });
}

/// Severity and tone per kind (IA § 7.2 order; legacy banner colours).
const Map<ContractNoticeKind, (NoticeSeverity, NoticeTone)>
_meta = <ContractNoticeKind, (NoticeSeverity, NoticeTone)>{
  ContractNoticeKind.cancelUnfinished: (
    NoticeSeverity.terminal,
    NoticeTone.overdue,
  ),
  ContractNoticeKind.overdue: (NoticeSeverity.risk, NoticeTone.overdue),
  ContractNoticeKind.onboardingIncomplete: (
    NoticeSeverity.risk,
    NoticeTone.upcoming,
  ),
  ContractNoticeKind.onboardingOvershoot: (
    NoticeSeverity.risk,
    NoticeTone.overdue,
  ),
  ContractNoticeKind.openPromise: (NoticeSeverity.promise, NoticeTone.upcoming),
  ContractNoticeKind.excess: (NoticeSeverity.review, NoticeTone.upcoming),
  ContractNoticeKind.onboardingFinishing: (
    NoticeSeverity.provenance,
    NoticeTone.info,
  ),
  ContractNoticeKind.rolledOverTo: (NoticeSeverity.provenance, NoticeTone.info),
  ContractNoticeKind.rolledOverFrom: (
    NoticeSeverity.provenance,
    NoticeTone.info,
  ),
  ContractNoticeKind.cancelled: (NoticeSeverity.info, NoticeTone.neutral),
  ContractNoticeKind.interestClosed: (
    NoticeSeverity.info,
    NoticeTone.collected,
  ),
  ContractNoticeKind.deferred: (NoticeSeverity.info, NoticeTone.info),
};

/// Severity of [kind] in the NoticeStack.
NoticeSeverity noticeSeverityOf(ContractNoticeKind kind) => _meta[kind]!.$1;

ContractNotice _notice(
  ContractNoticeKind kind,
  String title, {
  String? body,
  NoticeAction? action,
}) => ContractNotice(
  kind: kind,
  severity: _meta[kind]!.$1,
  tone: _meta[kind]!.$2,
  title: title,
  body: body,
  action: action,
);

/// N1 / N2 / I1: "Rolled over → Loan #M", "Rolled over from Loan #K".
List<ContractNotice> _links(
  Contract c, {
  required Contract? rolledOverTo,
  required Contract? rolledOverFrom,
}) {
  ContractNotice link(ContractNoticeKind kind, String id, Contract? linked) {
    final loan = linked == null ? 'another loan' : loanLabel(linked.loanNo);
    return _notice(
      kind,
      kind == ContractNoticeKind.rolledOverTo
          ? 'Rolled over → $loan'
          : 'Rolled over from $loan',
      action: NoticeAction(
        type: NoticeActionType.openLinkedLoan,
        label: kind == ContractNoticeKind.rolledOverTo
            ? 'View rolled-over loan'
            : 'View previous loan',
        contractId: id,
      ),
    );
  }

  final to = c.rolledOverToContractId;
  final from = c.rolledOverFromContractId;
  return <ContractNotice>[
    if (to != null) link(ContractNoticeKind.rolledOverTo, to, rolledOverTo),
    if (from != null)
      link(ContractNoticeKind.rolledOverFrom, from, rolledOverFrom),
  ];
}

/// N10 / I2.
ContractNotice _cancelledNote(Contract c) {
  final name = c.cancelledByName;
  final reason = c.cancelledReason;
  return _notice(
    ContractNoticeKind.cancelled,
    'This loan is cancelled'
    '${name == null ? '' : ' by $name'}'
    '${reason == null ? '' : ': $reason'}.',
    body:
        'Nothing is due or collected on it, and it is left out of the '
        'dashboard.',
  );
}

/// N9a / I4: the open promise (card lines, verbatim), with "Withdraw
/// promise" for an owner or the member who recorded it. Null when no
/// promise is open (N9b "Promise to pay" moves to the overflow).
List<ContractNotice>? _promise(
  PromiseView? pv, {
  required bool isOwner,
  required String? uid,
}) {
  final open = pv?.open;
  if (pv == null || open == null) return null;
  final amount = open.amount ?? Money.zero;
  final on = open.promisedOn ?? open.recordedOnDate;
  final collected = pv.collectedAgainst[open.id] ?? Money.zero;
  final canWithdraw = isOwner || (uid != null && uid == open.recordedBy);
  return <ContractNotice>[
    _notice(
      ContractNoticeKind.openPromise,
      'Promised ${formatInr(amount)} for ${formatCivilDateDayMonth(on)}',
      body:
          '${promiseReasonText(open.reasonCode, open.reasonText)}\n'
          'Recorded by ${open.recordedByName} · '
          '${formatCivilDateDayMonth(open.recordedOnDate)}\n'
          'Collected ${formatInr(collected)} of ${formatInr(amount)}',
      action: canWithdraw
          ? NoticeAction(
              type: NoticeActionType.withdrawPromise,
              label: 'Withdraw promise',
              promiseId: open.id,
            )
          : null,
    ),
  ];
}

/// N8 / I5.
ContractNotice _excess(ContractProjection p) => _notice(
  ContractNoticeKind.excess,
  'Excess collected ${formatInr(p.excess)}.',
  body: 'Review and reverse the duplicate payment.',
);

/// N3–N6 (upfront only; the interest body never showed them).
List<ContractNotice> _onboarding(
  ContractView view, {
  required bool isOwner,
  required bool queuePending,
  required bool confirmed,
}) {
  final c = view.contract;
  final snap = ContractSnapshot(
    contract: c,
    installments: view.installments.values.toList(),
    transactions: view.transactions,
    events: view.events,
  );
  if (c.status == ContractStatus.cancelled) {
    if (!isCancelUnfinished(snap)) return const <ContractNotice>[];
    final left = unreversedOnboardingPayments(snap).length;
    return <ContractNotice>[
      _notice(
        ContractNoticeKind.cancelUnfinished,
        'Cancel not finished: $left onboarding '
        '${left == 1 ? 'payment is' : 'payments are'} not reversed yet.',
        action: isOwner
            ? const NoticeAction(
                type: NoticeActionType.finishCancelling,
                label: 'Finish cancelling',
              )
            : null,
      ),
    ];
  }
  final sync = OnboardingSync.of(snap);
  if (sync == null) return const <ContractNotice>[];
  if (queuePending && sync.isIncomplete && c.isActive) {
    return <ContractNotice>[
      _notice(
        ContractNoticeKind.onboardingFinishing,
        'Finishing onboarding sync… ${sync.synced} of '
        '${sync.expected} payments.',
        body:
            "This completes automatically on an owner's phone when it is "
            'online.',
      ),
    ];
  }
  if (sync.isOvershoot) {
    final over = sync.overshoot;
    final extra = sync.synced - sync.expected;
    final by = over.isPositive
        ? formatInr(over)
        : '$extra ${extra == 1 ? 'payment' : 'payments'}';
    return <ContractNotice>[
      _notice(
        ContractNoticeKind.onboardingOvershoot,
        'Onboarding payments exceed what was onboarded by $by.',
        body: 'Review and reverse the duplicate.',
      ),
    ];
  }
  if (!sync.isIncomplete) return const <ContractNotice>[];
  final missing = sync.missing;
  final canRepair =
      isOwner && c.isActive && sync.repairCap(snap.outstanding).isPositive;
  return <ContractNotice>[
    _notice(
      ContractNoticeKind.onboardingIncomplete,
      'Onboarding incomplete: ${sync.synced} of ${sync.expected} '
      'payments synced'
      '${missing.isPositive ? ' · ${formatInr(missing)} missing' : ''}.',
      body:
          'Payments still queued on the phone that onboarded this loan '
          'will appear when it syncs. Check that phone first.',
      action: canRepair
          ? NoticeAction(
              type: NoticeActionType.addMissingOnboardingPayment,
              label: confirmed
                  ? 'Add missing onboarding payment'
                  : 'Waiting for sync…',
              enabled: confirmed,
            )
          : null,
    ),
  ];
}

/// I3 while an open promise holds part of it: "₹1,200 overdue · 1 period ·
/// 12d late" (copy of the screen's `_heldInterestOverdueLabel`).
String _heldInterestOverdueLabel(ContractProjection p, PromiseView hold) {
  final n = effectiveOverdueCount(p, hold);
  return '${formatInr(hold.effectiveOverdue)} overdue · '
      '$n ${n == 1 ? 'period' : 'periods'} · '
      '${effectiveMaxDaysOverdue(p, hold)}d late';
}
