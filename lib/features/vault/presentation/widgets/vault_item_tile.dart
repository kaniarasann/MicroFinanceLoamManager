import 'package:flutter/material.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/amount_row.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/vault_ledger.dart';
import '../../application/vault_home_view.dart';
import 'vault_amount_text.dart';

/// One slim row of the Vault's itemised list (inset by
/// [AppInsets.settingsRow] from its card's border): a type badge, the title, the
/// account and date, the note, the markers ("Reversed" / "Reversal") and a
/// "Waiting to sync" pill for a write the server has not acknowledged
/// yet, and the amount on one line.
class VaultItemTile extends StatelessWidget {
  const VaultItemTile({required this.item, this.onTap, super.key});

  final VaultItem item;
  final VoidCallback? onTap;

  static const String reversedLabel = 'Reversed';
  static const String reversalLabel = 'Reversal';
  static const String pendingLabel = 'Waiting to sync';

  static IconData iconFor(VaultFlowKind kind) => switch (kind) {
    VaultFlowKind.openingCapital => Icons.account_balance_wallet_outlined,
    VaultFlowKind.capitalAdded => Icons.add_card_outlined,
    VaultFlowKind.lenderReceived ||
    VaultFlowKind.lenderPrincipalRepaid => Icons.handshake_outlined,
    VaultFlowKind.lenderInterestPaid => Icons.percent,
    VaultFlowKind.withdrawal => Icons.logout,
    VaultFlowKind.expense => Icons.receipt_outlined,
    VaultFlowKind.transfer => Icons.swap_horiz,
    VaultFlowKind.vaultReversal || VaultFlowKind.loanReversal => Icons.undo,
    VaultFlowKind.loanDisbursement => Icons.north_east,
    VaultFlowKind.loanCollection => Icons.south_west,
  };

  @override
  Widget build(BuildContext context) {
    final i = item;
    final signed = i.signed;
    final moneyIn = signed != null && signed.isPositive;
    final badgeFg = moneyIn ? AppColors.collected : AppColors.primary;
    final badgeBg = moneyIn ? AppColors.collectedTint : AppColors.primarySubtle;
    final when = formatCivilDate(i.date);
    final amountWords = signed == null
        ? formatInr(i.amount)
        : '${signed.isNegative ? 'out' : 'in'} ${formatInr(i.amount)}';
    final semantics = <String>[
      i.title,
      i.accountLabel,
      when,
      amountWords,
      if (i.marker == VaultItemMarker.reversed) reversedLabel,
      if (i.marker == VaultItemMarker.reversal) reversalLabel,
      if (i.pending) pendingLabel,
    ].join(', ');
    final pills = <Widget>[
      if (i.marker == VaultItemMarker.reversed)
        StatusPill(
          key: ValueKey<String>('vault_item_reversed_${i.sourceId}'),
          label: reversedLabel,
          kind: StatusKind.neutral,
          icon: Icons.block,
        ),
      if (i.marker == VaultItemMarker.reversal)
        StatusPill(
          key: ValueKey<String>('vault_item_reversal_${i.sourceId}'),
          label: reversalLabel,
          kind: StatusKind.info,
          icon: Icons.undo,
        ),
      if (i.pending)
        StatusPill(
          key: ValueKey<String>('vault_item_pending_${i.sourceId}'),
          label: pendingLabel,
          kind: StatusKind.upcoming,
          icon: Icons.cloud_upload_outlined,
        ),
    ];
    return Semantics(
      container: true,
      button: onTap != null,
      label: semantics,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey<String>('vault_item_${i.sourceId}_${i.flow.accountId}'),
        onTap: onTap,
        highlightColor: AppColors.pressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
          child: Padding(
            // Inset from the card border on both sides (v2 slim rows).
            padding: AppInsets.settingsRow,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: AppSizes.avatarSm,
                  height: AppSizes.avatarSm,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    iconFor(i.flow.kind),
                    size: AppSizes.iconSm,
                    color: badgeFg,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      // Line 1: the title and the amount. The lines below
                      // take the full width, so the pills fit at 1.3x.
                      AmountRow(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        title: Text(
                          i.title,
                          style: AppTextStyles.titleMdTabular,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        amount: VaultAmountText(
                          key: ValueKey<String>(
                            'vault_item_amount_${i.sourceId}_'
                            '${i.flow.accountId}',
                          ),
                          amount: i.amount,
                          signed: signed,
                          color: i.marker == VaultItemMarker.reversed
                              ? AppColors.textSecondary
                              : null,
                        ),
                      ),
                      Text(
                        '${i.accountLabel} · $when',
                        style: AppTextStyles.bodyMdTabular.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (i.note != null)
                        Text(
                          i.note!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySm.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      if (pills.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.xs,
                          children: pills,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
