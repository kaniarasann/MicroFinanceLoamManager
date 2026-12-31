import 'package:flutter/material.dart';

import '../../../../core/widgets/status_pill.dart';

/// The sage "Primary" pill of a borrower place: a star icon plus the
/// label, so the primary is never shown by colour alone.
class PrimaryPlacePill extends StatelessWidget {
  const PrimaryPlacePill({this.label = 'Primary', super.key});

  final String label;

  @override
  Widget build(BuildContext context) => StatusPill(
    label: label,
    kind: StatusKind.collected,
    icon: Icons.star_outline,
  );
}
