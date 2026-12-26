import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/adaptive_sheet.dart';
import '../../../../domain/ledger/financial_year.dart';
import '../../application/vault_exporter.dart';
import '../vault_form_support.dart';
import 'vault_export_bar.dart';

/// Opens "Export statement" for [fy] (the Vault home's ⋮): a bottom sheet
/// on phones, a dialog (max 560) on wider windows.
Future<void> showVaultExportSheet(BuildContext context, FinancialYear fy) =>
    showAdaptiveSheet<void>(
      context,
      (BuildContext _) => VaultExportSheet(fy: fy),
    );

/// "Export statement" (H-1): Share CSV / Share PDF for [fy]. Each builds
/// the statement from the data on this phone (offline too) in a
/// background isolate (`compute`, via `vaultStatementExportProvider`) and
/// opens the share sheet. While one builds, a progress bar shows and both
/// buttons (and the close button) are disabled. A failure says so and the
/// sheet stays usable.
class VaultExportSheet extends ConsumerStatefulWidget {
  const VaultExportSheet({required this.fy, super.key});

  final FinancialYear fy;

  @override
  ConsumerState<VaultExportSheet> createState() => _VaultExportSheetState();
}

class _VaultExportSheetState extends ConsumerState<VaultExportSheet> {
  VaultExportFormat? _busy;

  Future<void> _export(VaultExportFormat format) async {
    setState(() => _busy = format);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(vaultStatementExportProvider).export(widget.fy, format);
    } on Object catch (e, st) {
      developer.log(
        'Vault statement export failed',
        name: 'vault',
        error: e,
        stackTrace: st,
      );
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            e is VaultStatementNotReady
                ? 'The Vault is still loading. Try again in a moment.'
                : "Couldn't create the ${format.label}. Try again.",
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Stay open while a statement builds (its result opens the share sheet).
    canPop: _busy == null,
    child: _body(),
  );

  Widget _body() => Column(
    key: const ValueKey<String>('vault_export_sheet'),
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      VaultSheetHeader(
        title: 'Export statement',
        subtitle: widget.fy.label,
        busy: _busy != null,
      ),
      const SizedBox(height: AppSpacing.md),
      VaultExportBar(
        fy: widget.fy,
        busy: _busy,
        framed: false,
        onExport: (VaultExportFormat f) => unawaited(_export(f)),
      ),
    ],
  );
}
