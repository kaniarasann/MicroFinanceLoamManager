// Sprint 10c Task 37: the attachment UI. The picker sheet (3 sources,
// caption, Aadhaar hint, inline validation), the strip / tile / status
// pill / count badge, open (viewer, PDF app, "Available when online"),
// share, the owner-only remove dialog, and the integrations: Record
// Payment, the contract ledger rows and section, and the borrower profile.
import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/sync/attachment_outbox.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/core/widgets/status_pill.dart';
import 'package:nordic_ledger/domain/attachments/attachment_rules.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/activity/presentation/activity_visuals.dart';
import 'package:nordic_ledger/features/attachments/application/attachment_providers.dart';
import 'package:nordic_ledger/features/attachments/data/image_compressor.dart';
import 'package:nordic_ledger/features/attachments/presentation/attachment_copy.dart';
import 'package:nordic_ledger/features/attachments/presentation/widgets/attachment_count_badge.dart';
import 'package:nordic_ledger/features/attachments/presentation/widgets/attachment_status_pill.dart';
import 'package:nordic_ledger/features/attachments/presentation/widgets/attachment_strip.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_profile_view.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';

import '../../core/sync/outbox_test_support.dart';
import '../borrowers/profile_test_helpers.dart';
import '../contracts/contract_test_support.dart';
import '../contracts/contract_widget_harness.dart' show pumpContracts;
import '../contracts/loan_detail_test_helpers.dart';
import '../payments/payment_widget_harness.dart';

const String kOtherUid = 'uid-collector';

/// Scripted [AttachmentActions]: no file I/O, no Firestore. It delegates to
/// [ActionLog] so a test can script it before the provider is first read.
final class FakeAttachmentActions extends AttachmentActions {
  FakeAttachmentActions(super.ref, this.log);

  final ActionLog log;

  @override
  Future<PreparedAttachment> prepare(
    PickedAttachmentFile file, {
    String? caption,
    int activeCount = 0,
  }) => log.prepare(file);

  @override
  Future<void> discardPrepared(Iterable<PreparedAttachment> files) =>
      log.discardPrepared(files);

  @override
  Future<WriteOutcome> add({
    required AttachmentParent parent,
    required List<PreparedAttachment> files,
    required int activeCount,
  }) => log.add(parent: parent, files: files);

  @override
  Future<WriteOutcome> remove({
    required Attachment attachment,
    Contract? contract,
    Borrower? borrower,
    String? reason,
  }) => log.remove(attachment: attachment, reason: reason);

  @override
  Future<void> retry(String attachmentId) async =>
      log.retried.add(attachmentId);

  @override
  Future<AttachmentFileResult> open(Attachment attachment) =>
      log.open(attachment);

  @override
  Future<File?> localFile(Attachment attachment) async => null;
}

final class ActionLog {
  ValidationFailure? prepareError;
  AttachmentFileResult openResult = const AttachmentFileMissing(
    AttachmentFileUnavailable.offline,
  );
  final List<PickedAttachmentFile> preparedFrom = <PickedAttachmentFile>[];
  final List<PreparedAttachment> discarded = <PreparedAttachment>[];
  final List<({AttachmentParent parent, List<PreparedAttachment> files})>
  added = <({AttachmentParent parent, List<PreparedAttachment> files})>[];
  final List<({Attachment attachment, String? reason})> removed =
      <({Attachment attachment, String? reason})>[];
  final List<String> retried = <String>[];
  final List<Attachment> opened = <Attachment>[];

  Future<PreparedAttachment> prepare(PickedAttachmentFile file) async {
    final e = prepareError;
    if (e != null) throw e;
    preparedFrom.add(file);
    final pdf = file.source == AttachmentSource.pdf;
    return PreparedAttachment(
      id: 'prep-${preparedFrom.length}',
      localPath: file.path,
      kind: pdf ? AttachmentKind.pdf : AttachmentKind.image,
      fileName: pdf ? file.name! : 'Photo 2026-12-02 14:05.jpg',
      sizeBytes: 245760,
      ownsFile: !pdf,
    );
  }

  Future<void> discardPrepared(Iterable<PreparedAttachment> files) async =>
      discarded.addAll(files);

  Future<WriteOutcome> add({
    required AttachmentParent parent,
    required List<PreparedAttachment> files,
  }) async {
    added.add((parent: parent, files: files));
    return WriteOutcome.synced;
  }

  Future<WriteOutcome> remove({
    required Attachment attachment,
    String? reason,
  }) async {
    removed.add((attachment: attachment, reason: reason));
    return WriteOutcome.synced;
  }

  Future<AttachmentFileResult> open(Attachment attachment) async {
    opened.add(attachment);
    return openResult;
  }
}

final class FakeSourcePicker implements AttachmentSourcePicker {
  /// The next file per source (null = cancelled).
  final Map<AttachmentSource, PickedAttachmentFile?> next =
      <AttachmentSource, PickedAttachmentFile?>{
        AttachmentSource.camera: const PickedAttachmentFile(
          path: '/tmp/cam.jpg',
          source: AttachmentSource.camera,
          mimeType: 'image/jpeg',
        ),
        AttachmentSource.gallery: const PickedAttachmentFile(
          path: '/tmp/IMG_1.heic',
          source: AttachmentSource.gallery,
          name: 'IMG_1.heic',
        ),
        AttachmentSource.pdf: const PickedAttachmentFile(
          path: '/tmp/statement.pdf',
          source: AttachmentSource.pdf,
          name: 'statement.pdf',
          mimeType: 'application/pdf',
        ),
      };
  final List<AttachmentSource> calls = <AttachmentSource>[];

  @override
  Future<PickedAttachmentFile?> pick(AttachmentSource source) async {
    calls.add(source);
    return next[source];
  }
}

final class FakeLauncher implements AttachmentLauncher {
  bool pdfOpens = true;
  final List<String> openedPdfs = <String>[];
  final List<String> shared = <String>[];

  @override
  Future<bool> openPdf(File file, Attachment attachment) async {
    openedPdfs.add(attachment.id);
    return pdfOpens;
  }

  @override
  Future<void> share(File file, Attachment attachment) async =>
      shared.add(attachment.id);
}

final class Fakes {
  final ActionLog actions = ActionLog();
  final FakeSourcePicker picker = FakeSourcePicker();
  final FakeLauncher launcher = FakeLauncher();

  List<Override> overrides({
    List<OutboxItemStatus> queued = const <OutboxItemStatus>[],
  }) => <Override>[
    attachmentActionsProvider.overrideWith(
      (Ref ref) => FakeAttachmentActions(ref, actions),
    ),
    attachmentSourcePickerProvider.overrideWithValue(picker),
    attachmentLauncherProvider.overrideWithValue(launcher),
    outboxItemsProvider.overrideWith(
      (Ref ref) => Stream<List<OutboxItemStatus>>.value(queued),
    ),
  ];
}

final Contract kContract = contractFor(
  'b1',
  'c1',
  loanNo: 4,
  sanctionedRs: 100000,
  installmentRs: 10000,
  firstDue: d(2023, 10, 31),
);
final Borrower kBorrower = anita();

Attachment att(
  String id, {
  AttachmentParentKind parentKind = AttachmentParentKind.contract,
  String parentId = 'c1',
  AttachmentKind kind = AttachmentKind.image,
  AttachmentStatus status = AttachmentStatus.uploaded,
  String createdBy = kOwnerUid,
  String createdByName = 'Ravi',
  String? caption,
  String? fileName,
}) => Attachment(
  id: id,
  parentKind: parentKind,
  parentId: parentId,
  contractId: parentKind == AttachmentParentKind.borrower ? null : 'c1',
  borrowerId: 'b1',
  txId: parentKind == AttachmentParentKind.transaction ? parentId : null,
  kind: kind,
  contentType: kind == AttachmentKind.pdf ? 'application/pdf' : 'image/jpeg',
  fileName:
      fileName ??
      (kind == AttachmentKind.pdf
          ? 'statement.pdf'
          : 'Photo 2023-12-02 14:05.jpg'),
  sizeBytes: 245760,
  caption: caption,
  storagePath: 'companies/$kCid/attachments/$id',
  status: status,
  createdBy: createdBy,
  createdByName: createdByName,
  clientCreatedAt: DateTime.utc(2023, 12, 2, 8, 35),
  deviceId: 'dev-1',
);

/// Pumps an [AttachmentStrip] alone at [width] (dp) and [textScale].
Future<Fakes> pumpStrip(
  WidgetTester tester, {
  required List<Attachment> items,
  AttachmentParent? parent,
  double width = 400,
  double textScale = 1,
  Role role = Role.owner,
  List<OutboxItemStatus> queued = const <OutboxItemStatus>[],
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1400);
  addTearDown(tester.view.reset);
  final f = Fakes();
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        currentRoleProvider.overrideWithValue(role),
        currentUidProvider.overrideWithValue(
          role == Role.owner ? kOwnerUid : kOtherUid,
        ),
        ...f.overrides(queued: queued),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (BuildContext c, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: <Widget>[
              AttachmentStrip(
                attachments: items,
                parent: parent ?? AttachmentParent.contract(kContract),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return f;
}

Future<void> tap(WidgetTester tester, String key) async {
  final f = find.byKey(k(key));
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Every [StatusPill] on screen carries an icon and a label.
void expectPillsNeverColourOnly(WidgetTester tester) {
  for (final p in tester.widgetList<StatusPill>(find.byType(StatusPill))) {
    expect(p.icon, isNotNull, reason: '${p.label} has no icon');
    expect(p.label.trim(), isNotEmpty);
  }
}

void main() {
  group('add flow per source (picker sheet)', () {
    for (final width in <double>[400, 1200]) {
      for (final source in AttachmentSource.values) {
        testWidgets('${source.name} @${width.toInt()}', (WidgetTester t) async {
          final f = await pumpStrip(
            t,
            items: const <Attachment>[],
            width: width,
          );
          expect(find.byKey(k('attachment_none')), findsOneWidget);
          await tap(t, 'attachment_add');
          expect(find.byKey(k('attachment_picker_sheet')), findsOneWidget);
          // Bottom sheet on phones, dialog on wider windows.
          expect(find.byType(Dialog), width < 600 ? findsNothing : findsOne);
          // Not a borrower: no Aadhaar hint.
          expect(find.byKey(k('attachment_aadhaar_hint')), findsNothing);
          expect(
            t
                .widget<FilledButton>(find.byKey(k('attachment_confirm')))
                .onPressed,
            isNull,
          );
          await tap(t, 'attachment_source_${source.name}');
          expect(f.picker.calls, <AttachmentSource>[source]);
          expect(find.byKey(k('attachment_picked_file')), findsOneWidget);
          await t.enterText(find.byKey(k('attachment_caption')), ' Receipt ');
          await t.pumpAndSettle();
          await tap(t, 'attachment_confirm');
          expect(find.byKey(k('attachment_picker_sheet')), findsNothing);
          expect(f.actions.added, hasLength(1));
          final add = f.actions.added.single;
          expect(add.parent.kind, AttachmentParentKind.contract);
          expect(add.files.single.caption, 'Receipt');
          expect(
            add.files.single.kind,
            source == AttachmentSource.pdf
                ? AttachmentKind.pdf
                : AttachmentKind.image,
          );
          expect(f.actions.discarded, isEmpty);
          expect(find.text(AttachmentCopy.added), findsOneWidget);
          expect(t.takeException(), isNull);
        });
      }
    }

    testWidgets('a borrower parent shows the masked-Aadhaar hint (exact)', (
      WidgetTester t,
    ) async {
      await pumpStrip(
        t,
        items: const <Attachment>[],
        parent: AttachmentParent.borrower(kBorrower),
      );
      await tap(t, 'attachment_add');
      expect(
        find.text(
          'For Aadhaar, upload only the masked Aadhaar (first 8 digits '
          'hidden).',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a rejected file shows the message inline; Attach stays off', (
      WidgetTester t,
    ) async {
      final f = await pumpStrip(t, items: const <Attachment>[]);
      f.actions.prepareError = ValidationFailure(
        'attachment',
        AttachmentError.pdfTooLarge.message,
      );
      await tap(t, 'attachment_add');
      await tap(t, 'attachment_source_pdf');
      expect(
        find.text('This PDF is larger than 10 MB. Choose a smaller file.'),
        findsOneWidget,
      );
      expect(
        t.widget<FilledButton>(find.byKey(k('attachment_confirm'))).onPressed,
        isNull,
      );
    });

    testWidgets('a caption over 80 characters is flagged inline', (
      WidgetTester t,
    ) async {
      await pumpStrip(t, items: const <Attachment>[]);
      await tap(t, 'attachment_add');
      await tap(t, 'attachment_source_camera');
      await t.enterText(find.byKey(k('attachment_caption')), 'x' * 81);
      await t.pumpAndSettle();
      expect(find.text(AttachmentError.captionTooLong.message), findsOneWidget);
      expect(
        t.widget<FilledButton>(find.byKey(k('attachment_confirm'))).onPressed,
        isNull,
      );
    });

    testWidgets('cancelling the picker is a no-op; cancelling the sheet '
        'discards the picked file', (WidgetTester t) async {
      final f = await pumpStrip(t, items: const <Attachment>[]);
      f.picker.next[AttachmentSource.gallery] = null;
      await tap(t, 'attachment_add');
      await tap(t, 'attachment_source_gallery');
      expect(find.byKey(k('attachment_picked_file')), findsNothing);
      await tap(t, 'attachment_source_camera');
      await tap(t, 'attachment_picker_cancel');
      expect(find.byKey(k('attachment_picker_sheet')), findsNothing);
      expect(f.actions.added, isEmpty);
      expect(f.actions.discarded.map((PreparedAttachment p) => p.id), <String>[
        'prep-1',
      ]);
    });
  });

  group('10-cap', () {
    for (final width in <double>[400, 1200]) {
      testWidgets('disables Add and says why @${width.toInt()}', (
        WidgetTester t,
      ) async {
        await pumpStrip(
          t,
          width: width,
          items: <Attachment>[for (var i = 0; i < 10; i++) att('a$i')],
        );
        expect(find.text('10 of 10'), findsOneWidget);
        expect(
          t.widget<OutlinedButton>(find.byKey(k('attachment_add'))).onPressed,
          isNull,
        );
        expect(find.byKey(k('attachment_limit')), findsOneWidget);
      });
    }

    testWidgets('9 of 10 still allows Add', (WidgetTester t) async {
      await pumpStrip(
        t,
        items: <Attachment>[for (var i = 0; i < 9; i++) att('a$i')],
      );
      expect(
        t.widget<OutlinedButton>(find.byKey(k('attachment_add'))).onPressed,
        isNotNull,
      );
    });
  });

  group('remove (owner only)', () {
    testWidgets('collector has no Remove in the tile menu', (
      WidgetTester t,
    ) async {
      await pumpStrip(t, items: <Attachment>[att('a1')], role: Role.collector);
      await tap(t, 'attachment_menu_a1');
      expect(find.byKey(k('attachment_open_a1')), findsOneWidget);
      expect(find.byKey(k('attachment_share_a1')), findsOneWidget);
      expect(find.byKey(k('attachment_remove_a1')), findsNothing);
    });

    for (final width in <double>[400, 1200]) {
      testWidgets('owner confirms with an optional reason @${width.toInt()}', (
        WidgetTester t,
      ) async {
        final f = await pumpStrip(
          t,
          width: width,
          items: <Attachment>[att('a1')],
        );
        await tap(t, 'attachment_menu_a1');
        await tap(t, 'attachment_remove_a1');
        expect(find.text('Remove attachment?'), findsOneWidget);
        await t.enterText(
          find.byKey(k('remove_attachment_reason')),
          'Wrong photo',
        );
        await tap(t, 'remove_attachment_confirm');
        expect(f.actions.removed.single.attachment.id, 'a1');
        expect(f.actions.removed.single.reason, 'Wrong photo');
        expect(find.text(AttachmentCopy.removed), findsOneWidget);
      });
    }
  });

  group('status pill', () {
    testWidgets("others' pending: Waiting for upload from {name}'s phone", (
      WidgetTester t,
    ) async {
      await pumpStrip(
        t,
        items: <Attachment>[
          att(
            'a1',
            status: AttachmentStatus.pending,
            createdBy: kOtherUid,
            createdByName: 'Kumar',
          ),
        ],
      );
      expect(
        find.text("Waiting for upload from Kumar's phone"),
        findsOneWidget,
      );
      expectPillsNeverColourOnly(t);
    });

    testWidgets('queued here: Waiting to upload (amber + cloud upload)', (
      WidgetTester t,
    ) async {
      await pumpStrip(
        t,
        items: <Attachment>[att('a1', status: AttachmentStatus.pending)],
        queued: const <OutboxItemStatus>[
          OutboxItemStatus(
            attachmentId: 'a1',
            cid: kCid,
            phase: OutboxPhase.waiting,
          ),
        ],
      );
      final pill = t.widget<StatusPill>(find.byType(StatusPill));
      expect(pill.label, 'Waiting to upload');
      expect(pill.kind, StatusKind.upcoming);
      expect(pill.icon, Icons.cloud_upload_outlined);
    });

    testWidgets('failed shows "Upload failed · Retry" and tapping retries', (
      WidgetTester t,
    ) async {
      final f = await pumpStrip(
        t,
        items: <Attachment>[att('a1', status: AttachmentStatus.pending)],
        queued: const <OutboxItemStatus>[
          OutboxItemStatus(
            attachmentId: 'a1',
            cid: kCid,
            phase: OutboxPhase.failed,
            attempts: 3,
          ),
        ],
      );
      final pill = t.widget<StatusPill>(find.byType(StatusPill));
      expect(pill.label, 'Upload failed · Retry');
      expect(pill.kind, StatusKind.overdue);
      expect(pill.icon, Icons.error_outline);
      expect(
        t.getSize(find.byKey(k('attachment_retry_a1'))).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
      await tap(t, 'attachment_retry_a1');
      expect(f.actions.retried, <String>['a1']);
    });

    testWidgets('uploaded shows no pill', (WidgetTester t) async {
      await pumpStrip(t, items: <Attachment>[att('a1')]);
      expect(find.byType(StatusPill), findsNothing);
    });

    test('every state maps to a view', () {
      final pending = att('a1', status: AttachmentStatus.pending);
      OutboxItemStatus q(OutboxPhase p, {int attempts = 0}) => OutboxItemStatus(
        attachmentId: 'a1',
        cid: kCid,
        phase: p,
        attempts: attempts,
      );
      expect(
        attachmentUploadView(pending, q(OutboxPhase.waiting, attempts: 1)),
        AttachmentUploadView.retrying,
      );
      expect(
        attachmentUploadView(pending, q(OutboxPhase.uploading)),
        AttachmentUploadView.uploading,
      );
      expect(
        attachmentUploadView(pending, null, uid: kOwnerUid),
        AttachmentUploadView.waiting,
      );
      expect(
        attachmentUploadView(pending, null, uid: kOtherUid),
        AttachmentUploadView.othersPending,
      );
      expect(attachmentUploadView(att('a2'), null), AttachmentUploadView.none);
    });

    testWidgets('all states at 1.3x on a phone: icon + label, no overflow', (
      WidgetTester t,
    ) async {
      await pumpStrip(
        t,
        width: 360,
        textScale: 1.3,
        items: <Attachment>[
          att('a1', status: AttachmentStatus.pending),
          att('a2', status: AttachmentStatus.pending),
          att('a3', status: AttachmentStatus.pending),
          att(
            'a4',
            status: AttachmentStatus.pending,
            createdBy: kOtherUid,
            createdByName: 'Kumar Venkataraman',
            caption: 'UPI screenshot from the borrower, 2 Dec',
          ),
          att('a5', kind: AttachmentKind.pdf, fileName: 'x' * 110),
        ],
        queued: const <OutboxItemStatus>[
          OutboxItemStatus(
            attachmentId: 'a1',
            cid: kCid,
            phase: OutboxPhase.waiting,
          ),
          OutboxItemStatus(
            attachmentId: 'a2',
            cid: kCid,
            phase: OutboxPhase.uploading,
          ),
          OutboxItemStatus(
            attachmentId: 'a3',
            cid: kCid,
            phase: OutboxPhase.failed,
          ),
        ],
      );
      expect(find.byType(StatusPill), findsNWidgets(4));
      expectPillsNeverColourOnly(t);
      expect(t.takeException(), isNull);
    });
  });

  group('open and share', () {
    testWidgets('offline and not cached: "Available when online"', (
      WidgetTester t,
    ) async {
      final f = await pumpStrip(t, items: <Attachment>[att('a1')]);
      await t.tap(find.byKey(k('attachment_tile_a1')));
      await t.pumpAndSettle();
      expect(f.actions.opened.single.id, 'a1');
      expect(find.text('Available when online'), findsOneWidget);
    });

    testWidgets("someone else's file not uploaded yet says whose phone", (
      WidgetTester t,
    ) async {
      final f = await pumpStrip(
        t,
        items: <Attachment>[
          att(
            'a1',
            status: AttachmentStatus.pending,
            createdBy: kOtherUid,
            createdByName: 'Kumar',
          ),
        ],
      );
      f.actions.openResult = const AttachmentFileMissing(
        AttachmentFileUnavailable.notUploadedYet,
      );
      await t.tap(find.byKey(k('attachment_tile_a1')));
      await t.pumpAndSettle();
      expect(
        find.text("Waiting for upload from Kumar's phone"),
        findsNWidgets(2),
        reason: 'the pill and the snackbar',
      );
    });

    testWidgets('a PDF opens in the PDF app; with none, Share is offered', (
      WidgetTester t,
    ) async {
      final f = await pumpStrip(
        t,
        items: <Attachment>[att('a1', kind: AttachmentKind.pdf)],
      );
      f.actions.openResult = AttachmentFileReady(File('a1'));
      await t.tap(find.byKey(k('attachment_tile_a1')));
      await t.pumpAndSettle();
      expect(f.launcher.openedPdfs, <String>['a1']);
      expect(find.text(AttachmentCopy.noPdfViewer), findsNothing);

      f.launcher.pdfOpens = false;
      await t.tap(find.byKey(k('attachment_tile_a1')));
      await t.pumpAndSettle();
      expect(find.text(AttachmentCopy.noPdfViewer), findsOneWidget);
      await t.tap(find.widgetWithText(SnackBarAction, 'Share'));
      await t.pumpAndSettle();
      expect(f.launcher.shared, <String>['a1']);
    });

    testWidgets('Share from the tile menu', (WidgetTester t) async {
      final f = await pumpStrip(t, items: <Attachment>[att('a1')]);
      f.actions.openResult = AttachmentFileReady(File('a1'));
      await tap(t, 'attachment_menu_a1');
      await tap(t, 'attachment_share_a1');
      expect(f.launcher.shared, <String>['a1']);
    });

    for (final role in <Role>[Role.owner, Role.collector]) {
      testWidgets('a photo opens the pinch-zoom viewer (${role.name})', (
        WidgetTester t,
      ) async {
        final f = await pumpStrip(
          t,
          role: role,
          items: <Attachment>[att('a1', caption: 'Receipt')],
        );
        f.actions.openResult = AttachmentFileReady(File('missing-a1'));
        await t.tap(find.byKey(k('attachment_tile_a1')));
        await t.pumpAndSettle();
        expect(find.byKey(k('attachment_viewer')), findsOneWidget);
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.byKey(k('attachment_viewer_caption')), findsOneWidget);
        expect(find.byKey(k('attachment_viewer_share')), findsOneWidget);
        expect(
          find.byKey(k('attachment_viewer_remove')),
          role == Role.owner ? findsOneWidget : findsNothing,
        );
        await tap(t, 'attachment_viewer_share');
        expect(f.launcher.shared, <String>['a1']);
      });
    }

    testWidgets('the viewer keeps the photo out of a landscape cutout', (
      WidgetTester t,
    ) async {
      t.view.padding = const FakeViewPadding(left: 48);
      t.view.viewPadding = const FakeViewPadding(left: 48);
      addTearDown(t.view.resetPadding);
      addTearDown(t.view.resetViewPadding);
      final f = await pumpStrip(t, width: 900, items: <Attachment>[att('a1')]);
      f.actions.openResult = AttachmentFileReady(File('missing-a1'));
      await t.tap(find.byKey(k('attachment_tile_a1')));
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.byType(InteractiveViewer)).dx,
        greaterThanOrEqualTo(48),
      );
      // The dark backdrop still fills the cutout.
      expect(t.getTopLeft(find.byKey(k('attachment_viewer'))).dx, 0);
    });
  });

  group('helpers', () {
    test('shareFileName keeps a type extension and drops path characters', () {
      expect(shareFileName(att('a')), 'Photo 2023-12-02 14_05.jpg');
      expect(
        shareFileName(att('a', kind: AttachmentKind.pdf, fileName: 'a/b.PDF')),
        'a_b.PDF',
      );
      expect(
        shareFileName(att('a', kind: AttachmentKind.pdf, fileName: 'notes')),
        'notes.pdf',
      );
      expect(shareFileName(att('a', fileName: 'scan.jpeg')), 'scan.jpeg');
    });

    test('formatFileSize', () {
      expect(formatFileSize(850), '850 B');
      expect(formatFileSize(245760), '240 KB');
      expect(formatFileSize(1258291), '1.2 MB');
      expect(formatFileSize(10485760), '10 MB');
    });

    test('meta: size, who and when (IST)', () {
      expect(
        AttachmentCopy.meta(att('a')),
        '240 KB · Ravi · 2 Dec 2023, 14:05',
      );
    });
  });

  group('count badge and activity visuals', () {
    testWidgets('paperclip + tabular count; nothing at 0', (
      WidgetTester t,
    ) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: <Widget>[
                AttachmentCountBadge(key: ValueKey<String>('b0'), count: 0),
                AttachmentCountBadge(key: ValueKey<String>('b3'), count: 3),
              ],
            ),
          ),
        ),
      );
      expect(find.byIcon(Icons.attach_file), findsOneWidget);
      final text = t.widget<Text>(find.text('3'));
      expect(
        text.style!.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(find.bySemanticsLabel('3 attachments'), findsOneWidget);
    });

    test('the 3 new activity types read well', () {
      for (final (type, label) in <(ActivityType, String)>[
        (ActivityType.attachmentAdded, 'Attachment added'),
        (ActivityType.attachmentRemoved, 'Attachment removed'),
        (ActivityType.borrowerLocationSet, 'Location saved'),
      ]) {
        final pill = activityTypePill(type);
        expect(pill.label, label);
        expect(pill.icon, isNotNull);
      }
      expect(activityTypeIcon(ActivityType.attachmentAdded), Icons.attach_file);
    });
  });

  group('Record Payment', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('att_ui'));
    tearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    for (final width in <double>[400, 1200]) {
      testWidgets(
        'a picked photo is saved in the payment batch @${width.toInt()}',
        (WidgetTester t) async {
          final picker = FakeSourcePicker();
          final gateway = FakeStorageGateway();
          late String src;
          late AttachmentOutbox outbox;
          await t.runAsync(() async {
            src = sourceFile(tmp, 'cam.jpg', bytes: 4096);
            outbox = AttachmentOutbox(
              root: Directory('${tmp.path}/support'),
              uid: kOwnerUid,
              gateway: gateway,
              clock: FixedClock.ist(2023, 12, 3, 10),
              timer: TimerRecorder().call,
            );
            await outbox.load();
          });
          picker.next[AttachmentSource.camera] = PickedAttachmentFile(
            path: src,
            source: AttachmentSource.camera,
            mimeType: 'image/jpeg',
          );
          final db = await pumpPayments(
            t,
            width: width,
            extraOverrides: <Override>[
              attachmentSourcePickerProvider.overrideWithValue(picker),
              attachmentDirsProvider.overrideWith(
                (Ref ref) async => AttachmentDirs(
                  support: Directory('${tmp.path}/support'),
                  temp: Directory('${tmp.path}/temp'),
                ),
              ),
              imageCompressorProvider.overrideWithValue(_CopyCompressor()),
              storageGatewayProvider.overrideWithValue(gateway),
              attachmentOutboxProvider.overrideWith((Ref ref) async => outbox),
            ],
          );
          // The picker / files live in Record payment's More options.
          await openMoreOptions(t);
          expect(find.byKey(k('pending_attachments')), findsOneWidget);
          expect(
            t.widget<Text>(find.byKey(k('pending_attachment_count'))).data,
            '0 of 10',
          );
          await tapKey(t, 'pending_attachment_add');
          await t.pumpAndSettle();
          final source = find.byKey(k('attachment_source_camera'));
          await t.ensureVisible(source);
          await t.pumpAndSettle();
          await t.tap(source);
          // Real file I/O (the compressor copies the photo): let it run.
          for (var i = 0; i < 10; i++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 30)),
            );
            await t.pump(const Duration(milliseconds: 16));
          }
          await t.pumpAndSettle();
          expect(find.byKey(k('attachment_picked_file')), findsOneWidget);
          await tapKey(t, 'attachment_confirm');
          await t.pumpAndSettle();
          expect(
            t.widget<Text>(find.byKey(k('pending_attachment_count'))).data,
            '1 of 10',
          );
          expect(find.text('Photo 2023-12-03 10:00.jpg'), findsOneWidget);

          await tapKey(t, 'pay_confirm');
          for (var i = 0; i < 30; i++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await t.pump(const Duration(milliseconds: 200));
          }
          final err = find.byKey(k('pay_error'));
          if (err.evaluate().isNotEmpty) {
            fail(t.widget<Text>(err).data!);
          }
          final docs = await t.runAsync(
            () => TypedRefs(db).attachments(kCid).get(),
          );
          expect(docs!.docs, hasLength(1));
          final a = docs.docs.single.data();
          expect(a.parentKind, AttachmentParentKind.transaction);
          expect(a.contractId, 'c1');
          expect(a.fileName, 'Photo 2023-12-03 10:00.jpg');
          expect(t.takeException(), isNull);
        },
      );
    }

    testWidgets('survives 1.3x on a phone with files picked', (
      WidgetTester t,
    ) async {
      final fakes = Fakes();
      await pumpPayments(
        t,
        width: 360,
        textScale: 1.3,
        extraOverrides: fakes.overrides(),
      );
      await tapKey(t, 'pending_attachment_add');
      await t.pumpAndSettle();
      await tapKey(t, 'attachment_source_pdf');
      await tapKey(t, 'attachment_confirm');
      await t.pumpAndSettle();
      expect(find.text('statement.pdf'), findsOneWidget);
      // Removing a picked file discards it.
      await tapKey(t, 'pending_attachment_remove_prep-1');
      expect(fakes.actions.discarded.single.id, 'prep-1');
      expect(
        t.widget<Text>(find.byKey(k('pending_attachment_count'))).data,
        '0 of 10',
      );
      expect(t.takeException(), isNull);
    });
  });

  group('contract detail and borrower profile', () {
    Future<void> seedAttachments(
      WidgetTester t,
      FakeFirebaseFirestore db,
      List<Attachment> items,
    ) => t.runAsync(() async {
      for (final a in items) {
        await TypedRefs(db).attachments(kCid).doc(a.id).set(a);
      }
    });

    for (final width in <double>[400, 1200]) {
      testWidgets('ledger rows show a paperclip count and an Attachments '
          'action; the loan has its section @${width.toInt()}', (
        WidgetTester t,
      ) async {
        final fakes = Fakes();
        final db = await pumpContracts(
          t,
          initial: '/contracts/c1',
          width: width,
          seed: stitchSeed(),
          today: kStitchToday,
          extraOverrides: fakes.overrides(),
        );
        await seedAttachments(t, db, <Attachment>[
          att(
            'p1',
            parentKind: AttachmentParentKind.transaction,
            parentId: 'tx-1',
          ),
          att(
            'p2',
            parentKind: AttachmentParentKind.transaction,
            parentId: 'tx-1',
            kind: AttachmentKind.pdf,
          ),
          att('l1', caption: 'Signed agreement'),
        ]);
        await settleWrites(t);
        // Loan detail › Files: the loan's own attachments, with Add.
        await openLoanTab(t, 'Files');
        expect(find.byKey(k('contract_attachments')), findsOneWidget);
        expect(find.text('Signed agreement'), findsOneWidget);
        expect(find.byKey(k('attachment_add')), findsOneWidget);
        // Loan detail › History: the payment ledger with paperclips.
        await openLoanTab(t, 'History');
        expect(find.byKey(k('ledger_attachments_tx-1')), findsOneWidget);
        expect(find.byKey(k('ledger_attachments_tx-2')), findsNothing);

        await tapKey(t, 'ledger_menu_tx-1');
        await t.pumpAndSettle();
        await tapKey(t, 'ledger_attachments_action_tx-1');
        await t.pumpAndSettle();
        expect(find.byKey(k('payment_attachments_sheet')), findsOneWidget);
        expect(find.byKey(k('attachment_tile_p1')), findsOneWidget);
        expect(find.byKey(k('attachment_tile_p2')), findsOneWidget);
        expect(find.byType(Dialog), width < 600 ? findsNothing : findsOne);

        expect(t.takeException(), isNull);
      });
    }

    for (final (width, scale) in <(double, double)>[
      (400, 1),
      (1200, 1),
      (360, 1.3),
    ]) {
      testWidgets('borrower profile: section, Add with the Aadhaar hint '
          '@${width.toInt()} ×$scale', (WidgetTester t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = Size(width, 3000);
        addTearDown(t.view.reset);
        final fakes = Fakes();
        final db = FakeFirebaseFirestore();
        await t.runAsync(() async {
          await seedCompany(db);
          await stitchSeed().writeTo(db);
        });
        await seedAttachments(t, db, <Attachment>[
          att(
            'bdoc',
            parentKind: AttachmentParentKind.borrower,
            parentId: 'b1',
            kind: AttachmentKind.pdf,
            fileName: 'aadhaar-masked.pdf',
          ),
        ]);
        await t.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              ...contractOverrides(db, today: kStitchToday),
              ...fakes.overrides(),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              builder: (BuildContext c, Widget? child) => MediaQuery(
                data: MediaQuery.of(
                  c,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const Scaffold(body: BorrowerProfileView(borrowerId: 'b1')),
            ),
          ),
        );
        await settleWrites(t);
        // Sprint 6 Task 14: the attachments live in the profile's Files tab.
        await openProfileTab(t, 'Files');
        expect(find.byKey(k('borrower_attachments')), findsOneWidget);
        await t.ensureVisible(find.byKey(k('attachment_tile_bdoc')));
        expect(find.text('aadhaar-masked.pdf'), findsOneWidget);
        await tap(t, 'attachment_add');
        expect(find.byKey(k('attachment_aadhaar_hint')), findsOneWidget);
        await tap(t, 'attachment_source_gallery');
        await tap(t, 'attachment_confirm');
        expect(
          fakes.actions.added.single.parent.kind,
          AttachmentParentKind.borrower,
        );
        expect(fakes.actions.added.single.parent.borrowerId, 'b1');
        // The ⋮ menu's Add attachment opens the same picker (once the
        // snackbar over the action bar has gone).
        await settleWrites(t);
        await t.pump(const Duration(seconds: 5));
        await t.pumpAndSettle();
        await tapProfileMenuItem(t, 'borrower_add_attachment');
        expect(find.byKey(k('attachment_aadhaar_hint')), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  });
}

/// Writes the source bytes to the target as the "compressed" JPEG.
final class _CopyCompressor implements ImageCompressor {
  @override
  Future<int> compressToJpeg({
    required String sourcePath,
    required String targetPath,
  }) async {
    final out = await File(sourcePath).copy(targetPath);
    return out.lengthSync();
  }
}
