import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../domain/models/models.dart';

/// Field / Before / After for an edit. The old value is struck through and
/// grey, the new one primary; the column headers carry the meaning, so
/// colour is never the only signal. Missing values show "—".
class ActivityChangesTable extends StatelessWidget {
  const ActivityChangesTable({required this.changes, super.key});

  final List<ActivityChange> changes;

  @override
  Widget build(BuildContext context) {
    final header = AppTextStyles.labelMd.copyWith(
      color: AppColors.textSecondary,
    );
    Widget cell(String text, TextStyle style, {String? semantics}) => Padding(
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.sm,
        horizontal: AppSpacing.xs,
      ),
      child: Semantics(
        label: semantics,
        child: Text(text, style: style),
      ),
    );
    return Table(
      key: const ValueKey<String>('activity_changes_table'),
      columnWidths: const <int, TableColumnWidth>{
        0: FlexColumnWidth(2),
        1: FlexColumnWidth(3),
        2: FlexColumnWidth(3),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      border: const TableBorder(
        horizontalInside: BorderSide(color: AppColors.border),
      ),
      children: <TableRow>[
        TableRow(
          children: <Widget>[
            cell('Field', header),
            cell('Before', header),
            cell('After', header),
          ],
        ),
        for (final c in changes)
          TableRow(
            children: <Widget>[
              cell(c.field, AppTextStyles.bodyMd),
              cell(
                c.before ?? '—',
                AppTextStyles.bodyMdTabular.copyWith(
                  color: AppColors.textSecondary,
                  decoration: c.before == null
                      ? null
                      : TextDecoration.lineThrough,
                ),
                semantics: 'Before: ${c.before ?? 'empty'}',
              ),
              cell(
                c.after ?? '—',
                AppTextStyles.bodyMdTabular.copyWith(
                  color: AppColors.textPrimary,
                ),
                semantics: 'After: ${c.after ?? 'empty'}',
              ),
            ],
          ),
      ],
    );
  }
}
