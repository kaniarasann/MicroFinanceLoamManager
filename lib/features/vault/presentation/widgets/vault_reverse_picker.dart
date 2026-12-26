import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../application/vault_home_view.dart';
import '../vault_entry_points.dart';
import '../vault_form_support.dart';
import 'vault_item_tile.dart';

/// "Reverse an entry" (the Vault home's ⋮): lists [fy]'s Vault entries
/// that may still be reversed ([VaultItem.reversible]: not loan money, not
/// a reversal, not already reversed), newest first; picking one opens the
/// existing Reversal sheet (Task 8). The same rows reachable by tapping
/// them in the Year tab's entry list.
Future<void> showVaultReversePicker(
  BuildContext context,
  FinancialYear fy,
) async {
  final item = await showAdaptiveSheet<VaultItem>(
    context,
    (BuildContext _) => VaultReversePicker(fy: fy),
  );
  if (item == null || !context.mounted) return;
  await VaultEntryPoints.reverse(context, item);
}

/// The picker body; pops the chosen [VaultItem].
class VaultReversePicker extends ConsumerWidget {
  const VaultReversePicker({required this.fy, super.key});

  final FinancialYear fy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(vaultItemsListProvider(VaultItemsQuery(fy: fy)));
    final rows = async.value
        ?.where((VaultItem i) => i.reversible)
        .toList(growable: false);
    final Widget body;
    if (rows == null) {
      body = async.hasError
          ? const EmptyState(
              icon: Icons.cloud_off_outlined,
              title: "Couldn't load the entries",
            )
          : const VaultSheetLoading();
    } else if (rows.isEmpty) {
      body = const EmptyState(
        key: ValueKey<String>('vault_reverse_empty'),
        icon: Icons.undo,
        title: 'Nothing to reverse in this year',
        message: 'Loan money is reversed from the loan itself.',
      );
    } else {
      body = Container(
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
                  KeyedSubtree(
                    key: ValueKey<String>(
                      'vault_reverse_pick_${rows[i].sourceId}',
                    ),
                    child: VaultItemTile(
                      item: rows[i],
                      onTap: () => Navigator.of(context).pop(rows[i]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }
    return Column(
      key: const ValueKey<String>('vault_reverse_picker'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        VaultSheetHeader(
          title: 'Reverse an entry',
          subtitle: fy.label,
          busy: false,
        ),
        const SizedBox(height: AppSpacing.md),
        body,
      ],
    );
  }
}
