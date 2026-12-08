import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/models/enums.dart';

/// Chip labels in display order (Stitch 11a).
const List<(Frequency, String)> _options = <(Frequency, String)>[
  (Frequency.daily, 'Daily'),
  (Frequency.weekly, 'Weekly'),
  (Frequency.semiMonthly, 'Semi-monthly'),
  (Frequency.monthly, 'Monthly'),
  (Frequency.custom, 'Custom'),
];

/// "Frequency": Daily · Weekly · Semi-monthly · Monthly · Custom as
/// wrapping choice chips, so all five stay visible at 360dp and 1.3× text.
/// Used by both loan types (new, existing, rollover).
class FrequencyPicker extends StatelessWidget {
  const FrequencyPicker({
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final Frequency selected;
  final ValueChanged<Frequency> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Text(
        'Frequency',
        style: AppTextStyles.labelMd.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        key: const ValueKey<String>('frequency_toggle'),
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: <Widget>[
          for (final (f, label) in _options)
            ChoiceChip(
              key: ValueKey<String>('frequency_${f.name}'),
              label: Text(label),
              selected: f == selected,
              onSelected: (bool _) {
                if (f != selected) onChanged(f);
              },
            ),
        ],
      ),
    ],
  );
}
