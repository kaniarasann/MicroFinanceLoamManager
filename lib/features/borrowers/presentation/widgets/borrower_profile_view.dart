import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/phone/indian_phone.dart';
import '../../../../core/platform/maps_launcher.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/action_bar.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/detail_tabs.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/speed_dial_fab.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/attachments/attachment_rules.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/models.dart';
import '../../../attachments/application/attachment_providers.dart';
import '../../../attachments/presentation/attachment_flows.dart';
import '../../../attachments/presentation/widgets/attachment_strip.dart';
import '../../../company/application/company_providers.dart';
import '../../../payments/application/combined_payment_providers.dart'
    show combinedEligible;
import '../../../payments/presentation/screens/combined_payment_sheet.dart';
import '../../../promises/application/promise_providers.dart';
import '../../../promises/presentation/widgets/promise_sheet.dart';
import '../../application/borrower_providers.dart';
import '../../application/reminder_message.dart';
import '../location_copy.dart';
import 'borrower_details_tab.dart';
import 'borrower_form.dart';
import 'borrower_loans_tab.dart';
import 'borrower_number_picker.dart';
import 'borrower_promises_tab.dart';
import 'reliability_card.dart';
import 'standing_pill.dart';

export 'borrower_details_tab.dart' show otherPhoneLine;

/// Snackbar copy for contact actions.
abstract final class ContactCopy {
  static const String callUnavailable = "Couldn't open the dialer.";
  static const String whatsAppUnavailable = "Couldn't open WhatsApp.";
}

/// Profile copy.
abstract final class ProfileCopy {
  static const String recordPayment = 'Record payment';
  static String recordCombined(int loans) => 'Record payment · $loans loans';
  static const String newLoan = 'New loan';
  static const String onboard = 'Onboard existing loan';
  static const String promise = 'Promise to pay';
  static const String edit = 'Edit details';
  static const String archive = 'Archive borrower';
  static const String directions = 'Directions';
  static const String addAttachment = 'Add attachment';
  static const String call = 'Call';
  static const String whatsApp = 'WhatsApp';
  static const String outstanding = 'Total outstanding';
  static const String activeLoans = 'Active loans';

  /// `+91 98450 12890 · 1 more`.
  static String phones(String primaryE164, int others) {
    final number = IndianPhone.format(primaryE164);
    return others == 0 ? number : '$number · $others more';
  }
}

/// Borrower profile (v2 compact, Stitch `407544ab`; S6 owner feedback),
/// used as a page on phones and as the detail pane of the Borrowers split
/// view on tablets:
///
/// - a header card: the name with round Call and WhatsApp buttons (both
///   roles), the phone line, Total outstanding beside Active loans and the
///   standing pill, and the Reliability row (expands in place);
/// - [DetailTabs]: Loans, Promises, Files, Details;
/// - a sticky [PrimaryActionBar] at the bottom: Record payment (the
///   combined payment with 2+ eligible loans; New loan for an owner with
///   no active loan) and the one ⋮ overflow (Onboard existing loan, Promise
///   to pay, Edit details, Archive, Directions, Add attachment, each with
///   its role gate);
/// - for owners only, an extended "New loan" FAB over the bottom-right.
class BorrowerProfileView extends ConsumerStatefulWidget {
  const BorrowerProfileView({
    required this.borrowerId,
    this.onArchived,
    super.key,
  });

  final String borrowerId;

  /// Called after the borrower was archived (leave the profile).
  final VoidCallback? onArchived;

  @override
  ConsumerState<BorrowerProfileView> createState() =>
      _BorrowerProfileViewState();
}

class _BorrowerProfileViewState extends ConsumerState<BorrowerProfileView> {
  /// The sticky action bar: the speed-dial scrim stops above it.
  final GlobalKey _barKey = GlobalKey(debugLabel: 'borrower_action_bar');

  @override
  Widget build(BuildContext context) {
    final borrowerAsync = ref.watch(borrowerProvider(widget.borrowerId));
    final summaryAsync = ref.watch(borrowerSummaryProvider(widget.borrowerId));
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final window = WindowSize.of(context);
    final margin = window.margin;
    final attachmentsAsync = ref.watch(
      attachmentsForBorrowerProvider(widget.borrowerId),
    );

    final borrower = borrowerAsync.value;
    if (borrower == null) {
      if (borrowerAsync.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }
      return const EmptyState(
        icon: Icons.person_off_outlined,
        title: 'Borrower not found',
        message: 'They may have been archived.',
      );
    }
    final summary = summaryAsync.value;
    final attachments = attachmentsAsync.value ?? const <Attachment>[];
    final primary = summary == null
        ? null
        : _primaryAction(borrower, summary, isOwner);

    final fabActions = _fabActions(borrower, isOwner);
    final content = ListView(
      key: ValueKey<String>('borrower_profile_${borrower.id}'),
      padding: EdgeInsets.fromLTRB(
        margin,
        AppSpacing.md,
        margin,
        // Room for the FAB (its 16dp offset, its height and a gap), so the
        // last card is never hidden under it.
        fabActions.isEmpty
            ? AppSpacing.xl
            : AppSpacing.md + AppSizes.fab + AppSpacing.md,
      ),
      children: <Widget>[
        _Header(
          borrower: borrower,
          summary: summary,
          onCall: () => unawaited(_call(borrower)),
          onWhatsApp: () => unawaited(_whatsApp(borrower, summary)),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (summary == null)
          summaryAsync.hasError
              ? const AppCard(
                  child: Text(
                    "Loan figures can't be loaded right now.",
                    style: AppTextStyles.bodyMd,
                  ),
                )
              : const Padding(
                  padding: AppInsets.cardSpacious,
                  child: Center(child: CircularProgressIndicator()),
                )
        else
          DetailTabs(
            key: const ValueKey<String>('profile_tabs'),
            tabs: <DetailTab>[
              DetailTab(
                label: 'Loans',
                builder: (BuildContext _) => BorrowerLoansTab(summary: summary),
              ),
              DetailTab(
                label: 'Promises',
                builder: (BuildContext _) => BorrowerPromisesTab(
                  borrowerId: borrower.id,
                  summary: summary,
                ),
              ),
              DetailTab(
                label: 'Files',
                builder: (BuildContext _) => AttachmentStrip(
                  key: const ValueKey<String>('borrower_attachments'),
                  attachments: attachments,
                  parent: AttachmentParent.borrower(borrower),
                  loading:
                      attachmentsAsync.isLoading && !attachmentsAsync.hasValue,
                ),
              ),
              DetailTab(
                label: 'Details',
                builder: (BuildContext _) =>
                    BorrowerDetailsTab(borrower: borrower, summary: summary),
              ),
            ],
          ),
      ],
    );

    final secondary = summary == null
        ? const <BarAction>[]
        : _overflow(borrower, summary, isOwner, attachments);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: Stack(
            children: <Widget>[
              Positioned.fill(child: content),
              PositionedDirectional(
                end: margin,
                bottom: AppSpacing.md,
                child: SpeedDialFab(
                  key: const ValueKey<String>('borrower_speed_dial'),
                  scrimClearOf: _barKey,
                  actions: fabActions,
                ),
              ),
            ],
          ),
        ),
        if (primary != null)
          DecoratedBox(
            key: _barKey,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: margin,
                vertical: AppSpacing.sm,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: PrimaryActionBar(
                  key: const ValueKey<String>('borrower_action_bar'),
                  primary: primary,
                  secondary: secondary,
                  overflowKey: const ValueKey<String>('borrower_menu'),
                  overflowTooltip: 'Borrower options',
                  // A wide pane keeps the button its natural width.
                  fillWidth: !window.isExpanded,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ---- Actions -------------------------------------------------------------

  /// Record payment (combined with 2+ eligible loans; asks which loan when
  /// several are active but fewer than 2 can be combined); New loan for an
  /// owner with no active loan; null for a collector with no active loan.
  BarAction? _primaryAction(
    Borrower borrower,
    BorrowerSummary summary,
    bool isOwner,
  ) {
    final active = summary.active;
    final eligible = active
        .where((ContractProjection p) => combinedEligible(p.contract))
        .length;
    if (eligible >= 2) {
      return BarAction(
        key: const ValueKey<String>('combined_payment_button'),
        icon: Icons.payments_outlined,
        label: ProfileCopy.recordCombined(eligible),
        onPressed: () => unawaited(
          showCombinedPaymentSheet(context, borrowerId: borrower.id),
        ),
      );
    }
    if (active.isNotEmpty) {
      return BarAction(
        key: const ValueKey<String>('profile_record_payment'),
        icon: Icons.payments_outlined,
        label: ProfileCopy.recordPayment,
        onPressed: () => unawaited(_recordPayment(active)),
      );
    }
    if (isOwner) {
      return BarAction(
        key: const ValueKey<String>('profile_new_loan'),
        icon: Icons.add,
        label: ProfileCopy.newLoan,
        onPressed: () => _newLoan(borrower),
      );
    }
    return null;
  }

  List<BarAction> _overflow(
    Borrower borrower,
    BorrowerSummary summary,
    bool isOwner,
    List<Attachment> attachments,
  ) {
    final promisable = _promisable(summary);
    final location = borrower.location;
    final active = attachments.where((Attachment a) => a.isActive).toList();
    final full = remainingAttachmentSlots(active.length) == 0;
    return <BarAction>[
      if (isOwner)
        BarAction(
          key: const ValueKey<String>('borrower_existing_loan'),
          icon: Icons.history,
          label: ProfileCopy.onboard,
          onPressed: () => unawaited(
            context.push<void>(
              AppRoutes.onboardContract(borrowerId: borrower.id),
            ),
          ),
        ),
      if (promisable.isNotEmpty)
        BarAction(
          key: const ValueKey<String>('borrower_promise'),
          icon: Icons.handshake_outlined,
          label: ProfileCopy.promise,
          onPressed: () => unawaited(_promise(promisable)),
        ),
      if (isOwner) ...<BarAction>[
        BarAction(
          key: const ValueKey<String>('borrower_edit'),
          icon: Icons.edit_outlined,
          label: ProfileCopy.edit,
          onPressed: () =>
              unawaited(showBorrowerForm(context, existing: borrower)),
        ),
        BarAction(
          key: const ValueKey<String>('borrower_archive'),
          icon: Icons.archive_outlined,
          label: ProfileCopy.archive,
          destructive: true,
          onPressed: () => unawaited(_archive(borrower, summary)),
        ),
      ],
      if (location != null)
        BarAction(
          key: const ValueKey<String>('borrower_directions_menu'),
          icon: Icons.directions_outlined,
          label: ProfileCopy.directions,
          onPressed: () => unawaited(_directions(location)),
        ),
      BarAction(
        key: const ValueKey<String>('borrower_add_attachment'),
        icon: Icons.attach_file,
        label: ProfileCopy.addAttachment,
        onPressed: full
            ? null
            : () => unawaited(
                addAttachmentTo(
                  context,
                  ref,
                  parent: AttachmentParent.borrower(borrower),
                  current: active,
                ),
              ),
      ),
    ];
  }

  /// The FAB holds New loan only (owner): a single extended FAB. Collectors
  /// get none. Call and WhatsApp are icon buttons in the header.
  List<SpeedDialAction> _fabActions(Borrower borrower, bool isOwner) =>
      <SpeedDialAction>[
        if (isOwner)
          SpeedDialAction(
            key: const ValueKey<String>('borrower_new_loan'),
            icon: Icons.add,
            label: ProfileCopy.newLoan,
            onPressed: () => _newLoan(borrower),
          ),
      ];

  /// Active loans that can take a promise: no open promise yet and
  /// something overdue or due today (the loan detail's old gate). Empty
  /// while the promise overlay loads.
  List<ContractProjection> _promisable(BorrowerSummary summary) {
    final views = ref.watch(activePromiseViewsProvider).value;
    if (views == null) return const <ContractProjection>[];
    return <ContractProjection>[
      for (final p in summary.active)
        if (p.contract.isActive &&
            views[p.contract.id] != null &&
            views[p.contract.id]!.open == null &&
            promisableAmount(p).isPositive)
          p,
    ];
  }

  void _newLoan(Borrower borrower) => unawaited(
    context.push<void>(AppRoutes.newContract(borrowerId: borrower.id)),
  );

  Future<void> _recordPayment(List<ContractProjection> active) async {
    final id = active.length == 1
        ? active.single.contract.id
        : await _pickLoan(active, ProfileCopy.recordPayment);
    if (id == null || !mounted) return;
    unawaited(context.push<void>(AppRoutes.recordPayment(id)));
  }

  Future<void> _promise(List<ContractProjection> loans) async {
    final id = loans.length == 1
        ? loans.single.contract.id
        : await _pickLoan(loans, ProfileCopy.promise);
    if (id == null || !mounted) return;
    unawaited(showPromiseSheet(context, id));
  }

  /// "Which loan?" sheet (dialog on wider windows). Pops the contract id.
  Future<String?> _pickLoan(List<ContractProjection> loans, String title) =>
      showAdaptiveSheet<String>(
        context,
        (BuildContext c) => _LoanPicker(loans: loans, title: title),
      );

  Future<void> _call(Borrower borrower) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final launcher = ref.read(contactLauncherProvider);
    final number = await pickBorrowerNumber(
      context,
      primaryE164: borrower.phoneE164,
      others: borrower.otherPhones,
      actionLabel: ProfileCopy.call,
    );
    if (number == null) return;
    if (!await launcher.call(number)) {
      messenger?.showSnackBar(
        const SnackBar(content: Text(ContactCopy.callUnavailable)),
      );
    }
  }

  Future<void> _whatsApp(Borrower borrower, BorrowerSummary? summary) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final text = ReminderMessage.build(
      borrowerName: borrower.name,
      companyName: ref.read(activeCompanyNameProvider) ?? '',
      active: summary?.active ?? const <ContractProjection>[],
      today: ref.read(todayProvider),
    );
    final launcher = ref.read(contactLauncherProvider);
    final number = await pickBorrowerNumber(
      context,
      primaryE164: borrower.phoneE164,
      others: borrower.otherPhones,
      actionLabel: ProfileCopy.whatsApp,
    );
    if (number == null) return;
    if (!await launcher.whatsApp(number, text)) {
      messenger?.showSnackBar(
        const SnackBar(content: Text(ContactCopy.whatsAppUnavailable)),
      );
    }
  }

  Future<void> _directions(BorrowerLocation location) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ok = await ref
        .read(mapsLauncherProvider)
        .directions(location.lat, location.lng);
    if (!ok) {
      messenger?.showSnackBar(
        const SnackBar(content: Text(LocationCopy.mapsUnavailable)),
      );
    }
  }

  Future<void> _archive(Borrower borrower, BorrowerSummary? summary) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if ((summary?.active.length ?? 0) > 0) {
      messenger?.showSnackBar(
        const SnackBar(
          content: Text('Close or roll over active loans before archiving.'),
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text('Archive ${borrower.name}?'),
        content: const Text(
          'They disappear from the borrower list. Their loan history is kept.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey<String>('archive_confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Archive'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final outcome = await ref.read(borrowerActionsProvider).archive(borrower);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(BorrowerCopy.saved(outcome, BorrowerCopy.archived)),
        ),
      );
      widget.onArchived?.call();
    } on Object {
      messenger?.showSnackBar(
        const SnackBar(content: Text("Couldn't archive. Please try again.")),
      );
    }
  }
}

/// The compact header card (Stitch `407544ab`): the name with round Call and
/// WhatsApp buttons, the phone line, Total outstanding beside Active loans
/// (count and standing pill), and the Reliability row below a divider.
class _Header extends StatelessWidget {
  const _Header({
    required this.borrower,
    required this.summary,
    required this.onCall,
    required this.onWhatsApp,
  });

  final Borrower borrower;
  final BorrowerSummary? summary;
  final VoidCallback onCall;
  final VoidCallback onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final stats = summary?.stats;
    final others = borrower.otherPhones?.length ?? 0;
    final overdue = stats?.standing == Standing.overdue;
    final hasPhone = borrower.phoneE164.trim().isNotEmpty;
    final label = AppTextStyles.labelMd.copyWith(
      color: AppColors.textSecondary,
    );
    return AppCard(
      key: const ValueKey<String>('borrower_summary_header'),
      padding: AppCardPadding.none,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: AppInsets.cardCompact,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          borrower.name,
                          style: AppTextStyles.headlineLg,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _RoundAction(
                      buttonKey: const ValueKey<String>('borrower_call'),
                      icon: Icons.call_outlined,
                      label: ProfileCopy.call,
                      onPressed: hasPhone ? onCall : null,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    _RoundAction(
                      buttonKey: const ValueKey<String>('borrower_whatsapp'),
                      icon: Icons.chat_bubble_outline,
                      label: ProfileCopy.whatsApp,
                      onPressed: hasPhone ? onWhatsApp : null,
                    ),
                  ],
                ),
                if (hasPhone)
                  Text(
                    ProfileCopy.phones(borrower.phoneE164, others),
                    key: const ValueKey<String>('borrower_phone_line'),
                    style: AppTextStyles.bodyMdTabular.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                if (summary != null && stats != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Expanded(
                        child: MergeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(ProfileCopy.outstanding, style: label),
                              // Scale a very large amount down, never cut.
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: MoneyText(
                                  summary!.activeExposure,
                                  key: const ValueKey<String>(
                                    'borrower_outstanding',
                                  ),
                                  style: AppTextStyles.currencyDisplay,
                                  color: overdue
                                      ? StatusKind.overdue.foreground
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: MergeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                ProfileCopy.activeLoans,
                                style: label,
                                textAlign: TextAlign.end,
                              ),
                              Wrap(
                                alignment: WrapAlignment.end,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: AppSpacing.sm,
                                runSpacing: AppSpacing.xs,
                                children: <Widget>[
                                  Text(
                                    '${stats.activeCount}',
                                    key: const ValueKey<String>(
                                      'borrower_active_count',
                                    ),
                                    style: AppTextStyles.headlineSmTabular,
                                  ),
                                  if (stats.activeCount > 0)
                                    StandingPill(
                                      standing: stats.standing,
                                      daysOverdue: stats.maxDaysOverdue,
                                      promisedOn: stats.promisedOn,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: AppSizes.borderWidth),
          ReliabilityCard(
            borrowerId: borrower.id,
            borrowerName: borrower.name,
            embedded: true,
          ),
        ],
      ),
    );
  }
}

/// A 48dp round outlined icon button with a tooltip (its semantics label).
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.buttonKey,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  /// Key of the rendered [IconButton].
  final Key? buttonKey;

  @override
  Widget build(BuildContext context) => IconButton.outlined(
    key: buttonKey,
    tooltip: label,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      foregroundColor: AppColors.primary,
      backgroundColor: AppColors.surface,
      side: const BorderSide(color: AppColors.border),
      fixedSize: const Size.square(AppSizes.minTouchTarget),
    ),
    icon: Icon(icon, size: AppSizes.iconMd),
  );
}

/// Lists [loans] (name and outstanding); pops the chosen contract id.
class _LoanPicker extends StatelessWidget {
  const _LoanPicker({required this.loans, required this.title});

  final List<ContractProjection> loans;
  final String title;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey<String>('loan_picker'),
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Text('$title: which loan?', style: AppTextStyles.headlineSm),
      const SizedBox(height: AppSpacing.md),
      for (final p in loans)
        ListTile(
          key: ValueKey<String>('loan_pick_${p.contract.id}'),
          minTileHeight: AppSizes.minTouchTarget,
          contentPadding: EdgeInsets.zero,
          title: Text(loanName(p.contract), style: AppTextStyles.bodyLgTabular),
          trailing: const Icon(
            Icons.chevron_right,
            color: AppColors.textSecondary,
          ),
          onTap: () => Navigator.of(context).pop(p.contract.id),
        ),
      const SizedBox(height: AppSpacing.sm),
      TextButton(
        key: const ValueKey<String>('loan_picker_cancel'),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
    ],
  );
}
