import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/enums.dart';
import '../../../company/application/company_providers.dart';
import '../../application/dashboard_filters.dart';
import '../../application/portfolio_providers.dart';
import '../../application/promise_dashboard_providers.dart';
import '../widgets/business_overview_section.dart';
import '../widgets/due_today_list.dart';
import '../widgets/excess_review_card.dart';
import '../widgets/promises_card.dart';
import '../widgets/today_kpi_strip.dart';

/// The Today destination (ia-redesign §7.1): the header (date, New loan
/// for owners), the excess-review row (only with excess), the Today KPI
/// strip (Due today · Collected today · Overdue · Promised today; 2×2 on
/// phones), the Due today list, the month's Promises card and, for owners
/// only, the collapsible Business overview (open beside today, 8 | 4, on
/// expanded windows). Every figure comes from [portfolioProvider] and, for
/// the promise figures,
/// [promiseDashboardStatsProvider] (the offline cache through
/// `lib/domain/ledger/`).
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({
    this.onOpenCalendar,
    this.focusDueToday = 0,
    super.key,
  });

  /// Switches the shell to the Calendar tab ("View calendar").
  final VoidCallback? onOpenCalendar;

  /// When non-zero, the Due Today list is scrolled into view (the daily
  /// digest notification). A new value scrolls again.
  final int focusDueToday;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = ref.watch(portfolioProvider);
    return metrics.when(
      skipLoadingOnReload: true,
      loading: () => const Center(
        key: ValueKey<String>('dashboard_loading'),
        child: CircularProgressIndicator(),
      ),
      error: (Object e, StackTrace _) => const EmptyState(
        key: ValueKey<String>('dashboard_error'),
        icon: Icons.cloud_off_outlined,
        title: "Couldn't load the dashboard",
        message: 'Check your access to this company and try again.',
      ),
      data: (PortfolioMetrics m) => _DashboardBody(
        metrics: m,
        onOpenCalendar: onOpenCalendar,
        focusDueToday: focusDueToday,
      ),
    );
  }
}

class _DashboardBody extends ConsumerStatefulWidget {
  const _DashboardBody({
    required this.metrics,
    this.onOpenCalendar,
    this.focusDueToday = 0,
  });

  final PortfolioMetrics metrics;
  final VoidCallback? onOpenCalendar;
  final int focusDueToday;

  @override
  ConsumerState<_DashboardBody> createState() => _DashboardBodyState();
}

class _DashboardBodyState extends ConsumerState<_DashboardBody> {
  final GlobalKey _dueTodayKey = GlobalKey(debugLabel: 'due_today');

  /// The due list's chip, also set by the Collected today tile.
  final ValueNotifier<DueTodayFilter> _filter = ValueNotifier<DueTodayFilter>(
    DueTodayFilter.all,
  );

  @override
  void initState() {
    super.initState();
    if (widget.focusDueToday != 0) _scrollToDueToday();
  }

  @override
  void didUpdateWidget(_DashboardBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusDueToday != oldWidget.focusDueToday) _scrollToDueToday();
  }

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  void _scrollToDueToday() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _dueTodayKey.currentContext;
      if (!mounted || target == null) return;
      unawaited(
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 300),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.metrics;
    final size = WindowSize.of(context);
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final today = ref.watch(todayProvider);
    void openOverdue() => unawaited(context.push<void>(AppRoutes.overdue));
    void openLoan(String id) =>
        unawaited(context.push<void>(AppRoutes.contract(id)));

    final header = _Header(
      today: today,
      // On expanded windows the rail carries the "New loan" FAB.
      showNewLoan: isOwner && !size.isExpanded,
    );
    // Both roles, each with its own copy; only while there is excess.
    final excess = m.excessToReview.isEmpty
        ? null
        : ExcessReviewCard(items: m.excessToReview, isOwner: isOwner);
    // 2×2 on compact and at large text sizes, 4-up otherwise.
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.15;
    // Both roles. Never blocks Today: null until the promises listener has
    // delivered (and while it is in error).
    final promiseStats = ref.watch(promiseDashboardStatsProvider);
    final strip = TodayKpiStrip(
      metrics: m,
      // The tile reads ₹0 · None while [promiseStats] is null.
      promises: promiseStats,
      columns: size.isCompact || largeText ? 2 : 4,
      onDueToday: () {
        _filter.value = DueTodayFilter.all;
        _scrollToDueToday();
      },
      onCollectedToday: () {
        _filter.value = DueTodayFilter.collected;
        _scrollToDueToday();
      },
      onOverdue: openOverdue,
      onOpenLoan: openLoan,
    );
    final dueList = KeyedSubtree(
      key: _dueTodayKey,
      child: DueTodayList(
        items: m.todayDue.items,
        onViewSchedule: widget.onOpenCalendar,
        filter: _filter,
      ),
    );
    // Owners only (ia-redesign §9): collectors never build it, so none of
    // its chart or Vault providers are attached for them.
    final overview = isOwner
        ? BusinessOverviewSection(metrics: m, onViewOverdue: openOverdue)
        : null;

    const gap = SizedBox(height: AppSpacing.md);
    final todayColumn = <Widget>[
      header,
      if (excess != null) ...<Widget>[excess, gap],
      strip,
      dueList,
      // This month's kept / broken and promised vs collected (both roles),
      // below today's work; Promised today itself is the KPI tile.
      if (promiseStats != null) ...<Widget>[
        gap,
        PromisesCard(stats: promiseStats, onOpenLoan: openLoan),
      ],
    ];
    final stacked = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ...todayColumn,
        if (overview != null) ...<Widget>[gap, overview],
      ],
    );
    final Widget content;
    if (size.isExpanded && overview != null) {
      // 12 columns: today 8, Business overview 4 (open by default). A
      // window too narrow for a usable 4-column side (a landscape phone
      // beside the rail) stacks the overview under today instead.
      content = LayoutBuilder(
        builder: (BuildContext context, BoxConstraints c) {
          final side = (c.maxWidth - AppSpacing.lg) * 4 / 12;
          if (side < AppSizes.dashboardSideMinWidth) return stacked;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 8,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: todayColumn,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(flex: 4, child: overview),
            ],
          );
        },
      );
    } else {
      content = stacked;
    }

    // A Column (not a lazy list) so the Due Today anchor is always laid
    // out for the notification deep link.
    return SingleChildScrollView(
      key: const ValueKey<String>('dashboard'),
      padding: AppInsets.pageBody,
      child: content,
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.today, required this.showNewLoan});

  final CivilDate today;
  final bool showNewLoan;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Semantics(
                header: true,
                child: const Text('Today', style: AppTextStyles.headlineXl),
              ),
              Text(
                '${formatCivilDateWithWeekday(today)} ${today.year}',
                key: const ValueKey<String>('dashboard_date'),
                style: AppTextStyles.bodyMdTabular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          if (showNewLoan)
            FilledButton.icon(
              key: const ValueKey<String>('dashboard_new_loan'),
              onPressed: () =>
                  unawaited(context.push<void>(AppRoutes.newContract())),
              icon: const Icon(Icons.add),
              label: const Text('New loan'),
            ),
        ],
      ),
    );
  }
}
