import 'package:flutter/material.dart';

import '../../../../core/widgets/segmented_toggle.dart';
import '../../../../domain/models/enums.dart';

/// "Upfront interest · Interest per period" on the New loan screen (Stitch
/// 11a). Labels wrap onto two lines when they do not fit (narrow phones,
/// large text).
class ContractKindToggle extends StatelessWidget {
  const ContractKindToggle({
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final ContractKind selected;
  final ValueChanged<ContractKind> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedToggle<ContractKind>(
    key: const ValueKey<String>('contract_kind_toggle'),
    expand: true,
    wrapLabels: true,
    segments: const <ToggleSegment<ContractKind>>[
      ToggleSegment<ContractKind>(
        value: ContractKind.upfront,
        label: 'Upfront interest',
      ),
      ToggleSegment<ContractKind>(
        value: ContractKind.interest,
        label: 'Interest per period',
      ),
    ],
    selected: selected,
    onChanged: (ContractKind k) {
      if (k != selected) onChanged(k);
    },
  );
}
