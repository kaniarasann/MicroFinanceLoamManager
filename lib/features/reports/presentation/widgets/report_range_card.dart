import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/time/today_provider.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/segmented_toggle.dart';
import '../../../../domain/reports/report_range.dart';
import '../../../contracts/presentation/widgets/date_field.dart';
import '../../application/report_providers.dart';

/// "Date range": Today / This month / Last month / Custom, the From and To dates
/// (IST) and the span in days. Picking a date switches to Custom.
class ReportRangeCard extends ConsumerWidget {
  const ReportRangeCard({super.key});

  /// How far back the date pickers go.
  static const int yearsBack = 10;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(reportRangeControllerProvider);
    final controller = ref.read(reportRangeControllerProvider.notifier);
    final today = ref.watch(todayProvider);
    final first = CivilDate(today.year - yearsBack, 1, 1);
    final span = state.range?.days;

    return AppCard(
      padding: AppCardPadding.spacious,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Date range',
                    style: AppTextStyles.headlineSm.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
              if (span != null)
                Text(
                  span == 1 ? '1 day' : '$span days',
                  key: const ValueKey<String>('report_range_span'),
                  style: AppTextStyles.bodyMdTabular.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SegmentedToggle<ReportRangeKind>(
            key: const ValueKey<String>('report_range_toggle'),
            expand: true,
            scrollable: true,
            selected: state.kind,
            onChanged: controller.select,
            segments: const <ToggleSegment<ReportRangeKind>>[
              ToggleSegment<ReportRangeKind>(
                value: ReportRangeKind.today,
                label: 'Today',
              ),
              ToggleSegment<ReportRangeKind>(
                value: ReportRangeKind.thisMonth,
                label: 'This month',
              ),
              ToggleSegment<ReportRangeKind>(
                value: ReportRangeKind.lastMonth,
                label: 'Last month',
              ),
              ToggleSegment<ReportRangeKind>(
                value: ReportRangeKind.custom,
                label: 'Custom',
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          DateField(
            fieldKey: const ValueKey<String>('report_from'),
            label: 'From',
            value: state.from,
            first: first,
            last: today,
            onChanged: controller.setFrom,
          ),
          const SizedBox(height: AppSpacing.sm),
          DateField(
            fieldKey: const ValueKey<String>('report_to'),
            label: 'To',
            value: state.to,
            first: first,
            last: today,
            errorText: state.error,
            onChanged: controller.setTo,
          ),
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
                  'Today gives the daily collection report. Dates are in '
                  'IST, up to ${ReportRange.maxDays} days. '
                  "Ranges older than what's on this phone need internet.",
                  key: const ValueKey<String>('report_range_hint'),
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
