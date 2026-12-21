import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/ledger/lender_interest.dart';
import '../../application/lender_view.dart';
import 'lender_status_pill.dart';

/// One lender on the Lenders list (Stitch V7): initials, name, terms, the
/// outstanding principal, and the status pill. [selected] tints the card
/// in the expanded split.
class LenderListTile extends StatelessWidget {
  const LenderListTile({
    required this.state,
    required this.today,
    required this.onTap,
    this.selected = false,
    super.key,
  });

  final LenderState state;
  final CivilDate today;
  final VoidCallback onTap;
  final bool selected;

  static String initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    final first = words.first.characters.first;
    final second = words.length > 1 ? words[1].characters.first : '';
    return (first + second).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final l = state.lender;
    final terms = lenderTermsLine(l, today);
    final card = AppCard(
      key: ValueKey<String>('lender_tile_${l.id}'),
      onTap: onTap,
      semanticLabel:
          '${l.name}. $terms. Outstanding '
          '${formatInr(state.outstandingPrincipal)}. '
          '${lenderBadge(state).label}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                CircleAvatar(
                  radius: AppSizes.avatarMd / 2,
                  backgroundColor: AppColors.primarySubtle,
                  child: Text(
                    initials(l.name),
                    style: AppTextStyles.titleMd.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        l.name,
                        style: AppTextStyles.titleMd,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        terms,
                        style: AppTextStyles.bodyMdTabular.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      'Outstanding',
                      style: AppTextStyles.labelMd.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    MoneyText(
                      state.outstandingPrincipal,
                      key: ValueKey<String>('lender_tile_outstanding_${l.id}'),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: AppSpacing.lg),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: LenderStatusPill(
                key: ValueKey<String>('lender_tile_status_${l.id}'),
                state: state,
              ),
            ),
          ],
        ),
      ),
    );
    if (!selected) return card;
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: AppRadii.lgAll,
        border: Border.fromBorderSide(
          BorderSide(color: AppColors.primary, width: AppSizes.borderWidth),
        ),
      ),
      child: card,
    );
  }
}
