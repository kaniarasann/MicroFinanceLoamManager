import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/kpi_tile.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/ledger/ledger.dart';

/// The business-wide portfolio KPIs of the owner-only Business overview:
/// Net disbursed, Sanctioned receivable and Total collected. [columns] is
/// 1 (a narrow side column), 2 or 3. Total overdue moved to the Today
/// strip's Overdue tile (both roles).
class KpiGrid extends StatelessWidget {
  const KpiGrid({required this.metrics, required this.columns, super.key});

  final PortfolioMetrics metrics;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final m = metrics;
    final loans = m.activeContractCount;
    final tiles = <Widget>[
      KpiTile(
        key: const ValueKey<String>('kpi_net_disbursed'),
        label: 'Net disbursed',
        value: m.totalNetDisbursed,
        caption: loans == 1 ? '1 active loan' : '$loans active loans',
      ),
      KpiTile(
        key: const ValueKey<String>('kpi_receivable'),
        label: 'Sanctioned receivable',
        value: m.sanctionedReceivable,
        caption: 'Outstanding on active loans',
      ),
      KpiTile(
        key: const ValueKey<String>('kpi_collected'),
        label: 'Total collected',
        value: m.totalCollected,
        valueKind: StatusKind.collected,
        caption: 'Cash received, net of reversals',
      ),
    ];
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += columns) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: AppSpacing.md));
      final cells = <Widget>[];
      for (var j = i; j < i + columns; j++) {
        if (cells.isNotEmpty) cells.add(const SizedBox(width: AppSpacing.md));
        // An empty cell keeps a short last row aligned with the grid.
        cells.add(
          Expanded(child: j < tiles.length ? tiles[j] : const SizedBox()),
        );
      }
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: cells,
          ),
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }
}
