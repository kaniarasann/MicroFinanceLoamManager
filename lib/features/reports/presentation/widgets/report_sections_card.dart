import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/reports/report_model.dart';
import '../../../settings/presentation/widgets/settings_switch_tile.dart';
import '../../application/report_providers.dart';

/// "Sections": one switch per report section. Summary totals are always
/// included (locked on); the overdue snapshot is off by default.
class ReportSectionsCard extends ConsumerWidget {
  const ReportSectionsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(reportSectionsControllerProvider);
    final controller = ref.read(reportSectionsControllerProvider.notifier);
    final rows = <Widget>[];
    for (final s in ReportSection.values) {
      if (rows.isNotEmpty) {
        rows.add(const Divider(height: AppSizes.borderWidth));
      }
      final locked = s == ReportSection.summary;
      rows.add(
        SettingsSwitchTile(
          key: ValueKey<String>('report_section_${s.name}'),
          title: s.label,
          subtitle: locked ? 'Always included' : null,
          icon: locked ? Icons.lock_outline : null,
          value: locked || on.contains(s),
          onChanged: locked ? null : (bool v) => controller.set(s, on: v),
        ),
      );
    }
    return AppCard(
      padding: AppCardPadding.spacious,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Semantics(
                      header: true,
                      child: Text(
                        'Sections',
                        style: AppTextStyles.headlineSm.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    Text(
                      'What the report includes',
                      style: AppTextStyles.bodySm.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              StatusPill(label: '${on.length} selected', kind: StatusKind.info),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ...rows,
        ],
      ),
    );
  }
}
