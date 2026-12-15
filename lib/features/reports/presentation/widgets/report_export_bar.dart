import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../data/report_format.dart';

/// The sticky footer: "Export Excel" (secondary) and "Export PDF"
/// (primary). Both open the Android share sheet. [busy] shows a spinner in
/// that format's button and disables both; a null [onExport] disables both
/// (no report yet).
class ReportExportBar extends StatelessWidget {
  const ReportExportBar({
    required this.onExport,
    this.busy,
    this.maxWidth = double.infinity,
    super.key,
  });

  final ValueChanged<ReportFormat>? onExport;
  final ReportFormat? busy;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final enabled = onExport != null && busy == null;
    Widget label(ReportFormat f, IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (busy == f)
          const SizedBox.square(
            dimension: AppSizes.iconSm,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          Icon(icon, size: AppSizes.iconMd),
        const SizedBox(width: AppSpacing.sm),
        Flexible(child: Text(text, overflow: TextOverflow.ellipsis)),
      ],
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        // heightFactor 1: as tall as the buttons, never the whole screen.
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Padding(
              padding: AppInsets.sheet,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (busy != null) ...<Widget>[
                    LinearProgressIndicator(
                      key: const ValueKey<String>('report_export_progress'),
                      semanticsLabel: busy == ReportFormat.pdf
                          ? 'Creating the PDF'
                          : 'Creating the Excel file',
                      color: AppColors.primary,
                      backgroundColor: AppColors.track,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  Text(
                    busy == null
                        ? 'Opens the Android share sheet · nothing is uploaded'
                        : busy == ReportFormat.pdf
                        ? 'Creating the PDF…'
                        : 'Creating the Excel file…',
                    key: const ValueKey<String>('report_export_status'),
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodySm.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton(
                          key: const ValueKey<String>('report_export_xlsx'),
                          onPressed: enabled
                              ? () => onExport!(ReportFormat.xlsx)
                              : null,
                          child: label(
                            ReportFormat.xlsx,
                            Icons.table_chart_outlined,
                            'Export Excel',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey<String>('report_export_pdf'),
                          onPressed: enabled
                              ? () => onExport!(ReportFormat.pdf)
                              : null,
                          child: label(
                            ReportFormat.pdf,
                            Icons.picture_as_pdf_outlined,
                            'Export PDF',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
