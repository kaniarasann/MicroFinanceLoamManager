import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/money.dart';
import '../../../../core/phone/indian_phone.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../../../domain/ledger/lender_interest.dart';
import '../../../../domain/models/models.dart';
import '../../application/lender_view.dart';
import '../../application/vault_home_view.dart';
import '../vault_entry_points.dart';
import 'lender_entry_sheet.dart';
import 'lender_edit_button.dart';
import 'lender_status_pill.dart';
import 'vault_item_tile.dart';

/// A lender's detail (Stitch V8): the outstanding principal, terms and
/// status with Record interest / Repay principal / Money received, the
/// totals (D-2), the interest periods (newest first, with paid / due
/// status) and the lender's Vault history. A reversible history row opens
/// the Reversal sheet. [showHeader] adds the name and Edit button (the
/// expanded split; compact windows show them in the app bar).
class LenderDetailView extends ConsumerWidget {
  const LenderDetailView({
    required this.state,
    required this.today,
    this.showHeader = false,
    super.key,
  });

  final LenderState state;
  final CivilDate today;
  final bool showHeader;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = state;
    final l = s.lender;
    final history = ref.watch(lenderHistoryProvider(l.id));
    final fy = FinancialYear.of(today);
    final scheduled = lenderScheduledRateLine(l, today);
    final next = s.nextDue;
    return Column(
      key: ValueKey<String>('lender_detail_${l.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (showHeader) ...<Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(l.name, style: AppTextStyles.headlineLg),
                ),
              ),
              LenderEditButton(lender: l),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        AppCard(
          padding: AppCardPadding.spacious,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Outstanding',
                style: AppTextStyles.bodyLg.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: MoneyText(
                  s.outstandingPrincipal,
                  key: const ValueKey<String>('lender_outstanding'),
                  style: AppTextStyles.currencyDisplay,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                lenderTermsLine(l, today),
                key: const ValueKey<String>('lender_terms'),
                style: AppTextStyles.bodyMdTabular.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              if (scheduled != null)
                Text(
                  'New rate: $scheduled',
                  key: const ValueKey<String>('lender_scheduled_rate'),
                  style: AppTextStyles.bodyMdTabular.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              if (l.phoneE164 != null)
                Text(
                  IndianPhone.format(l.phoneE164!),
                  style: AppTextStyles.bodyMdTabular.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              LenderStatusPill(
                key: const ValueKey<String>('lender_status'),
                state: s,
              ),
              if (next != null &&
                  (s.interestDue.isPositive ||
                      s.paidInAdvance.isPositive)) ...<Widget>[
                const SizedBox(height: AppSpacing.sm),
                Row(
                  key: const ValueKey<String>('lender_next_due'),
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Next due ${formatCivilDate(next.dueOn)}',
                        style: AppTextStyles.bodyMdTabular.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    MoneyText(next.payable, style: AppTextStyles.bodyMd),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              _actions(context),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          padding: AppCardPadding.spacious,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _title('Totals'),
              if (l.openingPrincipal.isPositive)
                _row('Owed at the Vault start', l.openingPrincipal, 'opening'),
              _row('Received', s.totalReceived, 'received'),
              _row('Principal repaid', s.totalPrincipalRepaid, 'repaid'),
              if (l.interestType == LenderInterestType.flatOnOriginal)
                _row('Original amount', s.originalAmount, 'original'),
              _row('Interest due', s.interestDue, 'due'),
              if (s.paidInAdvance.isPositive)
                _row('Paid in advance', s.paidInAdvance, 'advance'),
              _row('Interest paid this year', s.paidInFy(fy), 'paid_fy'),
              _row('Interest paid since the start', s.interestPaid, 'paid'),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppCard(
          padding: AppCardPadding.spacious,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _title('Periods'),
              if (s.periods.isEmpty)
                Text(
                  'No interest yet. It starts when money is received.',
                  style: AppTextStyles.bodyMd.copyWith(
                    color: AppColors.textSecondary,
                  ),
                )
              else
                for (final r in s.periodRows.reversed) _PeriodRow(row: r),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _title('History'),
        _history(context, history),
      ],
    );
  }

  /// The lender's rows, edge to edge in one bordered box (as on the Vault
  /// home), so a row keeps the full width at 1.3× text.
  static Widget _history(BuildContext context, AsyncValue<List<VaultItem>> h) {
    Widget note(String t) => Text(
      t,
      style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
    );
    return switch (h) {
      AsyncData<List<VaultItem>>(:final value) when value.isEmpty => note(
        'Nothing recorded yet.',
      ),
      AsyncData<List<VaultItem>>(:final value) => Container(
        key: const ValueKey<String>('lender_history'),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadii.lgAll,
        ),
        foregroundDecoration: AppDecorations.cardOutline,
        child: ClipRRect(
          borderRadius: AppRadii.lgAll,
          child: Material(
            color: AppColors.surface,
            child: Column(
              children: <Widget>[
                for (var i = 0; i < value.length; i++) ...<Widget>[
                  if (i > 0) const Divider(height: AppSizes.borderWidth),
                  VaultItemTile(
                    item: value[i],
                    onTap: value[i].reversible
                        ? () => unawaited(
                            VaultEntryPoints.reverse(context, value[i]),
                          )
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      AsyncError<List<VaultItem>>() => note("Couldn't load the history."),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Widget _actions(BuildContext context) {
    final id = state.lender.id;
    void open(VaultEntryType t) =>
        unawaited(showLenderEntrySheet(context, lenderId: id, type: t));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: FilledButton.icon(
                key: const ValueKey<String>('lender_record_interest'),
                onPressed: () => open(VaultEntryType.lenderInterestPaid),
                icon: const Icon(Icons.percent),
                label: const Text('Record interest'),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey<String>('lender_repay'),
                onPressed: () => open(VaultEntryType.lenderPrincipalRepaid),
                icon: const Icon(Icons.payments_outlined),
                label: const Text('Repay principal'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          key: const ValueKey<String>('lender_received'),
          onPressed: () => open(VaultEntryType.lenderReceived),
          icon: const Icon(Icons.south_west),
          label: const Text('Money received'),
        ),
      ],
    );
  }

  static Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Semantics(
      header: true,
      child: Text(t, style: AppTextStyles.headlineSm),
    ),
  );

  static Widget _row(String label, Money value, String key) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            style: AppTextStyles.bodyLg.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        MoneyText(value, key: ValueKey<String>('lender_total_$key')),
      ],
    ),
  );
}

class _PeriodRow extends StatelessWidget {
  const _PeriodRow({required this.row});

  final LenderPeriodRow row;

  @override
  Widget build(BuildContext context) {
    final p = row.period;
    final (StatusKind kind, IconData icon) = switch (row.status) {
      LenderPeriodStatus.paid => (StatusKind.collected, Icons.check),
      LenderPeriodStatus.partPaid => (StatusKind.upcoming, Icons.timelapse),
      LenderPeriodStatus.due => (
        StatusKind.overdue,
        Icons.warning_amber_outlined,
      ),
      LenderPeriodStatus.accruing => (StatusKind.info, Icons.schedule),
    };
    return Padding(
      key: ValueKey<String>('lender_period_${p.dueOn}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Due ${formatCivilDate(p.dueOn)}',
                  style: AppTextStyles.titleMdTabular,
                ),
                MoneyText(p.accrued),
                Text(
                  '${formatCivilDateDayMonth(p.accruesFrom)} – '
                  '${formatCivilDateDayMonth(p.to)} · '
                  '${lenderRateLabel(p.rateBps)}',
                  style: AppTextStyles.bodySmTabular.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: StatusPill(
              label: lenderPeriodStatusLabel(row),
              kind: kind,
              icon: icon,
              maxLines: 2,
            ),
          ),
        ],
      ),
    );
  }
}
