import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../application/vault_exporter.dart';

/// The Vault home's sticky statement footer (Stitch V11): "Share CSV"
/// (secondary) and "Share PDF" (primary) for the FY shown. Both build the
/// statement from the data on this phone (offline too) and open the share
/// sheet. [busy] shows a progress bar and a spinner in that format's
/// button and disables both; a null [onExport] disables both.
///
/// Owner only: the Vault home shows it only to owners.
class VaultExportBar extends StatelessWidget {
  const VaultExportBar({
    required this.fy,
    required this.onExport,
    this.busy,
    this.maxWidth = double.infinity,
    super.key,
  });

  final FinancialYear fy;
  final ValueChanged<VaultExportFormat>? onExport;
  final VaultExportFormat? busy;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final enabled = onExport != null && busy == null;
    final current = busy;
    Widget label(VaultExportFormat f, IconData icon) => Row(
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
        Flexible(
          child: Text('Share ${f.label}', overflow: TextOverflow.ellipsis),
        ),
      ],
    );
    return DecoratedBox(
      key: const ValueKey<String>('vault_export_bar'),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Padding(
              padding: AppInsets.sheet,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (current != null) ...<Widget>[
                    LinearProgressIndicator(
                      key: const ValueKey<String>('vault_export_progress'),
                      semanticsLabel: 'Creating the ${current.label}',
                      color: AppColors.primary,
                      backgroundColor: AppColors.track,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  Text(
                    current == null
                        ? '${fy.label} statement · opens the share sheet'
                        : 'Creating the ${fy.label} ${current.label}…',
                    key: const ValueKey<String>('vault_export_status'),
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodySmTabular.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton(
                          key: const ValueKey<String>('vault_export_csv'),
                          onPressed: enabled
                              ? () => onExport!(VaultExportFormat.csv)
                              : null,
                          child: label(
                            VaultExportFormat.csv,
                            Icons.download_outlined,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey<String>('vault_export_pdf'),
                          onPressed: enabled
                              ? () => onExport!(VaultExportFormat.pdf)
                              : null,
                          child: label(
                            VaultExportFormat.pdf,
                            Icons.picture_as_pdf_outlined,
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
