import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/choice_card.dart';
import '../../../../domain/models/enums.dart';

/// "How will interest be charged?" on the New loan flow: upfront interest
/// (taken out of the payout) or interest per period (paid on what is still
/// owed).
class ContractKindChoice extends StatelessWidget {
  const ContractKindChoice({
    required this.selected,
    required this.onChanged,
    this.enabled = true,
    super.key,
  });

  final ContractKind selected;
  final ValueChanged<ContractKind> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    void pick(ContractKind k) {
      if (k != selected) onChanged(k);
    }

    return Column(
      key: const ValueKey<String>('contract_kind_choice'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ChoiceCard(
          key: const ValueKey<String>('kind_upfront'),
          title: 'Upfront interest',
          body:
              'Interest is kept back when you hand over the money. The '
              'borrower repays the full sanctioned amount in installments.',
          icon: Icons.payments_outlined,
          selected: selected == ContractKind.upfront,
          onTap: enabled ? () => pick(ContractKind.upfront) : null,
        ),
        const SizedBox(height: AppSpacing.md),
        ChoiceCard(
          key: const ValueKey<String>('kind_interest'),
          title: 'Interest per period',
          body:
              'The borrower pays interest each period on the principal '
              'still owed, and repays the principal over time or at the end.',
          icon: Icons.percent,
          selected: selected == ContractKind.interest,
          onTap: enabled ? () => pick(ContractKind.interest) : null,
        ),
      ],
    );
  }
}
