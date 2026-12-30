import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';

/// One section of a loan step flow's Review page ("Borrower", "Loan",
/// "Schedule", …): a title with an "Edit" link back to its page, then
/// label / value rows. A null or empty value shows "—". Values are tabular
/// and wrap at large text sizes.
class LoanReviewCard extends StatelessWidget {
  const LoanReviewCard({
    required this.title,
    required this.rows,
    this.onEdit,
    super.key,
  });

  final String title;
  final List<(String, String?)> rows;

  /// Opens the section's page (key `review_edit_<title lowercased>`);
  /// hidden when null.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final label = AppTextStyles.labelMd.copyWith(
      color: AppColors.textSecondary,
    );
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Text(title, style: AppTextStyles.titleMd)),
              if (onEdit != null)
                TextButton(
                  key: ValueKey<String>('review_edit_${title.toLowerCase()}'),
                  onPressed: onEdit,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(
                      AppSizes.minTouchTarget,
                      AppSizes.minTouchTarget,
                    ),
                  ),
                  child: const Text('Edit'),
                ),
            ],
          ),
          for (final (name, value) in rows)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: Text(name, style: label)),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    flex: 2,
                    child: Text(
                      value == null || value.isEmpty ? '—' : value,
                      textAlign: TextAlign.end,
                      style: AppTextStyles.currencyItemTabular,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
