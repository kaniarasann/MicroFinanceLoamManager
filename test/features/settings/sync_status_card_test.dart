import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/features/attachments/application/attachment_providers.dart';
import 'package:nordic_ledger/features/settings/application/settings_providers.dart';
import 'package:nordic_ledger/features/settings/presentation/widgets/sync_status_card.dart';

/// A [SyncStatus] fixed at one state.
class _FixedSync extends SyncStatus {
  _FixedSync(this._state);

  final SyncState _state;

  @override
  SyncState build() => _state;
}

OutboxItemStatus _item(String id, OutboxPhase phase) =>
    OutboxItemStatus(attachmentId: id, cid: 'c1', phase: phase);

Future<void> _pump(
  WidgetTester tester, {
  required SyncState sync,
  List<OutboxItemStatus> items = const <OutboxItemStatus>[],
  double width = 400,
  double textScale = 1,
}) async {
  tester.view
    ..physicalSize = Size(width, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        syncStatusProvider.overrideWith(() => _FixedSync(sync)),
        outboxItemsProvider.overrideWith(
          (Ref ref) => Stream<List<OutboxItemStatus>>.value(items),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: SyncStatusCard(),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Finder _key(String k) => find.byKey(ValueKey<String>(k));

Icon _icon(WidgetTester tester) => tester.widget<Icon>(
  find.descendant(of: _key('settings_sync'), matching: find.byType(Icon)),
);

void main() {
  final syncedAt = DateTime(2026, 12, 3, 15, 5);
  final synced = SyncState(SyncPhase.synced, lastSyncedAt: syncedAt);

  testWidgets('empty outbox: all changes synced, sage', (tester) async {
    await _pump(tester, sync: synced);
    expect(_key('sync_synced'), findsOneWidget);
    expect(find.text('All changes synced'), findsOneWidget);
    expect(find.text('Last synced at 3:05 PM'), findsOneWidget);
    expect(_icon(tester).icon, Icons.cloud_done_outlined);
    expect(_icon(tester).color, AppColors.collected);
  });

  testWidgets('a queued file: waiting to upload, amber, never "synced"', (
    tester,
  ) async {
    await _pump(
      tester,
      sync: synced,
      items: <OutboxItemStatus>[_item('a1', OutboxPhase.waiting)],
    );
    expect(_key('sync_uploads_waiting'), findsOneWidget);
    expect(find.text('1 file waiting to upload'), findsOneWidget);
    expect(find.textContaining('All changes synced'), findsNothing);
    expect(find.textContaining('Last synced'), findsNothing);
    expect(_icon(tester).icon, Icons.cloud_upload_outlined);
    expect(_icon(tester).color, AppColors.upcoming);
  });

  testWidgets('uploading counts as waiting; plural copy', (tester) async {
    await _pump(
      tester,
      sync: synced,
      items: <OutboxItemStatus>[
        _item('a1', OutboxPhase.uploading),
        _item('a2', OutboxPhase.waiting),
      ],
    );
    expect(find.text('2 files waiting to upload'), findsOneWidget);
  });

  testWidgets('a failed upload wins: terracotta + error icon + label', (
    tester,
  ) async {
    await _pump(
      tester,
      sync: synced,
      items: <OutboxItemStatus>[
        _item('a1', OutboxPhase.failed),
        _item('a2', OutboxPhase.waiting),
      ],
    );
    expect(_key('sync_uploads_failed'), findsOneWidget);
    expect(
      find.text('1 upload failed · open the item to retry'),
      findsOneWidget,
    );
    expect(find.text('1 file waiting to upload'), findsOneWidget);
    expect(find.textContaining('All changes synced'), findsNothing);
    expect(_icon(tester).icon, Icons.error_outline);
    expect(_icon(tester).color, AppColors.overdue);
  });

  testWidgets('failed wins over offline; plural copy', (tester) async {
    await _pump(
      tester,
      sync: const SyncState(SyncPhase.offline),
      items: <OutboxItemStatus>[
        _item('a1', OutboxPhase.failed),
        _item('a2', OutboxPhase.failed),
      ],
    );
    expect(
      find.text('2 uploads failed · open the item to retry'),
      findsOneWidget,
    );
    expect(find.text('Works offline · syncs automatically'), findsOneWidget);
  });

  testWidgets('offline with a queued file names the file count', (
    tester,
  ) async {
    await _pump(
      tester,
      sync: const SyncState(SyncPhase.offline),
      items: <OutboxItemStatus>[_item('a1', OutboxPhase.waiting)],
    );
    expect(_key('sync_offline'), findsOneWidget);
    expect(find.text('Offline · changes will sync'), findsOneWidget);
    expect(find.text('1 file waiting to upload'), findsOneWidget);
  });

  testWidgets('pending ledger writes, no files', (tester) async {
    await _pump(tester, sync: const SyncState(SyncPhase.pending));
    expect(_key('sync_pending'), findsOneWidget);
    expect(find.text('Changes waiting to sync'), findsOneWidget);
  });

  testWidgets('failed copy survives 360 @ 1.3x', (tester) async {
    await _pump(
      tester,
      sync: synced,
      width: 360,
      textScale: 1.3,
      items: <OutboxItemStatus>[_item('a1', OutboxPhase.failed)],
    );
    expect(_key('sync_uploads_failed'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
