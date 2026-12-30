import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../application/timeline_copy.dart';
import '../../application/timeline_providers.dart';
import 'timeline_balance_card.dart';
import 'timeline_entry_tile.dart';
import 'timeline_month_header.dart';

/// A loan's timeline body (C-1, C-2, G-1): the balance chart, then the
/// entries newest first, in one card per month under a month header, on
/// a rail of status dots (the day label leads each day's first row). Tapping a chart marker or an
/// entry selects it (tooltip on the chart, highlight in the list) and
/// scrolls the list to it; "See reversal →" / "See undo →" jump to the
/// linked entry. Used full screen (compact / medium) and in the loan
/// detail's right pane (expanded).
class LoanTimelineView extends ConsumerStatefulWidget {
  const LoanTimelineView({
    required this.contractId,
    this.padding = EdgeInsets.zero,
    super.key,
  });

  final String contractId;
  final EdgeInsets padding;

  @override
  ConsumerState<LoanTimelineView> createState() => _LoanTimelineViewState();
}

class _LoanTimelineViewState extends ConsumerState<LoanTimelineView> {
  final ScrollController _scroll = ScrollController();
  final Map<String, GlobalKey> _keys = <String, GlobalKey>{};
  String? _selected;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  GlobalKey _keyOf(String id) =>
      _keys.putIfAbsent(id, () => GlobalKey(debugLabel: 'timeline_$id'));

  void _select(LoanTimeline timeline, String id) {
    if (timeline.entryById(id) == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text("That record isn't on this loan's timeline yet."),
        ),
      );
      return;
    }
    setState(() => _selected = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _keys[id]?.currentContext;
      if (target == null || !mounted) return;
      unawaited(
        Scrollable.ensureVisible(
          target,
          alignment: 0.2,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(contractTimelineProvider(widget.contractId));
    final timeline = async.value;
    if (timeline != null) return _content(timeline);
    if (async.hasError) {
      return const EmptyState(
        title: "Couldn't load the timeline",
        message: 'Check your connection and try again.',
        icon: Icons.error_outline,
      );
    }
    if (async.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    return const EmptyState(
      title: 'Loan not found',
      message: 'It may have been removed or you no longer have access.',
      icon: Icons.search_off,
    );
  }

  /// [days] (newest first) split into calendar months, newest first.
  static List<List<TimelineDay>> _byMonth(List<TimelineDay> days) {
    final months = <List<TimelineDay>>[];
    for (final day in days) {
      final last = months.isEmpty ? null : months.last.first.date;
      if (last == null ||
          last.year != day.date.year ||
          last.month != day.date.month) {
        months.add(<TimelineDay>[day]);
      } else {
        months.last.add(day);
      }
    }
    return months;
  }

  Widget _content(LoanTimeline timeline) {
    final today = ref.watch(todayProvider);
    final days = timeline.days;
    return SingleChildScrollView(
      key: const ValueKey<String>('timeline_scroll'),
      controller: _scroll,
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TimelineBalanceCard(
            timeline: timeline,
            today: today,
            selectedId: _selected,
            onMarkerTap: (String id) => _select(timeline, id),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (days.isEmpty)
            const EmptyState(
              key: ValueKey<String>('timeline_empty'),
              title: 'Nothing on this loan yet',
              message: 'Payments, promises and changes show up here.',
              icon: Icons.history,
            ),
          for (final month in _byMonth(days)) ...<Widget>[
            TimelineMonthHeader(month: month.first.date),
            AppCard(
              child: Column(
                key: ValueKey<String>(
                  'timeline_rail_${TimelineMonthHeader.keyOf(month.first.date)}',
                ),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final (int di, TimelineDay day) in month.indexed)
                    for (final (int i, TimelineEntry e) in day.entries.indexed)
                      TimelineEntryTile(
                        key: _keyOf(e.id),
                        entry: e,
                        today: today,
                        dayLabel: i == 0
                            ? timelineDayLabel(day.date, today)
                            : null,
                        dayKey: i == 0 ? 'day_${day.date}' : null,
                        railAbove: di > 0 || i > 0,
                        railBelow:
                            di < month.length - 1 || i < day.entries.length - 1,
                        highlighted: e.id == _selected,
                        onTap: () => _select(timeline, e.id),
                        onLink: (String id) => _select(timeline, id),
                      ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        ],
      ),
    );
  }
}
