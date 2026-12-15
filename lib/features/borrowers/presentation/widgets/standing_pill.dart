import 'package:flutter/material.dart';

import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';

/// Status pill for a borrower or contract [Standing]: Overdue Nd
/// (terracotta) / Promised (amber, handshake) / Due today (amber) / On
/// track (sage) / No active loan.
class StandingPill extends StatelessWidget {
  const StandingPill({
    required this.standing,
    this.daysOverdue = 0,
    this.promisedOn,
    super.key,
  });

  final Standing standing;
  final int daysOverdue;

  /// [Standing.promised] only: the promised date ("Promised · 16 Dec").
  final CivilDate? promisedOn;

  static String label(
    Standing standing,
    int daysOverdue, [
    CivilDate? promisedOn,
  ]) => switch (standing) {
    Standing.overdue => 'Overdue ${daysOverdue}d',
    Standing.promised =>
      promisedOn == null
          ? 'Promised'
          : 'Promised · ${formatCivilDateDayMonth(promisedOn)}',
    Standing.dueToday => 'Due today',
    Standing.onTrack => 'On track',
    Standing.none => 'No active loan',
  };

  @override
  Widget build(BuildContext context) => StatusPill(
    label: label(standing, daysOverdue, promisedOn),
    kind: switch (standing) {
      Standing.overdue => StatusKind.overdue,
      Standing.promised => StatusKind.upcoming,
      Standing.dueToday => StatusKind.upcoming,
      Standing.onTrack => StatusKind.collected,
      Standing.none => StatusKind.neutral,
    },
    icon: switch (standing) {
      Standing.overdue => Icons.error_outline,
      Standing.promised => Icons.handshake_outlined,
      Standing.dueToday => Icons.schedule,
      Standing.onTrack => Icons.check_circle_outline,
      Standing.none => null,
    },
  );
}
