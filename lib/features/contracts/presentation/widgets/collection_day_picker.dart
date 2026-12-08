import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/ledger/validators.dart'
    show LedgerFields, maxEveryNWeeks;
import '../../../../domain/models/enums.dart';

const List<String> _weekdays = <String>[
  'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun', //
];

/// The validation fields [CollectionDayPicker] shows errors for, per
/// frequency (first match wins).
List<String> collectionDayErrorFields(Frequency frequency) =>
    switch (frequency) {
      Frequency.daily => const <String>[],
      Frequency.weekly => const <String>[LedgerFields.preferredWeekday],
      Frequency.monthly => const <String>[LedgerFields.preferredMonthDay],
      Frequency.semiMonthly => const <String>[LedgerFields.scheduleMonthDays],
      Frequency.custom => const <String>[
        LedgerFields.everyNWeeks,
        LedgerFields.preferredWeekday,
      ],
    };

/// "1st", "2nd", "3rd", "16th", "21st", "31st".
String ordinalDay(int d) {
  final teen = d % 100 >= 11 && d % 100 <= 13;
  final suffix = teen
      ? 'th'
      : switch (d % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$d$suffix';
}

/// Preferred collection day: weekday chips (weekly), a day-of-month picker
/// 1–31 (monthly), two day chips (semi-monthly, each opens a 1–31 picker),
/// "Every [N] weeks on [weekday]" (custom), or a note (daily).
class CollectionDayPicker extends StatelessWidget {
  const CollectionDayPicker({
    required this.frequency,
    required this.weekday,
    required this.monthDay,
    required this.onWeekday,
    required this.onMonthDay,
    this.monthDays = const <int>[1, 16],
    this.everyNWeeks = 1,
    this.onMonthDayPair,
    this.onEveryNWeeks,
    this.errorText,
    super.key,
  });

  final Frequency frequency;
  final int? weekday;
  final int? monthDay;
  final ValueChanged<int> onWeekday;
  final ValueChanged<int> onMonthDay;

  /// Semi-monthly: the two days (ascending) and the change callback
  /// (index 0 or 1, new day).
  final List<int> monthDays;
  final void Function(int index, int day)? onMonthDayPair;

  /// Custom: every N weeks (1–8) and its change callback.
  final int everyNWeeks;
  final ValueChanged<int>? onEveryNWeeks;
  final String? errorText;

  Widget _weekdayChips() => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.sm,
    children: <Widget>[
      for (var i = 1; i <= 7; i++)
        ChoiceChip(
          key: ValueKey<String>('weekday_$i'),
          label: Text(_weekdays[i - 1]),
          selected: weekday == i,
          onSelected: (bool _) => onWeekday(i),
        ),
    ],
  );

  Future<void> _pickPairDay(BuildContext context, int index) async {
    final other = monthDays[1 - index];
    final picked = await showDialog<int>(
      context: context,
      builder: (BuildContext c) =>
          _MonthDayDialog(current: monthDays[index], taken: other),
    );
    if (picked != null && picked != monthDays[index]) {
      onMonthDayPair?.call(index, picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = AppTextStyles.labelMd.copyWith(
      color: AppColors.textSecondary,
    );
    final error = errorText;
    final errorLine = error == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              error,
              style: AppTextStyles.bodySm.copyWith(color: AppColors.overdue),
            ),
          );
    switch (frequency) {
      case Frequency.daily:
        return Text(
          'Collected every day, Sundays included.',
          key: const ValueKey<String>('daily_note'),
          style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
        );
      case Frequency.semiMonthly:
        return Column(
          key: const ValueKey<String>('semi_monthly_picker'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Collection days each month', style: label),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                for (var i = 0; i < 2; i++)
                  InputChip(
                    key: ValueKey<String>('semi_day_$i'),
                    avatar: const Icon(
                      Icons.event_outlined,
                      size: AppSizes.iconSm,
                    ),
                    label: Text(
                      ordinalDay(monthDays[i]),
                      style: AppTextStyles.labelLgTabular,
                    ),
                    tooltip: i == 0 ? 'Change first day' : 'Change second day',
                    onPressed: () => unawaited(_pickPairDay(context, i)),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Days 29–31 move to the last day of shorter months.',
              style: AppTextStyles.bodySm.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            ?errorLine,
          ],
        );
      case Frequency.custom:
        return Column(
          key: const ValueKey<String>('custom_picker'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DropdownButtonFormField<int>(
              key: const ValueKey<String>('every_n_weeks_picker'),
              initialValue: everyNWeeks,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Repeat'),
              items: <DropdownMenuItem<int>>[
                for (var n = 1; n <= maxEveryNWeeks; n++)
                  DropdownMenuItem<int>(
                    value: n,
                    child: Text(
                      n == 1 ? 'Every week' : 'Every $n weeks',
                      style: AppTextStyles.bodyLgTabular,
                    ),
                  ),
              ],
              onChanged: (int? n) {
                if (n != null) onEveryNWeeks?.call(n);
              },
            ),
            const SizedBox(height: AppSpacing.md),
            Text('On', style: label),
            const SizedBox(height: AppSpacing.sm),
            Align(
              key: const ValueKey<String>('weekday_picker'),
              alignment: AlignmentDirectional.centerStart,
              child: _weekdayChips(),
            ),
            ?errorLine,
          ],
        );
      case Frequency.weekly:
        return Column(
          key: const ValueKey<String>('weekday_picker'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Preferred weekday', style: label),
            const SizedBox(height: AppSpacing.sm),
            _weekdayChips(),
            ?errorLine,
          ],
        );
      case Frequency.monthly:
        return DropdownButtonFormField<int>(
          key: const ValueKey<String>('month_day_picker'),
          initialValue: monthDay,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Collection day of month',
            helperText: 'Days 29–31 move to the last day of shorter months.',
            errorText: errorText,
          ),
          items: <DropdownMenuItem<int>>[
            for (var d = 1; d <= 31; d++)
              DropdownMenuItem<int>(
                value: d,
                child: Text('Day $d', style: AppTextStyles.bodyLgTabular),
              ),
          ],
          onChanged: (int? d) {
            if (d != null) onMonthDay(d);
          },
        );
    }
  }
}

/// Picks one semi-monthly collection day 1–31; [taken] (the other day of
/// the pair) is disabled so the two days stay distinct.
class _MonthDayDialog extends StatelessWidget {
  const _MonthDayDialog({required this.current, required this.taken});

  final int current;
  final int taken;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Collection day'),
    content: SingleChildScrollView(
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          for (var d = 1; d <= 31; d++)
            ChoiceChip(
              key: ValueKey<String>('day_option_$d'),
              label: Text('$d', style: AppTextStyles.labelLgTabular),
              selected: d == current,
              onSelected: d == taken
                  ? null
                  : (bool _) => Navigator.of(context).pop(d),
            ),
        ],
      ),
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
    ],
  );
}
