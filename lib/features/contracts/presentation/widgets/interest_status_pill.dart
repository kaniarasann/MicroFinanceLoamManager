import 'package:flutter/material.dart';

import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';

/// The status pill of one interest period: colour + icon + label for all
/// seven statuses (colour is never the only signal).
class InterestStatusPill extends StatelessWidget {
  const InterestStatusPill({required this.status, super.key});

  final InterestPeriodStatus status;

  static String label(InterestPeriodStatus s) => switch (s) {
    InterestPeriodStatus.paid => 'Paid',
    InterestPeriodStatus.partial => 'Partial',
    InterestPeriodStatus.overdue => 'Overdue',
    InterestPeriodStatus.upcoming => 'Upcoming',
    InterestPeriodStatus.waived => 'Waived',
    InterestPeriodStatus.capitalised => 'Added to principal',
    InterestPeriodStatus.deferred => 'Deferred',
  };

  static StatusKind kind(InterestPeriodStatus s) => switch (s) {
    InterestPeriodStatus.paid => StatusKind.collected,
    InterestPeriodStatus.partial => StatusKind.upcoming,
    InterestPeriodStatus.overdue => StatusKind.overdue,
    InterestPeriodStatus.upcoming => StatusKind.upcoming,
    InterestPeriodStatus.waived => StatusKind.neutral,
    InterestPeriodStatus.capitalised => StatusKind.info,
    InterestPeriodStatus.deferred => StatusKind.info,
  };

  static IconData icon(InterestPeriodStatus s) => switch (s) {
    InterestPeriodStatus.paid => Icons.check_circle_outline,
    InterestPeriodStatus.partial => Icons.timelapse,
    InterestPeriodStatus.overdue => Icons.error_outline,
    InterestPeriodStatus.upcoming => Icons.schedule,
    InterestPeriodStatus.waived => Icons.remove_circle_outline,
    InterestPeriodStatus.capitalised => Icons.add_circle_outline,
    InterestPeriodStatus.deferred => Icons.flag_outlined,
  };

  @override
  Widget build(BuildContext context) =>
      StatusPill(label: label(status), kind: kind(status), icon: icon(status));
}
