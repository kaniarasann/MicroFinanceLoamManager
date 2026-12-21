import 'package:flutter/material.dart';

import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/lender_interest.dart';
import '../../application/lender_view.dart';

/// A lender's one-line status ([lenderBadge]) as a pill: colour, label and
/// icon together (colour is never the only signal).
class LenderStatusPill extends StatelessWidget {
  const LenderStatusPill({required this.state, super.key});

  final LenderState state;

  @override
  Widget build(BuildContext context) {
    final b = lenderBadge(state);
    final (StatusKind kind, IconData icon) = switch (b.kind) {
      LenderBadgeKind.overdue => (
        StatusKind.overdue,
        Icons.warning_amber_outlined,
      ),
      LenderBadgeKind.upcoming => (StatusKind.upcoming, Icons.schedule),
      LenderBadgeKind.collected => (
        StatusKind.collected,
        Icons.check_circle_outline,
      ),
      LenderBadgeKind.neutral => (StatusKind.neutral, Icons.done_all),
    };
    return StatusPill(label: b.label, kind: kind, icon: icon, maxLines: 2);
  }
}
