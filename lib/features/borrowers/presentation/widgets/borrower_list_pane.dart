import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/phone/indian_phone.dart';
import '../../../../core/platform/contact_picker.dart';
import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../domain/models/models.dart';
import '../../../company/application/company_providers.dart';
import '../../application/borrower_providers.dart';
import 'borrower_row.dart';

/// Borrower list: title, "+ Add borrower" (owner only), the "Search name or
/// phone" field, filter chips and the rows.
class BorrowerListPane extends ConsumerStatefulWidget {
  const BorrowerListPane({
    required this.onSelect,
    required this.onAdd,
    this.selectedId,
    super.key,
  });

  final ValueChanged<String> onSelect;
  final VoidCallback onAdd;
  final String? selectedId;

  /// Key and tooltip of the search field's contacts button.
  static const Key searchContactKey = ValueKey<String>(
    'borrowers_search_contact',
  );
  static const String searchContactLabel = 'Search by a contact';

  @override
  ConsumerState<BorrowerListPane> createState() => _BorrowerListPaneState();
}

class _BorrowerListPaneState extends ConsumerState<BorrowerListPane> {
  late final TextEditingController _search;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(
      text: ref.read(borrowerQueryStateProvider).text,
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String text) {
    _search.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    ref.read(borrowerQueryStateProvider.notifier).setText(text);
  }

  /// Picks a number from the system contacts and searches for it (the
  /// primary and other phones match by digits). A cancel does nothing; a
  /// failure shows a snackbar and leaves the search as it was.
  ///
  /// A pick that outlasts the auto-lock lands after this screen is gone
  /// (the lock replaced it). The search state is app-wide (keepAlive), so
  /// it is captured first and the number still lands in it: Borrowers opens
  /// already searched after the unlock.
  Future<void> _searchByContact() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final query = ref.read(borrowerQueryStateProvider.notifier);
    final PickedContact? picked;
    try {
      picked = await ref.read(contactPickerProvider).pickPhone();
    } on Object {
      messenger?.showSnackBar(
        const SnackBar(content: Text(contactUnreadableMessage)),
      );
      return;
    }
    if (picked == null) return;
    final text = IndianPhone.pickedFieldText(picked.rawNumber);
    if (mounted) {
      _setQuery(text);
    } else {
      query.setText(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOwner = ref.watch(currentRoleProvider) == Role.owner;
    final query = ref.watch(borrowerQueryStateProvider);
    final all = ref.watch(borrowersProvider);
    final results = ref.watch(borrowerSearchProvider);
    final margin = WindowSize.of(context).margin;
    final hasAny = (all.value ?? const <Borrower>[]).isNotEmpty;

    // The rows, or a state that fills the rest of the pane.
    final Widget body;
    if (results.hasValue && !hasAny) {
      body = EmptyState(
        key: const ValueKey<String>('borrowers_empty'),
        icon: Icons.people_outline,
        title: isOwner ? 'Add your first borrower' : 'No borrowers yet',
        message: isOwner
            ? 'Save a borrower to start lending to them.'
            : 'Borrowers added by an owner appear here.',
        action: isOwner
            ? FilledButton.icon(
                key: const ValueKey<String>('borrowers_empty_add'),
                onPressed: widget.onAdd,
                icon: const Icon(Icons.add),
                label: const Text('Add borrower'),
              )
            : null,
      );
    } else if (results.hasValue) {
      final items = results.requireValue;
      body = items.isEmpty
          ? const EmptyState(
              key: ValueKey<String>('borrowers_no_match'),
              icon: Icons.search_off,
              title: 'No matching borrowers',
              message: 'Try another name, number or filter.',
            )
          : SliverPadding(
              key: const ValueKey<String>('borrowers_list'),
              padding: EdgeInsets.fromLTRB(
                margin,
                AppSpacing.xs,
                margin,
                AppSpacing.xl,
              ),
              sliver: SliverList.separated(
                itemCount: items.length,
                separatorBuilder: (BuildContext _, int _) =>
                    const SizedBox(height: AppSpacing.sm),
                itemBuilder: (BuildContext context, int i) {
                  final item = items[i];
                  return BorrowerRow(
                    key: ValueKey<String>('borrower_row_${item.borrower.id}'),
                    item: item,
                    selected: item.borrower.id == widget.selectedId,
                    onTap: () => widget.onSelect(item.borrower.id),
                  );
                },
              ),
            );
    } else if (results.hasError) {
      body = const EmptyState(
        icon: Icons.cloud_off_outlined,
        title: "Borrowers can't be loaded right now",
        message: 'Check your connection and try again.',
      );
    } else {
      body = const Center(child: CircularProgressIndicator());
    }

    // One scroll view (header, search and chips scroll with the rows), so
    // a short window — a phone in landscape, 1.3x text — never overflows.
    return CustomScrollView(
      key: const ValueKey<String>('borrowers_scroll'),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(margin, AppSpacing.md, margin, 0),
            // Wraps the button under the title when a narrow pane (or 1.3x
            // text) cannot fit both on one line.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: <Widget>[
                const Text('Borrowers', style: AppTextStyles.headlineSm),
                if (isOwner)
                  FilledButton.icon(
                    key: const ValueKey<String>('borrowers_add'),
                    onPressed: widget.onAdd,
                    icon: const Icon(Icons.add),
                    label: const Text('Add borrower'),
                  ),
              ],
            ),
          ),
        ),
        if (hasAny) ...<Widget>[
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(margin, AppSpacing.md, margin, 0),
              child: TextField(
                key: const ValueKey<String>('borrowers_search'),
                controller: _search,
                textInputAction: TextInputAction.search,
                onChanged: ref
                    .read(borrowerQueryStateProvider.notifier)
                    .setText,
                style: AppTextStyles.bodyLgTabular,
                decoration: InputDecoration(
                  hintText: 'Search name or phone',
                  prefixIcon: const Icon(Icons.search),
                  // Empty: search by a phone-book contact. Typed: clear.
                  suffixIcon: query.text.isEmpty
                      ? IconButton(
                          key: BorrowerListPane.searchContactKey,
                          tooltip: BorrowerListPane.searchContactLabel,
                          icon: const Icon(Icons.contacts_outlined),
                          onPressed: _searchByContact,
                        )
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () => _setQuery(''),
                        ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(
                margin,
                AppSpacing.sm,
                margin,
                AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  for (final f in BorrowerFilter.values) ...<Widget>[
                    ChoiceChip(
                      key: ValueKey<String>('filter_${f.name}'),
                      label: Text(f.label),
                      selected: query.filter == f,
                      onSelected: (bool _) => ref
                          .read(borrowerQueryStateProvider.notifier)
                          .setFilter(f),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                  ],
                ],
              ),
            ),
          ),
        ],
        if (body is SliverPadding)
          body
        else
          SliverFillRemaining(hasScrollBody: false, child: body),
      ],
    );
  }
}
