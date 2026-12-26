import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/money/inr_format.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/reports/report_model.dart';
import '../../../settings/presentation/widgets/settings_switch_tile.dart';
import '../../application/report_providers.dart';
import '../../data/report_tables.dart' show pdfItemisedRowLimit;

/// "Sections" (Stitch P6): one switch per report section. Summary totals
/// are always included (locked on); the overdue snapshot is off by
/// default. The Sprint 7 sections (Collections · itemised, Promises) are
/// marked "New" and on by default ([ReportSection.recommended]).
class ReportSectionsCard extends ConsumerWidget {
  const ReportSectionsCard({super.key});

  /// The line under a section's title, or null.
  static String? subtitleOf(ReportSection s) => switch (s) {
    ReportSection.summary => 'Always included',
    ReportSection.collectionsItemised =>
      'Every payment and reversal with time, ref and phone; subtotal per day',
    ReportSection.promises => 'Promises recorded in the range, with outcome',
    ReportSection.overdue => 'Promised dues listed separately',
    _ => null,
  };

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
          padding: AppInsets.listRow,
          title: s.label,
          subtitle: subtitleOf(s),
          icon: locked ? Icons.lock_outline : null,
          value: locked || on.contains(s),
          onChanged: locked ? null : (bool v) => controller.set(s, on: v),
          extra: ReportSection.added.contains(s)
              ? Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: StatusPill(
                    key: ValueKey<String>('report_section_new_${s.name}'),
                    label: 'New',
                    kind: StatusKind.info,
                    icon: Icons.auto_awesome_outlined,
                  ),
                )
              : null,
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
              StatusPill(
                key: const ValueKey<String>('report_sections_count'),
                label: '${on.length} selected',
                kind: StatusKind.info,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ...rows,
          const SizedBox(height: AppSpacing.sm),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.info_outline,
                size: AppSizes.iconSm,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'PDF includes charts and lists up to '
                  '${groupIndianDigits(pdfItemisedRowLimit)} itemised '
                  'entries. Excel has one sheet per section, plus the chart '
                  'figures.',
                  key: const ValueKey<String>('report_sections_formats'),
                  style: AppTextStyles.bodySm.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
