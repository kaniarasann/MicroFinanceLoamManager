import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../application/dashboard_filters.dart';
import '../../application/pay_all_loans.dart';
import 'due_row_card.dart';

/// "Due today · n" with All / Pending / Collected chips (selected =
/// `primarySubtle`, from the chip theme) and a card per row. Collected rows
/// show a sage "Collected" pill and no Record / Call.
class DueTodayList extends StatefulWidget {
  const DueTodayList({
    required this.items,
    this.onViewSchedule,
    this.filter,
    super.key,
  });

  final List<TodayDueItem> items;

  /// "View calendar" (opens the calendar tab); hidden when null.
  final VoidCallback? onViewSchedule;

  /// The selected chip, when the parent drives it too (the Collected
  /// today tile selects Collected). Owned internally when null.
  final ValueNotifier<DueTodayFilter>? filter;

  @override
  State<DueTodayList> createState() => _DueTodayListState();
}

class _DueTodayListState extends State<DueTodayList> {
  ValueNotifier<DueTodayFilter>? _own;

  ValueNotifier<DueTodayFilter> get _filter =>
      widget.filter ?? (_own ??= ValueNotifier<DueTodayFilter>(
        DueTodayFilter.all,
      ));

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DueTodayFilter>(
      valueListenable: _filter,
      builder: (BuildContext context, DueTodayFilter filter, Widget? _) =>
          _build(filter),
    );
  }

  Widget _build(DueTodayFilter filter) {
    final all = widget.items;
    final pending = all.where((TodayDueItem i) => !i.isPaid).length;
    final shown = filterDueToday(all, filter);
    final payAll = payAllPlacements(all, shown: shown);
    final counts = <DueTodayFilter, int>{
      DueTodayFilter.all: all.length,
      DueTodayFilter.pending: pending,
      DueTodayFilter.collected: all.length - pending,
    };
    const labels = <DueTodayFilter, String>{
      DueTodayFilter.all: 'All',
      DueTodayFilter.pending: 'Pending',
      DueTodayFilter.collected: 'Collected',
    };
    return Column(
      key: const ValueKey<String>('due_today_list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionHeader(
          title: 'Due today · ${all.length}',
          actionLabel: widget.onViewSchedule == null ? null : 'View calendar',
          onAction: widget.onViewSchedule,
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            for (final f in DueTodayFilter.values)
              ChoiceChip(
                key: ValueKey<String>('due_filter_${f.name}'),
                label: Text(
                  '${labels[f]} (${counts[f]})',
                  style: AppTextStyles.labelMdTabular,
                ),
                selected: filter == f,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (bool _) => _filter.value = f,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        if (shown.isEmpty)
          Padding(
            padding: AppInsets.listRow,
            child: Text(
              all.isEmpty
                  ? 'No collections are due today.'
                  : (filter == DueTodayFilter.pending
                        ? 'Everything due today is collected.'
                        : 'Nothing collected yet today.'),
              key: const ValueKey<String>('due_today_empty'),
              style: AppTextStyles.bodyMd.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          )
        else
          for (final item in shown) ...<Widget>[
            DueRowCard(
              item: item,
              showPromise: true,
              payAllCount: payAll[dueRowId(item)] ?? 0,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}
