import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/time/civil_date.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../../domain/models/models.dart';
import '../../../../domain/reports/report_range.dart' show istCivilDateOf;
import '../../application/interest_labels.dart';

/// "Owner actions": every rate change, waive, add-to-principal and defer
/// on an interest loan, newest first, with who / when / reason. An undone
/// action shows "Undone"; owners can undo the others ([onUndo]).
class InterestEventsCard extends StatelessWidget {
  const InterestEventsCard({required this.events, this.onUndo, super.key});

  final List<ContractEvent> events;

  /// Owner only; null hides every Undo button.
  final void Function(ContractEvent event)? onUndo;

  @override
  Widget build(BuildContext context) {
    final undone = <String, ContractEvent>{
      for (final e in events)
        if (e.type == ContractEventType.eventReversal &&
            e.reversesEventId != null)
          e.reversesEventId!: e,
    };
    final actions =
        events
            .where(
              (ContractEvent e) => e.type != ContractEventType.eventReversal,
            )
            .toList()
          ..sort(
            (ContractEvent a, ContractEvent b) =>
                b.clientRecordedAt.compareTo(a.clientRecordedAt),
          );
    if (actions.isEmpty) return const SizedBox.shrink();
    final secondary = AppTextStyles.bodySmTabular.copyWith(
      color: AppColors.textSecondary,
    );
    return AppCard(
      key: const ValueKey<String>('interest_events_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Text('Owner actions', style: AppTextStyles.headlineSm),
          for (final e in actions) ...<Widget>[
            const Divider(height: AppSpacing.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        contractEventLabel(e),
                        key: ValueKey<String>('event_label_${e.id}'),
                        style: AppTextStyles.bodyMdTabular,
                      ),
                      Text(
                        '${e.recordedByName} · '
                        '${formatCivilDate(istCivilDateOf(e.clientRecordedAt))}',
                        style: secondary,
                      ),
                      for (final t in <String?>[e.reason, e.note])
                        if (t != null && t.trim().isNotEmpty)
                          Text(t, style: secondary),
                      if (undone[e.id]?.reason case final String why
                          when why.trim().isNotEmpty)
                        Text('Undone: $why', style: secondary),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                if (undone.containsKey(e.id))
                  StatusPill(
                    key: ValueKey<String>('event_undone_${e.id}'),
                    label: 'Undone',
                    kind: StatusKind.neutral,
                    icon: Icons.undo,
                  )
                else if (onUndo != null)
                  TextButton(
                    key: ValueKey<String>('undo_event_${e.id}'),
                    onPressed: () => onUndo!(e),
                    child: const Text('Undo'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
