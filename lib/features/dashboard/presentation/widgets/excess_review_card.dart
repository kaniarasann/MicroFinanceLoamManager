import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../domain/ledger/ledger.dart';
import '../../../../domain/models/enums.dart';
import '../../../contracts/application/loan_label.dart';

/// "Excess to review" as one Today row (both roles): loans whose recorded
/// collections exceed what was owed (a duplicate offline payment, or one
/// that arrived after a close or rollover). Icon, "n loans have excess to
/// review", the role's copy, the total and a chevron. Tapping opens the
/// loan (one) or a list of the loans (several), where an owner reverses
/// the duplicate.
class ExcessReviewCard extends StatelessWidget {
  const ExcessReviewCard({
    required this.items,
    required this.isOwner,
    super.key,
  });

  final List<ExcessItem> items;

  /// Owners reverse duplicates themselves; collectors are asked to hand it
  /// to an owner (reversal is owner-only).
  final bool isOwner;

  String get _advice => isOwner
      ? 'Open the loan to review and reverse the duplicate payment.'
      : 'Ask an owner to review and reverse the duplicate payment.';

  void _open(BuildContext context) {
    if (items.length == 1) {
      unawaited(context.push<void>(AppRoutes.contract(items.first.contractId)));
      return;
    }
    unawaited(
      showAdaptiveSheet<void>(
        context,
        (BuildContext sheet) => _ExcessList(
          items: items,
          advice: _advice,
          onOpen: (String id) {
            Navigator.of(sheet).pop();
            unawaited(context.push<void>(AppRoutes.contract(id)));
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = Money.sum(items.map((ExcessItem i) => i.excess));
    final n = items.length;
    final title = n == 1
        ? '1 loan has excess to review'
        : '$n loans have excess to review';
    final single = n == 1 ? items.first : null;
    return AppCard(
      key: const ValueKey<String>('excess_review'),
      semanticLabel: '$title, ${formatInr(total)}',
      onTap: () => _open(context),
      child: Row(
        children: <Widget>[
          Container(
            width: AppSizes.alertBadge,
            height: AppSizes.alertBadge,
            decoration: const BoxDecoration(
              color: AppColors.upcomingTint,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.warning_amber_rounded,
              color: AppColors.upcoming,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: AppTextStyles.titleMd,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (single != null)
                  KeyedSubtree(
                    key: ValueKey<String>('excess_${single.contractId}'),
                    child: Text(
                      _itemLine(single),
                      style: AppTextStyles.bodySmTabular,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                Text(
                  'More collected than was owed. $_advice',
                  style: AppTextStyles.bodySmTabular,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          MoneyText(total),
          const Icon(Icons.chevron_right, color: AppColors.textTertiary),
        ],
      ),
    );
  }
}

String _itemLine(ExcessItem i) =>
    '${i.borrowerName} · ${loanLabel(i.loanNo)} · ${_statusLabel(i.status)}';

String _statusLabel(ContractStatus s) => switch (s) {
  ContractStatus.active => 'Active',
  ContractStatus.closed => 'Closed',
  ContractStatus.rolledOver => 'Rolled over',
  ContractStatus.cancelled => 'Cancelled',
};

/// The "Excess to review" sheet / dialog: one 48dp row per loan.
class _ExcessList extends StatelessWidget {
  const _ExcessList({
    required this.items,
    required this.advice,
    required this.onOpen,
  });

  final List<ExcessItem> items;
  final String advice;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey<String>('excess_review_list'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: const Text(
            'Excess to review',
            style: AppTextStyles.headlineSm,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'These loans have more collected than was owed. $advice',
          style: AppTextStyles.bodySmTabular,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final i in items)
          InkWell(
            key: ValueKey<String>('excess_${i.contractId}'),
            borderRadius: AppRadii.baseAll,
            onTap: () => onOpen(i.contractId),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSizes.minTouchTarget,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _itemLine(i),
                      style: AppTextStyles.bodyMdTabular,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  MoneyText(i.excess, color: AppColors.primary),
                  const Icon(
                    Icons.chevron_right,
                    color: AppColors.textTertiary,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
