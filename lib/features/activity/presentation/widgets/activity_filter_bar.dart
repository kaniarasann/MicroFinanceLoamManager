import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../domain/activity/activity_feed.dart';
import '../../../../domain/models/models.dart';

/// Category chips (All / Loans / Money / Borrowers & schedule / Team &
/// company), then a date chip and a person chip. The filters combine.
class ActivityFilterBar extends StatelessWidget {
  const ActivityFilterBar({
    required this.filter,
    required this.members,
    required this.today,
    required this.onChanged,
    super.key,
  });

  final ActivityFilter filter;

  /// The company's members, for the person filter.
  final List<Member> members;
  final CivilDate today;
  final ValueChanged<ActivityFilter> onChanged;

  static const List<ActivityCategory?> _categories = <ActivityCategory?>[
    null,
    ...ActivityCategory.values,
  ];

  String _personLabel() {
    final uid = filter.actorUid;
    if (uid == null) return 'Everyone';
    for (final m in members) {
      if (m.uid == uid) return m.displayName;
    }
    return 'One person';
  }

  Future<void> _pickCustom(BuildContext context) async {
    final from = filter.customFrom ?? today.addDays(-6);
    final to = filter.customTo ?? today;
    DateTime asDate(CivilDate d) => DateTime(d.year, d.month, d.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(today.year - 5),
      lastDate: asDate(today),
      currentDate: asDate(today),
      initialDateRange: DateTimeRange(start: asDate(from), end: asDate(to)),
      helpText: 'Activity dates',
    );
    if (picked == null) return;
    onChanged(
      filter.withRange(
        ActivityDateRange.custom,
        from: CivilDate.fromDateTime(picked.start),
        to: CivilDate.fromDateTime(picked.end),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey<String>('activity_filter_bar'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              for (final c in _categories) ...<Widget>[
                ChoiceChip(
                  key: ValueKey<String>('activity_cat_${c?.name ?? 'all'}'),
                  label: Text(activityCategoryLabel(c)),
                  selected: filter.category == c,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  onSelected: (bool _) => onChanged(filter.withCategory(c)),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: <Widget>[
            PopupMenuButton<ActivityDateRange>(
              key: const ValueKey<String>('activity_date_filter'),
              tooltip: 'Filter by date',
              onSelected: (ActivityDateRange r) {
                if (r == ActivityDateRange.custom) {
                  unawaited(_pickCustom(context));
                } else {
                  onChanged(filter.withRange(r));
                }
              },
              itemBuilder: (BuildContext _) =>
                  <PopupMenuEntry<ActivityDateRange>>[
                    for (final r in ActivityDateRange.values)
                      CheckedPopupMenuItem<ActivityDateRange>(
                        key: ValueKey<String>('activity_date_${r.name}'),
                        value: r,
                        checked: filter.range == r,
                        child: Text(activityDateRangeLabel(r)),
                      ),
                  ],
              child: _MenuChip(
                icon: Icons.calendar_today_outlined,
                label: activityDateRangeLabel(
                  filter.range,
                  from: filter.customFrom,
                  to: filter.customTo,
                ),
                active: filter.range != ActivityDateRange.anyTime,
              ),
            ),
            PopupMenuButton<String>(
              key: const ValueKey<String>('activity_person_filter'),
              tooltip: 'Filter by person',
              onSelected: (String uid) =>
                  onChanged(filter.withActor(uid.isEmpty ? null : uid)),
              itemBuilder: (BuildContext _) => <PopupMenuEntry<String>>[
                CheckedPopupMenuItem<String>(
                  key: const ValueKey<String>('activity_person_all'),
                  value: '',
                  checked: filter.actorUid == null,
                  child: const Text('Everyone'),
                ),
                for (final m in members)
                  CheckedPopupMenuItem<String>(
                    key: ValueKey<String>('activity_person_${m.uid}'),
                    value: m.uid,
                    checked: filter.actorUid == m.uid,
                    child: Text(m.displayName),
                  ),
              ],
              child: _MenuChip(
                icon: Icons.people_outline,
                label: _personLabel(),
                active: filter.actorUid != null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A chip-looking menu trigger with a ▾ affordance.
class _MenuChip extends StatelessWidget {
  const _MenuChip({
    required this.icon,
    required this.label,
    required this.active,
  });

  final IconData icon;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColors.primary : AppColors.textPrimary;
    return Container(
      constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: active ? AppColors.primarySubtle : AppColors.surface,
        borderRadius: AppRadii.fullAll,
        border: Border.all(
          color: active ? AppColors.primary : AppColors.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: AppSizes.iconSm, color: fg),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.labelLgTabular.copyWith(color: fg),
            ),
          ),
          Icon(Icons.arrow_drop_down, color: fg),
        ],
      ),
    );
  }
}
