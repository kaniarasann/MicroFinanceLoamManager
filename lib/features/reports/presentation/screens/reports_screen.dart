import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_breakpoints.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/clock_provider.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../../domain/models/enums.dart';
import '../../../../domain/reports/report_model.dart';
import '../../../company/application/company_providers.dart';
import '../../application/report_providers.dart';
import '../../data/report_format.dart';
import '../widgets/report_export_bar.dart';
import '../widgets/report_preview_card.dart';
import '../widgets/report_range_card.dart';
import '../widgets/report_sections_card.dart';

/// Reports (owner only; Stitch "Reports"): pick a range and sections,
/// preview the totals, export PDF or Excel through the share sheet.
///
/// Compact: one column with a sticky export footer. Expanded: controls (5)
/// beside the preview (7). Collectors see a notice; the route also
/// redirects them away.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  static const String offlineMessage =
      "You're offline. Showing data saved on this phone, which may be "
      'incomplete for older dates.';

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportFormat? _busy;

  Future<void> _export(ReportModel model, ReportFormat format) async {
    setState(() => _busy = format);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final now = ref.read(clockProvider).nowIst();
      await ref
          .read(reportExporterProvider)
          .export(
            model.withMeta(
              ReportMeta(
                companyName: model.meta.companyName,
                generatedBy: model.meta.generatedBy,
                generatedAt: now,
              ),
            ),
            format,
          );
    } on Object catch (e, st) {
      developer.log(
        'Report export failed',
        name: 'reports',
        error: e,
        stackTrace: st,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            format == ReportFormat.pdf
                ? "Couldn't create the PDF. Try again."
                : "Couldn't create the Excel file. Try again.",
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(currentRoleProvider);
    if (role != Role.owner) {
      return Scaffold(
        key: const ValueKey<String>('reports_screen'),
        appBar: AppBar(title: const Text('Reports')),
        body: const EmptyState(
          icon: Icons.lock_outline,
          title: 'Only owners can view reports',
        ),
      );
    }

    final window = WindowSize.of(context);
    final preview = ref.watch(reportPreviewProvider);
    final rangeError = ref.watch(reportRangeControllerProvider).error;
    final model = preview?.value;
    final incomplete = model != null && !model.complete;

    final Widget previewPane = switch (preview) {
      null => _Message(
        icon: Icons.event_busy_outlined,
        text: rangeError ?? 'Pick a date range.',
      ),
      AsyncValue<ReportModel>(:final value?) => ReportPreviewCard(model: value),
      AsyncValue<ReportModel>(hasError: true) => _Message(
        icon: Icons.error_outline,
        text: "Couldn't load the report. Check your connection and try again.",
        action: TextButton(
          key: const ValueKey<String>('report_retry'),
          onPressed: () {
            final range = ref.read(reportRangeControllerProvider).range;
            if (range != null) ref.invalidate(reportDataProvider(range));
          },
          child: const Text('Try again'),
        ),
      ),
      _ => const _Loading(),
    };

    const controls = <Widget>[
      ReportRangeCard(),
      SizedBox(height: AppSpacing.md),
      ReportSectionsCard(),
    ];

    final Widget body;
    if (window.isExpanded) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: controls,
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(flex: 7, child: previewPane),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ...controls,
          const SizedBox(height: AppSpacing.md),
          previewPane,
        ],
      );
    }

    return Scaffold(
      key: const ValueKey<String>('reports_screen'),
      appBar: AppBar(title: const Text('Reports')),
      bottomNavigationBar: ReportExportBar(
        maxWidth: WindowSize.maxContentWidth,
        busy: _busy,
        onExport: model == null
            ? null
            : (ReportFormat f) => unawaited(_export(model, f)),
      ),
      body: Column(
        children: <Widget>[
          if (incomplete)
            const OfflineBanner(
              key: ValueKey<String>('report_offline_banner'),
              message: ReportsScreen.offlineMessage,
            ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                window.margin,
                AppSpacing.md,
                window.margin,
                AppSpacing.xl,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: WindowSize.maxContentWidth,
                  ),
                  child: body,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const AppCard(
    padding: AppCardPadding.spacious,
    child: Center(
      child: CircularProgressIndicator(semanticsLabel: 'Loading report'),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: AppCardPadding.spacious,
    child: Column(
      children: <Widget>[
        Icon(icon, color: AppColors.textSecondary, size: AppSizes.iconLg),
        const SizedBox(height: AppSpacing.sm),
        Text(
          text,
          key: const ValueKey<String>('report_message'),
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyMd.copyWith(color: AppColors.textSecondary),
        ),
        ?action,
      ],
    ),
  );
}
