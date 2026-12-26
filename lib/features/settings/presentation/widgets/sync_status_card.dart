import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../attachments/application/attachment_providers.dart'
    show OutboxItemStatus, outboxItemsProvider;
import '../../application/settings_providers.dart';

/// Sync status of the ledger writes and of this device's attachment
/// outbox. In order of precedence: an upload failed (terracotta), offline
/// (amber), files waiting to upload (amber), changes waiting to sync
/// (amber), all synced (sage). The colour is always paired with an icon
/// and a label. With [onTap] (the More hub's sync row) the card is
/// tappable and shows a chevron.
class SyncStatusCard extends ConsumerWidget {
  const SyncStatusCard({this.onTap, super.key});

  final VoidCallback? onTap;

  /// "1 file waiting to upload" / "3 files waiting to upload".
  static String waitingLabel(int n) =>
      '${n == 1 ? '1 file' : '$n files'} waiting to upload';

  /// "1 upload failed · open the item to retry".
  static String failedLabel(int n) =>
      '${n == 1 ? '1 upload' : '$n uploads'} failed · open the item to retry';

  static const String _worksOffline = 'Works offline · syncs automatically';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(syncStatusProvider);
    final items =
        ref.watch(outboxItemsProvider).value ?? const <OutboxItemStatus>[];
    final failed = items.where((OutboxItemStatus i) => i.isFailed).length;
    final waiting = items.length - failed;
    final last = s.lastSyncedAt;

    final (
      String key,
      IconData icon,
      Color fg,
      Color bg,
      String title,
      String subtitle,
    ) = switch (s.phase) {
      _ when failed > 0 => (
        'sync_uploads_failed',
        Icons.error_outline,
        AppColors.overdue,
        AppColors.overdueTint,
        failedLabel(failed),
        waiting > 0 ? waitingLabel(waiting) : _worksOffline,
      ),
      SyncPhase.offline => (
        'sync_offline',
        Icons.cloud_off_outlined,
        AppColors.upcoming,
        AppColors.upcomingTint,
        'Offline · changes will sync',
        waiting > 0 ? waitingLabel(waiting) : _worksOffline,
      ),
      _ when waiting > 0 => (
        'sync_uploads_waiting',
        Icons.cloud_upload_outlined,
        AppColors.upcoming,
        AppColors.upcomingTint,
        waitingLabel(waiting),
        _worksOffline,
      ),
      SyncPhase.pending => (
        'sync_pending',
        Icons.cloud_upload_outlined,
        AppColors.upcoming,
        AppColors.upcomingTint,
        'Changes waiting to sync',
        _worksOffline,
      ),
      SyncPhase.synced => (
        'sync_synced',
        Icons.cloud_done_outlined,
        AppColors.collected,
        AppColors.collectedTint,
        'All changes synced',
        last == null ? _worksOffline : 'Last synced at ${_hhmm(last)}',
      ),
    };
    return AppCard(
      key: const ValueKey<String>('settings_sync'),
      onTap: onTap,
      child: Semantics(
        liveRegion: true,
        container: true,
        child: Row(
          children: <Widget>[
            Container(
              width: AppSizes.avatarMd,
              height: AppSizes.avatarMd,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: Icon(icon, color: fg, size: AppSizes.iconMd),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    key: ValueKey<String>(key),
                    style: AppTextStyles.titleMdTabular,
                  ),
                  Text(
                    subtitle,
                    style: AppTextStyles.bodyMdTabular.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null) ...<Widget>[
              const SizedBox(width: AppSpacing.xs),
              const Icon(Icons.chevron_right, color: AppColors.textSecondary),
            ],
          ],
        ),
      ),
    );
  }

  static String _hhmm(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
  }
}
