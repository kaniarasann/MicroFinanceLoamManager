import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/phone/indian_phone.dart';
import '../../../../core/platform/contact_picker.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../domain/models/models.dart';
import '../../../borrowers/application/borrower_providers.dart';

/// Picks a borrower of the active company. Resolves to the borrower id, or
/// null when dismissed.
Future<String?> showBorrowerPicker(BuildContext context) =>
    showAdaptiveSheet<String>(
      context,
      (BuildContext _) => const BorrowerPickerSheet(),
    );

/// Searchable list (name or phone) of the company's borrowers.
class BorrowerPickerSheet extends ConsumerStatefulWidget {
  const BorrowerPickerSheet({super.key});

  /// Key of the search field's contacts button (tooltip
  /// "Search by a contact", as on Borrowers).
  static const Key searchContactKey = ValueKey<String>(
    'borrower_picker_search_contact',
  );

  @override
  ConsumerState<BorrowerPickerSheet> createState() =>
      _BorrowerPickerSheetState();
}

class _BorrowerPickerSheetState extends ConsumerState<BorrowerPickerSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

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
    setState(() => _query = text);
  }

  /// Picks a number from the system contacts and searches for it, as the
  /// Borrowers search does. A cancel does nothing; a failure shows a
  /// snackbar and leaves the search as it was.
  Future<void> _searchByContact() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final PickedContact? picked;
    try {
      picked = await ref.read(contactPickerProvider).pickPhone();
    } on Object {
      messenger?.showSnackBar(
        const SnackBar(content: Text(contactUnreadableMessage)),
      );
      return;
    }
    if (picked == null || !mounted) return;
    _setQuery(IndianPhone.pickedFieldText(picked.rawNumber));
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(borrowersProvider).value ?? const <Borrower>[];
    final matches = <Borrower>[
      for (final b in all)
        if (matchesBorrowerQuery(b, _query)) b,
    ];
    return Column(
      key: const ValueKey<String>('borrower_picker'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Text('Choose borrower', style: AppTextStyles.headlineSm),
        const SizedBox(height: AppSpacing.md),
        TextField(
          key: const ValueKey<String>('borrower_picker_search'),
          controller: _search,
          autofocus: true,
          onChanged: (String v) => setState(() => _query = v),
          style: AppTextStyles.bodyLgTabular,
          decoration: InputDecoration(
            hintText: 'Search name or phone',
            prefixIcon: const Icon(Icons.search),
            // Empty: search by a phone-book contact. Typed: clear.
            suffixIcon: _query.isEmpty
                ? IconButton(
                    key: BorrowerPickerSheet.searchContactKey,
                    tooltip: 'Search by a contact',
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
        const SizedBox(height: AppSpacing.sm),
        if (matches.isEmpty)
          Padding(
            padding: AppInsets.emptyState,
            child: Text(
              all.isEmpty ? 'No borrowers yet.' : 'No matching borrowers.',
              textAlign: TextAlign.center,
              style: AppTextStyles.bodyMd.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        for (final b in matches)
          ListTile(
            key: ValueKey<String>('pick_${b.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(b.name, style: AppTextStyles.titleMd),
            subtitle: Text(
              IndianPhone.format(b.phoneE164),
              style: AppTextStyles.bodySmTabular,
            ),
            onTap: () => Navigator.of(context).pop(b.id),
          ),
      ],
    );
  }
}
