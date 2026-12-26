import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/money/money.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../../../domain/ledger/vault_accounts.dart' show cashAccountId;
import '../../../../domain/ledger/xirr.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../application/vault_providers.dart';
import '../../application/vault_xirr_providers.dart';
import 'vault_xirr_rate.dart';

/// The dashboard Vault card (owners only, I-1; Stitch V12).
///
/// - Before set-up: "Set up Vault" (it reads only the company doc's
///   `vaultEnabled`, so no Vault listener is attached).
/// - After: the total across accounts today, the Cash vs bank split, and this
///   FY's lending and net-of-funding XIRR (or "Not enough data"). Tapping
///   it opens the Vault.
///
/// Collectors (and a role not known yet) see nothing, and nothing Vault is
/// watched for them: the dashboard is exactly as before.
class VaultCard extends ConsumerWidget {
  const VaultCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(currentRoleProvider) != Role.owner) {
      return const SizedBox.shrink();
    }
    final enabled = ref.watch(
      activeCompanyProvider.select(
        (AsyncValue<Company?> c) => c.value?.vaultEnabled,
      ),
    );
    if (enabled == null) return const SizedBox.shrink();
    void open() => unawaited(context.push<void>(AppRoutes.vault));
    if (!enabled) return _SetUp(onSetUp: open);
    return _Figures(onOpen: open);
  }
}

class _SetUp extends StatelessWidget {
  const _SetUp({required this.onSetUp});

  final VoidCallback onSetUp;

  @override
  Widget build(BuildContext context) => AppCard(
    key: const ValueKey<String>('vault_card_set_up'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Row(
          children: <Widget>[
            _Badge(),
            SizedBox(width: AppSpacing.md),
            Expanded(child: Text('Set up Vault', style: AppTextStyles.titleMd)),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'See your cash and bank balances, lender money and your yearly return in one '
          'place.',
          style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          key: const ValueKey<String>('vault_card_set_up_button'),
          onPressed: onSetUp,
          child: const Text('Set up Vault'),
        ),
      ],
    ),
  );
}

class _Figures extends ConsumerWidget {
  const _Figures({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayProvider);
    final fy = FinancialYear.of(today);
    final balances = ref.watch(vaultBalancesProvider);
    final xirr = ref.watch(vaultXirrProvider(fy));
    final b = balances.value;
    final figures = xirr.value;

    final Widget money;
    String moneyLabel;
    if (b != null) {
      final cash = b.of(cashAccountId);
      final bank = b.total - cash;
      moneyLabel =
          'Total across accounts ${formatInr(b.total)}: cash ${formatInr(cash)}, '
          'bank ${formatInr(bank)}';
      money = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Total across accounts',
            style: AppTextStyles.bodyMd.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: MoneyText(
              b.total,
              key: const ValueKey<String>('vault_card_total'),
              style: AppTextStyles.currencyDisplay,
              color: b.total.isNegative ? AppColors.overdue : null,
            ),
          ),
          if (b.total.isNegative)
            Text(
              'Below ₹0',
              style: AppTextStyles.bodyMd.copyWith(color: AppColors.overdue),
            ),
          const SizedBox(height: AppSpacing.sm),
          _Pair(
            first: _Figure(
              key: const ValueKey<String>('vault_card_cash'),
              label: 'Cash',
              child: _amount(cash),
            ),
            second: _Figure(
              key: const ValueKey<String>('vault_card_bank'),
              label: 'Bank',
              child: _amount(bank),
            ),
          ),
        ],
      );
    } else if (balances.hasError) {
      moneyLabel = "Vault balances couldn't load";
      money = const _Note(
        icon: Icons.cloud_off_outlined,
        text: "Couldn't load the Vault.",
      );
    } else {
      moneyLabel = 'Vault balances loading';
      money = const _Spinner(key: ValueKey<String>('vault_card_loading'));
    }

    final Widget returns;
    String returnsLabel;
    if (figures != null) {
      returnsLabel =
          'Return on lending ${_rateLabel(figures.lending)}, return after '
          'funding costs ${_rateLabel(figures.netOfFunding)}';
      returns = _Pair(
        first: _Figure(
          key: const ValueKey<String>('vault_card_xirr_lending'),
          label: 'Return on lending',
          child: VaultXirrRate(
            result: figures.lending,
            style: AppTextStyles.titleMdTabular,
          ),
        ),
        second: _Figure(
          key: const ValueKey<String>('vault_card_xirr_net'),
          label: 'After funding costs',
          child: VaultXirrRate(
            result: figures.netOfFunding,
            style: AppTextStyles.titleMdTabular,
          ),
        ),
      );
    } else if (xirr.hasError) {
      returnsLabel = "Return couldn't be worked out";
      returns = const _Note(
        icon: Icons.cloud_off_outlined,
        text: "Couldn't work out the return.",
      );
    } else {
      returnsLabel = 'Return loading';
      returns = const _Spinner(key: ValueKey<String>('vault_card_xirr_wait'));
    }

    return AppCard(
      key: const ValueKey<String>('vault_card'),
      onTap: onOpen,
      semanticLabel:
          'Vault, ${fy.label}. $moneyLabel. $returnsLabel. Opens the Vault.',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                const _Badge(),
                const SizedBox(width: AppSpacing.md),
                const Expanded(
                  child: Text(
                    'Vault',
                    style: AppTextStyles.titleMd,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                // Natural width, so "FY 2026-27" is never cut; the title gives.
                StatusPill(
                  key: const ValueKey<String>('vault_card_fy'),
                  label: fy.label,
                  kind: StatusKind.info,
                  icon: Icons.calendar_today_outlined,
                ),
                const Icon(Icons.chevron_right, color: AppColors.textSecondary),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            money,
            const Divider(height: AppSpacing.lg),
            returns,
          ],
        ),
      ),
    );
  }

  static String _rateLabel(XirrResult r) =>
      formatXirrRate(r) ?? 'not enough data';

  static Widget _amount(Money m) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: MoneyText(
      m,
      style: AppTextStyles.titleMd,
      color: m.isNegative ? AppColors.overdue : null,
    ),
  );
}

/// Two labelled figures side by side (stacked when the text is large).
class _Pair extends StatelessWidget {
  const _Pair({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Expanded(child: first),
      const SizedBox(width: AppSpacing.md),
      Expanded(child: second),
    ],
  );
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(
        label,
        style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.xxs),
      child,
    ],
  );
}

class _Badge extends StatelessWidget {
  const _Badge();

  @override
  Widget build(BuildContext context) => Container(
    width: AppSizes.avatarMd,
    height: AppSizes.avatarMd,
    decoration: const BoxDecoration(
      color: AppColors.primarySubtle,
      shape: BoxShape.circle,
    ),
    child: const Icon(
      Icons.account_balance_outlined,
      size: AppSizes.iconMd,
      color: AppColors.primary,
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Icon(icon, size: AppSizes.iconSm, color: AppColors.textSecondary),
      const SizedBox(width: AppSpacing.sm),
      Expanded(
        child: Text(
          text,
          style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
        ),
      ),
    ],
  );
}

class _Spinner extends StatelessWidget {
  const _Spinner({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox.square(
        dimension: AppSizes.iconMd,
        child: CircularProgressIndicator(),
      ),
    ),
  );
}
