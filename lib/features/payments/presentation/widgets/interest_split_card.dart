import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/ledger/ledger.dart';

/// "How this payment is applied" (Stitch 11b): the live split of the typed
/// amount from `previewAllocation`: interest, principal, deferred interest
/// (when any) and the principal after it.
class InterestSplitCard extends StatelessWidget {
  const InterestSplitCard({required this.split, super.key});

  final InterestPaymentPreview split;

  /// "₹392 interest · ₹108 principal · principal after ₹9,692".
  static String summary(InterestPaymentPreview s) => <String>[
    '${formatInr(s.interest)} interest',
    if (s.deferred.isPositive) '${formatInr(s.deferred)} deferred interest',
    '${formatInr(s.principal)} principal',
    'principal after ${formatInr(s.principalAfter)}',
  ].join(' · ');

  @override
  Widget build(BuildContext context) {
    final s = split;
    return Semantics(
      container: true,
      label: summary(s),
      child: AppCard(
        key: const ValueKey<String>('interest_split'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text(
              'How this payment is applied',
              style: AppTextStyles.titleMd,
            ),
            const SizedBox(height: AppSpacing.sm),
            _Line(
              key: const ValueKey<String>('split_interest'),
              label: 'Interest',
              value: s.interest,
              dot: AppColors.collected,
            ),
            if (s.deferred.isPositive)
              _Line(
                key: const ValueKey<String>('split_deferred'),
                label: 'Deferred interest',
                value: s.deferred,
                dot: AppColors.upcoming,
              ),
            _Line(
              key: const ValueKey<String>('split_principal'),
              label: 'Principal',
              value: s.principal,
              dot: AppColors.primary,
            ),
            const Divider(height: AppSpacing.md),
            Row(
              children: <Widget>[
                const Expanded(
                  child: Text('Principal after', style: AppTextStyles.titleMd),
                ),
                MoneyText(
                  s.principalAfter,
                  key: const ValueKey<String>('split_principal_after'),
                ),
              ],
            ),
            if (s.closesLoan) ...<Widget>[
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.check_circle_outline,
                    size: AppSizes.iconSm,
                    color: AppColors.collected,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Closes the loan',
                      key: const ValueKey<String>('split_closes'),
                      style: AppTextStyles.labelLg.copyWith(
                        color: AppColors.collected,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.label,
    required this.value,
    required this.dot,
    super.key,
  });

  final String label;
  final Money value;
  final Color dot;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
    child: Row(
      children: <Widget>[
        Container(
          width: AppSizes.statusDot,
          height: AppSizes.statusDot,
          decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Text(label, style: AppTextStyles.bodyMd)),
        MoneyText(value),
      ],
    ),
  );
}
