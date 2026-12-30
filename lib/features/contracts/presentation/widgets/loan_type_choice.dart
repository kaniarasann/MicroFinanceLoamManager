import 'package:flutter/material.dart';

import '../../../../core/phone/indian_phone.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/choice_card.dart';
import '../../../../domain/models/models.dart';

/// Which owner flow "Add loan" is in.
enum LoanKind { newLoan, existing }

/// Page 1 of "Add loan": a new loan (money handed over today) or an
/// existing one (given before the app), plus the borrower it is for, with
/// Change, when one is already known.
class LoanTypeChoice extends StatelessWidget {
  const LoanTypeChoice({
    required this.selected,
    required this.onChanged,
    this.borrower,
    this.onChangeBorrower,
    this.enabled = true,
    super.key,
  });

  final LoanKind selected;
  final ValueChanged<LoanKind> onChanged;
  final Borrower? borrower;
  final VoidCallback? onChangeBorrower;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final b = borrower;
    void pick(LoanKind k) {
      if (k != selected) onChanged(k);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (b != null) ...<Widget>[
          AppCard(
            key: const ValueKey<String>('loan_type_borrower'),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'For',
                        style: AppTextStyles.labelMd.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(b.name, style: AppTextStyles.titleMd),
                      Text(
                        IndianPhone.format(b.phoneE164),
                        style: AppTextStyles.bodyMdTabular.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onChangeBorrower != null)
                  TextButton(
                    key: const ValueKey<String>('loan_type_change_borrower'),
                    onPressed: enabled ? onChangeBorrower : null,
                    child: const Text('Change'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        ChoiceCard(
          key: const ValueKey<String>('loan_type_new'),
          title: 'New loan',
          body: 'You are handing over the money now.',
          icon: Icons.add_card_outlined,
          selected: selected == LoanKind.newLoan,
          onTap: enabled ? () => pick(LoanKind.newLoan) : null,
        ),
        const SizedBox(height: AppSpacing.md),
        ChoiceCard(
          key: const ValueKey<String>('loan_type_existing'),
          title: 'Existing loan',
          body:
              'Money you gave before using the app, with what has been '
              'paid back so far.',
          icon: Icons.history,
          selected: selected == LoanKind.existing,
          onTap: enabled ? () => pick(LoanKind.existing) : null,
        ),
      ],
    );
  }
}
