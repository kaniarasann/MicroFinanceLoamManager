import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/list_detail_layout.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../../../domain/ledger/lender_interest.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../application/lender_view.dart';
import '../../application/vault_providers.dart';
import '../widgets/lender_detail_view.dart';
import '../widgets/lender_edit_button.dart';
import '../widgets/lender_form_sheet.dart';
import '../widgets/lender_list_tile.dart';
import '../widgets/lender_summary_card.dart';

/// `/vault/lenders` and `/vault/lenders/:id` (owners only, see
/// `vaultRedirect`): capital lenders (Stitch V7 / V8).
///
/// - Compact and medium windows: `/vault/lenders` is the list ("Owed to
///   lenders", one card per lender, Add lender); a lender opens
///   `/vault/lenders/:id`, its detail as a full screen.
/// - Expanded windows: a `ListDetailLayout` (list 40 / detail 60); tapping
///   a lender selects it in place. `/vault/lenders/:id` starts with it
///   selected.
///
/// Figures come from `lenderStatesProvider` (D-2); nothing is computed
/// here. Forms open as bottom sheets (compact) or dialogs ≤ 560.
class LendersScreen extends ConsumerStatefulWidget {
  const LendersScreen({this.lenderId, super.key});

  /// The lender to show (from the route), or null for the list.
  final String? lenderId;

  @override
  ConsumerState<LendersScreen> createState() => _LendersScreenState();
}

class _LendersScreenState extends ConsumerState<LendersScreen> {
  String? _selected;

  Scaffold _plain(String title, Widget body, {List<Widget>? actions}) =>
      Scaffold(
        appBar: AppBar(title: Text(title), actions: actions),
        body: body,
      );

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(currentRoleProvider);
    if (role != Role.owner) {
      return _plain(
        'Lenders',
        role == null
            ? const Center(child: CircularProgressIndicator())
            : const EmptyState(
                key: ValueKey<String>('lenders_owner_only'),
                icon: Icons.lock_outline,
                title: 'Only owners can see lenders',
              ),
      );
    }
    final settings = ref.watch(vaultSettingsProvider);
    final states = ref.watch(lenderStatesProvider);
    if (settings.hasError || states.hasError) {
      return _plain(
        'Lenders',
        const EmptyState(
          key: ValueKey<String>('lenders_error'),
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load lenders",
          message: 'Check your access to this company and try again.',
        ),
      );
    }
    if (!settings.hasValue || !states.hasValue || states.isLoading) {
      return _plain(
        'Lenders',
        const Center(child: CircularProgressIndicator()),
      );
    }
    if (settings.value == null) {
      return _plain(
        'Lenders',
        const EmptyState(
          key: ValueKey<String>('lenders_no_vault'),
          icon: Icons.account_balance_outlined,
          title: 'Set up the Vault first',
          message: 'Lenders are part of the Vault.',
        ),
      );
    }
    final list = states.requireValue;
    final today = ref.watch(todayProvider);
    final size = WindowSize.of(context);
    final split = size.isExpanded;
    final routeId = widget.lenderId;
    final selectedId = split ? (_selected ?? routeId) : routeId;
    final selected = selectedId == null
        ? null
        : list.where((LenderState s) => s.lender.id == selectedId).firstOrNull;

    if (!split && routeId != null) {
      // Compact / medium: the lender's own screen.
      if (selected == null) {
        return _plain(
          'Lender',
          const EmptyState(
            key: ValueKey<String>('lender_not_found'),
            icon: Icons.person_search_outlined,
            title: 'Lender not found',
            message: 'It may not have synced to this phone yet.',
          ),
        );
      }
      return Scaffold(
        appBar: AppBar(
          title: Text(selected.lender.name),
          actions: <Widget>[
            LenderEditButton(lender: selected.lender),
            const SizedBox(width: AppSpacing.sm),
          ],
        ),
        body: _page(
          size,
          SingleChildScrollView(
            key: const ValueKey<String>('lender_detail_scroll'),
            padding: AppInsets.pageBody,
            child: LenderDetailView(state: selected, today: today),
          ),
        ),
      );
    }

    final listPane = SingleChildScrollView(
      key: const ValueKey<String>('lenders_list'),
      padding: AppInsets.pageBody,
      child: _list(list, today, split, selected?.lender.id),
    );
    final body = ListDetailLayout(
      list: listPane,
      detail: split && selected != null
          ? Padding(
              padding: const EdgeInsets.only(left: AppSpacing.md),
              child: SingleChildScrollView(
                key: const ValueKey<String>('lender_detail_pane'),
                padding: AppInsets.pageBody,
                child: LenderDetailView(
                  state: selected,
                  today: today,
                  showHeader: true,
                ),
              ),
            )
          : null,
      emptyDetail: const EmptyState(
        key: ValueKey<String>('lender_pick'),
        icon: Icons.handshake_outlined,
        title: 'Pick a lender',
        message: 'Their dues, periods and history show here.',
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Lenders')),
      body: _page(size, body),
    );
  }

  /// A pushed page outside AdaptiveScaffold: the breakpoint margin and
  /// the content cap, as on the Vault home.
  Widget _page(WindowSize size, Widget child) => SafeArea(
    top: false,
    bottom: false,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: WindowSize.maxContentWidth),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: size.margin),
          child: child,
        ),
      ),
    ),
  );

  Widget _list(
    List<LenderState> list,
    CivilDate today,
    bool split,
    String? selectedId,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      LenderSummaryCard(
        key: const ValueKey<String>('lenders_summary'),
        totals: lenderTotals(list, FinancialYear.of(today)),
        paidLabel: 'Interest paid this year',
      ),
      SectionHeader(
        title: 'Lenders',
        trailing: Text(
          '${list.length} total',
          style: AppTextStyles.bodyMdTabular.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ),
      if (list.isEmpty)
        const EmptyState(
          key: ValueKey<String>('lenders_empty'),
          icon: Icons.handshake_outlined,
          title: 'No lenders yet',
          message:
              'Add the people or firms you borrow capital from to track '
              'what you owe them and when interest is due.',
        )
      else
        for (final s in list) ...<Widget>[
          LenderListTile(
            state: s,
            today: today,
            selected: split && s.lender.id == selectedId,
            onTap: () => _open(s.lender.id, split),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      const SizedBox(height: AppSpacing.sm),
      FilledButton.icon(
        key: const ValueKey<String>('lenders_add'),
        onPressed: () => unawaited(showLenderFormSheet(context)),
        icon: const Icon(Icons.add),
        label: const Text('Add lender'),
      ),
    ],
  );

  void _open(String id, bool split) {
    if (split) {
      setState(() => _selected = id);
      return;
    }
    unawaited(context.push<void>(AppRoutes.vaultLender(id)));
  }
}
