import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../application/timeline_copy.dart';

/// The loan timeline's month header ("December 2026", key
/// `month_yyyy-MM`) above that month's card of entries.
class TimelineMonthHeader extends StatelessWidget {
  const TimelineMonthHeader({required this.month, super.key});

  /// Any day of the month.
  final CivilDate month;

  /// `yyyy-MM` of [month].
  static String keyOf(CivilDate month) =>
      '${month.year}-${month.month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => Padding(
    key: ValueKey<String>('month_${keyOf(month)}'),
    padding: AppInsets.sectionHeader,
    child: Semantics(
      header: true,
      child: Text(timelineMonthLabel(month), style: AppTextStyles.headlineSm),
    ),
  );
}
