import 'package:flutter/material.dart';

import '../../../../core/phone/indian_phone.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../domain/models/models.dart';

/// The number to call / WhatsApp: [primaryE164] at once when the borrower
/// has no [others]; otherwise the user picks one in [BorrowerNumberPicker]
/// (bottom sheet on phones, dialog on wider windows). Null when dismissed.
Future<String?> pickBorrowerNumber(
  BuildContext context, {
  required String primaryE164,
  List<BorrowerPhone>? others,
  required String actionLabel,
}) async {
  final extras = others ?? const <BorrowerPhone>[];
  if (extras.isEmpty) return primaryE164;
  return showAdaptiveSheet<String>(
    context,
    (BuildContext _) => BorrowerNumberPicker(
      primaryE164: primaryE164,
      others: extras,
      actionLabel: actionLabel,
    ),
  );
}

/// "Main · +91 98450 12890" first, then each extra number with its label.
/// Pops the chosen E.164 number.
class BorrowerNumberPicker extends StatelessWidget {
  const BorrowerNumberPicker({
    required this.primaryE164,
    required this.others,
    required this.actionLabel,
    super.key,
  });

  final String primaryE164;
  final List<BorrowerPhone> others;

  /// "Call" or "WhatsApp" (the sheet title).
  final String actionLabel;

  /// Row text: `Shop · +91 98450 12890`, or just the number without a label.
  static String entryText(String e164, String? label) {
    final number = IndianPhone.format(e164);
    final l = label?.trim() ?? '';
    return l.isEmpty ? number : '$l · $number';
  }

  @override
  Widget build(BuildContext context) {
    final entries = <(String, String)>[
      (primaryE164, entryText(primaryE164, 'Main')),
      for (final p in others) (p.e164, entryText(p.e164, p.label)),
    ];
    return Column(
      key: const ValueKey<String>('number_picker'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text('$actionLabel which number?', style: AppTextStyles.headlineSm),
        const SizedBox(height: AppSpacing.md),
        for (var i = 0; i < entries.length; i++)
          ListTile(
            key: ValueKey<String>('number_pick_$i'),
            minTileHeight: AppSizes.minTouchTarget,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              i == 0 ? Icons.phone_outlined : Icons.phone_forwarded_outlined,
              color: AppColors.primary,
            ),
            title: Text(entries[i].$2, style: AppTextStyles.bodyLgTabular),
            onTap: () => Navigator.of(context).pop(entries[i].$1),
          ),
        const SizedBox(height: AppSpacing.sm),
        TextButton(
          key: const ValueKey<String>('number_picker_cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
