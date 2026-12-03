// Sprint 10c Task 36: preparing picked files (fake compressor), the file
// cache (outbox → cache → download) and small helpers.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/sync/attachment_outbox.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/attachments/application/attachment_providers.dart';
import 'package:nordic_ledger/features/attachments/data/attachment_preparer.dart';
import 'package:nordic_ledger/features/attachments/data/image_compressor.dart';

import '../../core/sync/outbox_test_support.dart';

/// Writes [outputBytes] bytes to the target, or throws.
final class FakeCompressor implements ImageCompressor {
  FakeCompressor({this.outputBytes = 250000, this.fails = false});

  final int outputBytes;
  final bool fails;
  final List<String> sources = <String>[];

  @override
  Future<int> compressToJpeg({
    required String sourcePath,
    required String targetPath,
  }) async {
    sources.add(sourcePath);
    if (fails) throw const FileSystemException('bad image');
    await File(targetPath).writeAsBytes(List<int>.filled(outputBytes, 1));
    return outputBytes;
  }
}

Attachment attachmentDoc(
  String id, {
  AttachmentStatus status = AttachmentStatus.uploaded,
  String parentId = 'tx1',
  bool removed = false,
}) => Attachment(
  id: id,
  parentKind: AttachmentParentKind.transaction,
  parentId: parentId,
  contractId: 'c1',
  borrowerId: 'b1',
  txId: parentId,
  kind: AttachmentKind.image,
  contentType: 'image/jpeg',
  fileName: 'Photo.jpg',
  sizeBytes: 10,
  storagePath: 'companies/co/attachments/$id',
  status: status,
  removed: removed,
  createdBy: 'u1',
  createdByName: 'Ravi',
  clientCreatedAt: DateTime.utc(2026, 12, 2),
  deviceId: 'dev',
);

void main() {
  late Directory tmp;

  setUp(() => tmp = Directory.systemTemp.createTempSync('att_files'));
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  group('AttachmentPreparer', () {
    AttachmentPreparer preparer(FakeCompressor c) => AttachmentPreparer(
      compressor: c,
      stagingDir: () async => Directory('${tmp.path}/staging'),
      clock: FixedClock.ist(2026, 12, 2, 14, 5),
    );

    test(
      'a photo is compressed to a staging JPEG named by the IST time',
      () async {
        final c = FakeCompressor();
        final src = sourceFile(tmp, 'IMG_1.heic', bytes: 5000000);
        final p = await preparer(c).prepare(
          PickedAttachmentFile(
            path: src,
            source: AttachmentSource.gallery,
            name: 'IMG_1.heic',
          ),
          caption: '  Receipt ',
        );
        expect(c.sources, <String>[src]);
        expect(p.kind, AttachmentKind.image);
        expect(p.isImage, isTrue);
        expect(p.contentType, 'image/jpeg');
        expect(p.fileName, 'Photo 2026-12-02 14:05.jpg');
        expect(p.sizeBytes, 250000);
        expect(p.caption, 'Receipt');
        expect(p.ownsFile, isTrue);
        expect(p.localPath, endsWith('${p.id}.jpg'));
        expect(File(p.localPath).existsSync(), isTrue);

        await preparer(c).discard(<PreparedAttachment>[p]);
        expect(File(p.localPath).existsSync(), isFalse);
      },
    );

    test(
      'a camera photo without a name is accepted by its MIME type',
      () async {
        final p = await preparer(FakeCompressor()).prepare(
          PickedAttachmentFile(
            path: sourceFile(tmp, 'cam'),
            source: AttachmentSource.camera,
            mimeType: 'image/jpeg',
          ),
        );
        expect(p.kind, AttachmentKind.image);
      },
    );

    test('a PDF is kept as is (no copy, not owned) with its name', () async {
      final c = FakeCompressor();
      final src = sourceFile(tmp, 'statement.pdf', bytes: 1234);
      final p = await preparer(c).prepare(
        PickedAttachmentFile(
          path: src,
          source: AttachmentSource.pdf,
          name: 'statement.pdf',
        ),
      );
      expect(c.sources, isEmpty);
      expect(p.kind, AttachmentKind.pdf);
      expect(p.contentType, 'application/pdf');
      expect(p.localPath, src);
      expect(p.sizeBytes, 1234);
      expect(p.fileName, 'statement.pdf');
      expect(p.ownsFile, isFalse);
      await preparer(c).discard(<PreparedAttachment>[p]);
      expect(File(src).existsSync(), isTrue, reason: 'not ours to delete');
    });

    Future<String> failure(
      FakeCompressor c,
      PickedAttachmentFile f, {
      String? caption,
      int activeCount = 0,
    }) async {
      try {
        await preparer(
          c,
        ).prepare(f, caption: caption, activeCount: activeCount);
      } on ValidationFailure catch (e) {
        return e.message;
      }
      fail('expected a ValidationFailure');
    }

    test(
      'inline errors: type, PDF size, photo size, unreadable, cap, caption',
      () async {
        final c = FakeCompressor();
        expect(
          await failure(
            c,
            PickedAttachmentFile(
              path: sourceFile(tmp, 'a.gif'),
              source: AttachmentSource.gallery,
              name: 'a.gif',
            ),
          ),
          contains('Only photos'),
        );
        expect(
          await failure(
            c,
            PickedAttachmentFile(
              path: sourceFile(tmp, 'big.pdf', bytes: 10485761),
              source: AttachmentSource.pdf,
              name: 'big.pdf',
            ),
          ),
          contains('larger than 10 MB'),
        );
        expect(
          await failure(
            c,
            PickedAttachmentFile(
              path: '${tmp.path}/gone.pdf',
              source: AttachmentSource.pdf,
              name: 'gone.pdf',
            ),
          ),
          fileUnreadableMessage,
        );
        expect(
          await failure(
            FakeCompressor(outputBytes: 3145729),
            PickedAttachmentFile(
              path: sourceFile(tmp, 'huge.png'),
              source: AttachmentSource.gallery,
              name: 'huge.png',
            ),
          ),
          contains('larger than 3 MB'),
        );
        expect(
          await failure(
            FakeCompressor(fails: true),
            PickedAttachmentFile(
              path: sourceFile(tmp, 'x.webp'),
              source: AttachmentSource.gallery,
              name: 'x.webp',
            ),
          ),
          photoUnreadableMessage,
        );
        final pdf = PickedAttachmentFile(
          path: sourceFile(tmp, 'ok.pdf'),
          source: AttachmentSource.pdf,
          name: 'ok.pdf',
        );
        expect(await failure(c, pdf, activeCount: 10), contains('up to 10'));
        expect(await failure(c, pdf, caption: 'x' * 81), contains('80'));
        // Nothing is left in staging after a failure.
        final staging = Directory('${tmp.path}/staging');
        expect(
          staging.existsSync() ? staging.listSync() : <FileSystemEntity>[],
          isEmpty,
        );
      },
    );
  });

  group('AttachmentFileCache', () {
    late FakeStorageGateway gateway;
    late AttachmentOutbox outbox;

    setUp(() async {
      gateway = FakeStorageGateway()
        ..states['q1'] = RemoteAttachmentState.localOnly;
      outbox = AttachmentOutbox(
        root: tmp,
        uid: 'u1',
        gateway: gateway,
        clock: FixedClock.ist(2026, 12, 2),
        timer: TimerRecorder().call,
      );
      await outbox.load();
      await outbox.enqueueAll(<OutboxFile>[
        OutboxFile(
          cid: 'co',
          attachmentId: 'q1',
          sourcePath: sourceFile(tmp, 'q1.src'),
          contentType: 'image/jpeg',
          sizeBytes: 2048,
        ),
      ]);
    });

    tearDown(() => outbox.dispose());

    AttachmentFileCache cache() =>
        AttachmentFileCache(root: tmp, gateway: gateway, outbox: outbox);

    test('a file queued on this device opens from the outbox', () async {
      final r = await cache().open(
        attachmentDoc('q1', status: AttachmentStatus.pending),
      );
      expect(
        (r as AttachmentFileReady).file.path,
        contains('attachment_outbox'),
      );
      expect(gateway.calls, isEmpty);
    });

    test(
      'an uploaded file downloads once, then opens from the cache',
      () async {
        final c = cache();
        final att = attachmentDoc('d1');
        expect(c.localFile(att), isNull);
        final first = await c.open(att);
        expect(
          (first as AttachmentFileReady).file.readAsStringSync(),
          'downloaded d1',
        );
        gateway.downloadFails = true;
        final second = await c.open(att);
        expect(second, isA<AttachmentFileReady>());
        expect(c.localFile(att), isNotNull);
        expect(
          gateway.calls.where((String x) => x == 'download:d1'),
          hasLength(1),
        );
      },
    );

    test("someone else's pending file: waiting for upload", () async {
      final r = await cache().open(
        attachmentDoc('p1', status: AttachmentStatus.pending),
      );
      expect(
        (r as AttachmentFileMissing).reason,
        AttachmentFileUnavailable.notUploadedYet,
      );
      expect(gateway.calls, isEmpty);
    });

    test(
      'offline and uncached: available when online, no partial file',
      () async {
        gateway.downloadFails = true;
        final r = await cache().open(attachmentDoc('o1'));
        expect(
          (r as AttachmentFileMissing).reason,
          AttachmentFileUnavailable.offline,
        );
        expect(
          File('${tmp.path}/attachment_cache/o1.part').existsSync(),
          isFalse,
        );
        expect(File('${tmp.path}/attachment_cache/o1').existsSync(), isFalse);
      },
    );

    test('works without an outbox (signed out)', () async {
      final c = AttachmentFileCache(root: tmp, gateway: gateway);
      expect(c.localFile(attachmentDoc('q1')), isNull);
    });
  });

  group('helpers', () {
    test('shortEdgeTarget brings the long edge to 1600', () {
      expect(shortEdgeTarget(1600, 1200), isNull);
      expect(shortEdgeTarget(800, 600), isNull);
      expect(shortEdgeTarget(2133, 1600), 1200);
      expect(shortEdgeTarget(1600, 2133), 1200);
      expect(shortEdgeTarget(8000, 1000), 200);
      expect(shortEdgeTarget(100000, 10), 1);
    });

    test('PreparedAttachment.withCaption normalises', () {
      const p = PreparedAttachment(
        id: 'a',
        localPath: '/x',
        kind: AttachmentKind.pdf,
        fileName: 'f.pdf',
        sizeBytes: 1,
        ownsFile: true,
      );
      final q = p.withCaption('  hi  ');
      expect(q.caption, 'hi');
      expect(q.ownsFile, isTrue);
      expect(q.isImage, isFalse);
      expect(p.withCaption('   ').caption, isNull);
    });

    test('attachmentsByParent groups by parentId in order', () {
      final g = attachmentsByParent(<Attachment>[
        attachmentDoc('a', parentId: 'tx1'),
        attachmentDoc('b', parentId: 'tx2'),
        attachmentDoc('c', parentId: 'tx1'),
      ]);
      expect(g['tx1']!.map((Attachment a) => a.id), <String>['a', 'c']);
      expect(g['tx2']!.map((Attachment a) => a.id), <String>['b']);
    });

    test('remaining slots and the deletion warning copy', () {
      expect(
        AttachmentActions.remainingSlots(<Attachment>[
          attachmentDoc('a'),
          attachmentDoc('b', removed: true),
        ]),
        9,
      );
      expect(pendingUploadsWarning(1), startsWith('1 file has not uploaded'));
      expect(pendingUploadsWarning(3), startsWith('3 files have not uploaded'));
    });
  });
}
