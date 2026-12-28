import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../domain/activity/activity_builder.dart'
    show vaultAccountLabel;
import '../../../../domain/models/models.dart';
import '../../application/vault_home_view.dart';
import 'vault_item_tile.dart';

/// "Entries": the account and type filters and the itemised list of the
/// selected FY (Vault entries and counting loan money), newest first.
class VaultEntriesSection extends ConsumerWidget {
  const VaultEntriesSection({
    required this.query,
    required this.accounts,
    required this.onAccountChanged,
    required this.onFilterChanged,
    required this.onTapItem,
    super.key,
  });

  final VaultItemsQuery query;

  /// The accounts the account filter offers.
  final List<VaultAccount> accounts;
  final ValueChanged<String?> onAccountChanged;
  final ValueChanged<VaultItemFilter> onFilterChanged;
  final ValueChanged<VaultItem> onTapItem;

  static const String _allAccounts = '';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(vaultItemsListProvider(query));
    String accountName(String? id) {
      for (final a in accounts) {
        if (a.id == id) return vaultAccountLabel(a);
      }
      return 'All accounts';
    }

    final filters = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: <Widget>[
        _MenuChip<String>(
          key: const ValueKey<String>('vault_filter_account'),
          label: accountName(query.accountId),
          active: query.accountId != null,
          tooltip: 'Account',
          values: <(String, String)>[
            (_allAccounts, 'All accounts'),
            for (final a in accounts) (a.id, vaultAccountLabel(a)),
          ],
          itemKey: (String v) =>
              'vault_filter_account_${v.isEmpty ? 'all' : v}',
          onSelected: (String v) =>
              onAccountChanged(v == _allAccounts ? null : v),
        ),
        _MenuChip<VaultItemFilter>(
          key: const ValueKey<String>('vault_filter_type'),
          label: query.filter.label,
          active: query.filter != VaultItemFilter.all,
          tooltip: 'Type',
          values: <(VaultItemFilter, String)>[
            for (final f in VaultItemFilter.values) (f, f.label),
          ],
          itemKey: (VaultItemFilter f) => 'vault_filter_type_${f.name}',
          onSelected: onFilterChanged,
        ),
      ],
    );

    final Widget list;
    final rows = items.value;
    if (rows == null) {
      list = items.hasError
          ? const EmptyState(
              key: ValueKey<String>('vault_items_error'),
              icon: Icons.cloud_off_outlined,
              title: "Couldn't load the entries",
            )
          : const Padding(
              padding: EdgeInsets.all(AppSpacing.xl),
              child: Center(child: CircularProgressIndicator()),
            );
    } else if (rows.isEmpty) {
      final filtered =
          query.accountId != null || query.filter != VaultItemFilter.all;
      list = EmptyState(
        key: const ValueKey<String>('vault_items_empty'),
        icon: Icons.receipt_long_outlined,
        title: filtered
            ? 'No entries match these filters'
            : 'No entries in this year yet',
        message: filtered
            ? null
            : 'Money in and out, loan payouts and collections appear here.',
      );
    } else {
      list = Container(
        key: const ValueKey<String>('vault_items'),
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
                for (var i = 0; i < rows.length; i++) ...<Widget>[
                  if (i > 0) const Divider(height: AppSizes.borderWidth),
                  VaultItemTile(item: rows[i], onTap: () => onTapItem(rows[i])),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SectionHeader(title: 'Entries'),
        filters,
        const SizedBox(height: AppSpacing.md),
        list,
      ],
    );
  }
}

/// A filter pill that opens a menu of [values].
class _MenuChip<T> extends StatelessWidget {
  const _MenuChip({
    required this.label,
    required this.active,
    required this.tooltip,
    required this.values,
    required this.itemKey,
    required this.onSelected,
    super.key,
  });

  final String label;
  final bool active;
  final String tooltip;
  final List<(T, String)> values;
  final String Function(T) itemKey;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final fg = active ? AppColors.onPrimary : AppColors.textPrimary;
    return PopupMenuButton<T>(
      tooltip: tooltip,
      onSelected: onSelected,
      itemBuilder: (BuildContext context) => <PopupMenuEntry<T>>[
        for (final (v, l) in values)
          PopupMenuItem<T>(
            key: ValueKey<String>(itemKey(v)),
            value: v,
            child: Text(l, style: AppTextStyles.bodyLgTabular),
          ),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: active ? AppColors.primary : AppColors.surface,
            borderRadius: AppRadii.fullAll,
            border: Border.all(
              color: active ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Padding(
            padding: AppInsets.segment,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.labelLgTabular.copyWith(color: fg),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Icon(Icons.expand_more, size: AppSizes.iconSm, color: fg),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
