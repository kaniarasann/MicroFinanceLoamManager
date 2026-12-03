// Sprint 10c Task 36: the attachment upload outbox against a fake
// StorageGateway, a fake clock and a temp directory.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/sync/attachment_outbox.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';

import 'outbox_test_support.dart';

void main() {
  late Directory tmp;
  late Directory root;
  late Directory src;
  late FakeStorageGateway gateway;
  late FixedClock clock;
  late TimerRecorder timers;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('outbox_test');
    root = Directory('${tmp.path}/support')..createSync();
    src = Directory('${tmp.path}/src')..createSync();
    gateway = FakeStorageGateway();
    clock = FixedClock(DateTime(2026, 12, 2, 10));
    timers = TimerRecorder();
  });

  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  AttachmentOutbox outboxFor([String uid = 'u1']) => AttachmentOutbox(
    root: root,
    uid: uid,
    gateway: gateway,
    clock: clock,
    timer: timers.call,
  );

  OutboxFile file(String id, {String type = 'image/jpeg', int bytes = 2048}) =>
      OutboxFile(
        cid: 'c1',
        attachmentId: id,
        sourcePath: sourceFile(src, '$id.src', bytes: bytes),
        contentType: type,
        sizeBytes: bytes,
      );

  DateTime nowUtc() => clock.now.toUtc();

  void advance(Duration d) => clock.now = clock.now.add(d);

  Future<AttachmentOutbox> loaded([String uid = 'u1']) async {
    final o = outboxFor(uid);
    await o.load();
    return o;
  }

  test(
    'enqueue copies the files and survives a restart (manifest re-read)',
    () async {
      final first = await loaded();
      await first.enqueueAll(<OutboxFile>[file('a'), file('b', bytes: 99)]);
      expect(first.pendingCount, 2);
      expect(File('${root.path}/attachment_outbox/u1/a').existsSync(), isTrue);
      expect(
        File('${root.path}/attachment_outbox/u1/manifest.json').existsSync(),
        isTrue,
      );
      expect(
        Directory('${root.path}/attachment_outbox/u1').listSync().where(
          (FileSystemEntity e) =>
              e.path.endsWith('.tmp') || e.path.endsWith('.part'),
        ),
        isEmpty,
        reason: 'atomic writes leave no temp files',
      );
      await first.dispose();

      // "Restart": a new instance over the same directory.
      final second = await loaded();
      expect(second.items.map((OutboxItemStatus s) => s.attachmentId), <String>[
        'a',
        'b',
      ]);
      expect(second.items.every((OutboxItemStatus s) => s.cid == 'c1'), isTrue);
      expect(second.items.first.phase, OutboxPhase.waiting);
      expect(second.localFile('b')!.lengthSync(), 99);
      expect(gateway.calls, isEmpty, reason: 'enqueue alone uploads nothing');
    },
  );

  test('the outbox is per uid; another user sees nothing', () async {
    final o = await loaded();
    await o.enqueueAll(<OutboxFile>[file('a')]);
    final other = await loaded('u2');
    expect(other.pendingCount, 0);
    expect(other.localFile('a'), isNull);
    await other.process();
    expect(gateway.calls, isEmpty);
  });

  test('a copy failure queues nothing and leaves no files', () async {
    final o = await loaded();
    await expectLater(
      o.enqueueAll(<OutboxFile>[
        file('a'),
        const OutboxFile(
          cid: 'c1',
          attachmentId: 'b',
          sourcePath: '/no/such/file.jpg',
          contentType: 'image/jpeg',
          sizeBytes: 10,
        ),
      ]),
      throwsA(isA<OutboxCopyException>()),
    );
    expect(o.pendingCount, 0);
    expect(File('${root.path}/attachment_outbox/u1/a').existsSync(), isFalse);
    final again = await loaded();
    expect(again.pendingCount, 0);
  });

  test(
    'uploads one at a time in enqueue order, then moves to the cache',
    () async {
      final o = await loaded();
      await o.enqueueAll(<OutboxFile>[
        file('a'),
        file('b', type: 'application/pdf'),
        file('c'),
      ]);
      await o.process();
      expect(gateway.calls, <String>[
        'state:a', 'upload:a', 'mark:a', //
        'state:b', 'upload:b', 'mark:b', //
        'state:c', 'upload:c', 'mark:c',
      ]);
      final b = gateway.objects['companies/c1/attachments/b']!;
      expect(b.contentType, 'application/pdf');
      expect(b.meta, <String, String>{'cid': 'c1', 'attachmentId': 'b'});
      expect(o.pendingCount, 0);
      for (final id in <String>['a', 'b', 'c']) {
        expect(File('${root.path}/attachment_cache/$id').existsSync(), isTrue);
        expect(
          File('${root.path}/attachment_outbox/u1/$id').existsSync(),
          isFalse,
        );
      }
      expect((await loaded()).pendingCount, 0, reason: 'manifest emptied');
      expect(timers.armed, isNull, reason: 'nothing left to schedule');
    },
  );

  test(
    'backoff: 30 s → 2 min → 10 min → 30 min, capped; timer armed',
    () async {
      gateway.uploadFailures['a'] = List<String>.filled(
        6,
        'unavailable',
        growable: true,
      );
      final o = await loaded();
      await o.enqueueAll(<OutboxFile>[file('a')]);
      const expected = <Duration>[
        Duration(seconds: 30),
        Duration(minutes: 2),
        Duration(minutes: 10),
        Duration(minutes: 30),
        Duration(minutes: 30),
      ];
      for (var i = 0; i < expected.length; i++) {
        await o.process();
        final s = o.statusOf('a')!;
        expect(s.attempts, i + 1);
        expect(s.phase, OutboxPhase.waiting);
        expect(s.isRetrying, isTrue);
        expect(s.lastError, 'unavailable');
        expect(s.nextAttemptAt, nowUtc().add(expected[i]), reason: 'try $i');
        expect(timers.armed, expected[i]);

        // Not due yet: nothing is attempted.
        final before = gateway.calls.length;
        advance(expected[i] - const Duration(seconds: 1));
        await o.process();
        expect(gateway.calls.length, before);
        advance(const Duration(seconds: 1));
      }
      // The persisted state survives a restart.
      final again = await loaded();
      expect(again.statusOf('a')!.attempts, 5);
      expect(again.statusOf('a')!.nextAttemptAt, nowUtc());
    },
  );

  test('permission denied ×3 → failed; no more automatic attempts', () async {
    gateway.uploadFailures['a'] = <String>[
      'unauthorized',
      'permission-denied',
      'storage/unauthorized',
    ];
    final o = await loaded();
    await o.enqueueAll(<OutboxFile>[file('a')]);
    await o.process();
    expect(o.statusOf('a')!.phase, OutboxPhase.waiting);
    advance(const Duration(seconds: 30));
    await o.process();
    expect(o.statusOf('a')!.phase, OutboxPhase.waiting);
    advance(const Duration(minutes: 2));
    await o.process();
    final s = o.statusOf('a')!;
    expect(s.phase, OutboxPhase.failed);
    expect(s.isFailed, isTrue);
    expect(s.nextAttemptAt, isNull);
    expect(timers.armed, isNull);

    final before = gateway.calls.length;
    advance(const Duration(days: 1));
    await o.process();
    expect(gateway.calls.length, before);
    expect((await loaded()).statusOf('a')!.phase, OutboxPhase.failed);
  });

  test('retry(id) resets a failed entry and uploads at once', () async {
    gateway.uploadFailures['a'] = List<String>.filled(
      3,
      'unauthorized',
      growable: true,
    );
    final o = await loaded();
    await o.enqueueAll(<OutboxFile>[file('a')]);
    for (var i = 0; i < 3; i++) {
      await o.process();
      advance(const Duration(hours: 1));
    }
    expect(o.statusOf('a')!.phase, OutboxPhase.failed);
    await o.retry('a');
    await o.process();
    expect(o.statusOf('a'), isNull);
    expect(gateway.marked, <String>['a']);
    await o.retry('missing'); // no-op
  });

  group('retryFailedOnce (F5, emulator 2026-12-03)', () {
    /// Enqueues [id] and drives it to failed (3 permission denials), then
    /// returns a fresh outbox loaded from the manifest (a new session).
    Future<AttachmentOutbox> failedThenRestarted(String id) async {
      gateway.uploadFailures[id] = <String>[
        'unauthorized',
        'unauthorized',
        'unauthorized',
      ];
      final o = await loaded();
      await o.enqueueAll(<OutboxFile>[file(id)]);
      for (var i = 0; i < 3; i++) {
        await o.process();
        advance(const Duration(hours: 1));
      }
      expect(o.statusOf(id)!.phase, OutboxPhase.failed);
      await o.dispose();
      final next = await loaded();
      expect(next.statusOf(id)!.phase, OutboxPhase.failed);
      return next;
    }

    test(
      'the cause was fixed: the next start uploads it without a tap',
      () async {
        final o = await failedThenRestarted('a');
        final seen = <OutboxPhase>[];
        final sub = o.changes.listen(
          (List<OutboxItemStatus> l) => seen.addAll(l.map((s) => s.phase)),
        );
        addTearDown(sub.cancel);
        await o.retryFailedOnce();
        final s = o.statusOf('a')!;
        expect(s.phase, OutboxPhase.waiting);
        expect(s.nextAttemptAt, isNull);
        expect(s.attempts, 3, reason: 'history kept for diagnostics');
        await o.process();
        expect(o.statusOf('a'), isNull);
        expect(gateway.marked, <String>['a']);
        expect(seen.first, OutboxPhase.waiting);
      },
    );

    test(
      'still denied: back to failed at once, no loop in the session',
      () async {
        final o = await failedThenRestarted('a');
        gateway.uploadFailures['a'] = <String>['unauthorized', 'unauthorized'];
        final before = gateway.calls.where((c) => c == 'upload:a').length;
        await o.retryFailedOnce();
        await o.process();
        expect(o.statusOf('a')!.phase, OutboxPhase.failed);
        expect(
          gateway.calls.where((c) => c == 'upload:a').length,
          before + 1,
          reason: 'exactly one automatic attempt',
        );
        // A second start in the same session does not retry it again.
        await o.retryFailedOnce();
        advance(const Duration(days: 1));
        await o.process();
        expect(o.statusOf('a')!.phase, OutboxPhase.failed);
        expect(gateway.calls.where((c) => c == 'upload:a').length, before + 1);
        expect(timers.armed, isNull);
        // The persisted state is failed too.
        expect((await loaded()).statusOf('a')!.phase, OutboxPhase.failed);
        // Manual Retry still works after the automatic one.
        gateway.uploadFailures['a'] = <String>[];
        await o.retry('a');
        await o.process();
        expect(o.statusOf('a'), isNull);
      },
    );

    test('each new session gets its own automatic retry', () async {
      final o = await failedThenRestarted('a');
      gateway.uploadFailures['a'] = <String>['unauthorized'];
      await o.retryFailedOnce();
      await o.process();
      expect(o.statusOf('a')!.phase, OutboxPhase.failed);
      await o.dispose();
      final next = await loaded(); // app restarted
      await next.retryFailedOnce();
      expect(next.statusOf('a')!.phase, OutboxPhase.waiting);
      await next.process();
      expect(next.statusOf('a'), isNull);
    });

    test('nothing failed: a no-op', () async {
      final o = await loaded();
      await o.retryFailedOnce();
      expect(o.pendingCount, 0);
    });

    test('network errors on the retry back off, not fail', () async {
      final o = await failedThenRestarted('a');
      gateway.uploadFailures['a'] = <String>['unavailable'];
      await o.retryFailedOnce();
      await o.process();
      final s = o.statusOf('a')!;
      expect(s.phase, OutboxPhase.waiting);
      expect(s.nextAttemptAt, isNotNull);
      advance(const Duration(hours: 1));
      await o.process();
      expect(o.statusOf('a'), isNull);
    });

    test('waiting entries and lost files are left alone', () async {
      final o = await loaded();
      await o.enqueueAll(<OutboxFile>[file('w'), file('lost')]);
      gateway.uploadFailures['w'] = <String>['unavailable'];
      File('${root.path}/attachment_outbox/u1/lost').deleteSync();
      await o.process();
      final waitingBefore = o.statusOf('w')!;
      expect(waitingBefore.nextAttemptAt, isNotNull);
      expect(o.statusOf('lost')!.lastError, 'file-missing');
      await o.retryFailedOnce();
      expect(o.statusOf('w')!.nextAttemptAt, waitingBefore.nextAttemptAt);
      expect(o.statusOf('lost')!.phase, OutboxPhase.failed);
    });
  });

  test('doc not on the server yet → deferred, not a failure', () async {
    gateway.states['a'] = RemoteAttachmentState.localOnly;
    final o = await loaded();
    await o.enqueueAll(<OutboxFile>[file('a')]);
    await o.process();
    var s = o.statusOf('a')!;
    expect(gateway.calls, <String>['state:a'], reason: 'no upload attempt');
    expect(s.attempts, 0);
    expect(s.isRetrying, isFalse);
    expect(s.nextAttemptAt, nowUtc().add(const Duration(seconds: 30)));

    // Still not there (absent, but young): deferred again.
    gateway.states['a'] = RemoteAttachmentState.absent;
    advance(const Duration(seconds: 30));
    await o.process();
    s = o.statusOf('a')!;
    expect(s.attempts, 0);
    expect(s.phase, OutboxPhase.waiting);

    gateway.states['a'] = RemoteAttachmentState.pending;
    advance(const Duration(seconds: 30));
    await o.process();
    expect(o.statusOf('a'), isNull);
    expect(gateway.marked, <String>['a']);
  });

  test(
    'an orphan (doc nowhere after orphanAfter) is dropped with its file',
    () async {
      gateway.states['a'] = RemoteAttachmentState.absent;
      final o = await loaded();
      await o.enqueueAll(<OutboxFile>[file('a')]);
      advance(const Duration(hours: 1));
      await o.process();
      expect(o.pendingCount, 0);
      expect(File('${root.path}/attachment_outbox/u1/a').existsSync(), isFalse);
      expect(gateway.calls, <String>['state:a']);
    },
  );

  test(
    'already uploaded on the server → completes without uploading',
    () async {
      gateway.states['a'] = RemoteAttachmentState.uploaded;
      final o = await loaded();
      await o.enqueueAll(<OutboxFile>[file('a')]);
      await o.process();
      expect(gateway.calls, <String>['state:a']);
      expect(o.pendingCount, 0);
      expect(File('${root.path}/attachment_cache/a').existsSync(), isTrue);
    },
  );

  test(
    'upload done but the status update failed → retry only marks it',
    () async {
      gateway.markFailures['a'] = <String>['unavailable'];
      final o = await loaded();
      await o.enqueueAll(<OutboxFile>[file('a')]);
      await o.process();
      expect(o.statusOf('a')!.attempts, 1);
      advance(const Duration(seconds: 30));
      await o.process();
      expect(
        gateway.calls.where((String c) => c == 'upload:a'),
        hasLength(1),
        reason: 'never re-uploaded (Storage refuses overwrites)',
      );
      expect(gateway.marked, <String>['a']);
      expect(o.pendingCount, 0);
    },
  );

  test(
    'a denied upload whose object already exists counts as uploaded',
    () async {
      final o = await loaded();
      await o.enqueueAll(<OutboxFile>[file('a')]);
      gateway
        ..objects['companies/c1/attachments/a'] = (
          contentType: 'image/jpeg',
          meta: const <String, String>{},
          size: 1,
        )
        ..uploadFailures['a'] = <String>['unauthorized'];
      await o.process();
      expect(gateway.calls, <String>[
        'state:a',
        'upload:a',
        'exists:a',
        'mark:a',
      ]);
      expect(o.pendingCount, 0);
    },
  );

  test(
    'server unreachable → failure with backoff; wake() makes it due',
    () async {
      gateway.stateFailures['a'] = <String>['unavailable'];
      final o = await loaded();
      await o.enqueueAll(<OutboxFile>[file('a')]);
      await o.process();
      expect(o.statusOf('a')!.attempts, 1);
      expect(o.statusOf('a')!.nextAttemptAt, isNotNull);
      await o.wake();
      await o.process();
      expect(o.pendingCount, 0);
    },
  );

  test('a lost file parks the entry as failed', () async {
    final o = await loaded();
    await o.enqueueAll(<OutboxFile>[file('a')]);
    File('${root.path}/attachment_outbox/u1/a').deleteSync();
    await o.process();
    expect(o.statusOf('a')!.phase, OutboxPhase.failed);
    expect(o.statusOf('a')!.lastError, 'file-missing');
    expect(o.localFile('a'), isNull);
    // load() drops entries whose file is gone, so a restart cleans up.
    expect((await loaded()).pendingCount, 0);
  });

  test('discard drops the entry and its file; changes stream emits', () async {
    final o = await loaded();
    final seen = <int>[];
    final sub = o.changes.listen(
      (List<OutboxItemStatus> l) => seen.add(l.length),
    );
    await o.enqueueAll(<OutboxFile>[file('a'), file('b')]);
    await o.discard(<String>['a', 'nope']);
    expect(o.items.map((OutboxItemStatus s) => s.attachmentId), <String>['b']);
    expect(File('${root.path}/attachment_outbox/u1/a').existsSync(), isFalse);
    await o.discard(<String>['nope']); // no change
    await Future<void>.delayed(Duration.zero);
    expect(seen, <int>[2, 1]);
    await sub.cancel();
  });

  test('a corrupt manifest loads as an empty queue', () async {
    Directory('${root.path}/attachment_outbox/u1').createSync(recursive: true);
    File(
      '${root.path}/attachment_outbox/u1/manifest.json',
    ).writeAsStringSync('{not json');
    expect((await loaded()).pendingCount, 0);
    File('${root.path}/attachment_outbox/u1/manifest.json').writeAsStringSync(
      jsonEncode(<String, Object?>{
        'entries': <Object?>[
          'junk',
          <String, Object?>{'cid': 'c1'},
        ],
      }),
    );
    expect((await loaded()).pendingCount, 0);
  });

  test('a call during a run makes the run go round again', () async {
    final o = await loaded();
    await o.enqueueAll(<OutboxFile>[file('a')]);
    final run = o.process();
    await o.enqueueAll(<OutboxFile>[file('b')]);
    final second = o.process();
    await Future.wait(<Future<void>>[run, second]);
    expect(gateway.marked, <String>['a', 'b']);
  });

  test('dispose stops processing; files stay on disk', () async {
    final o = await loaded();
    await o.enqueueAll(<OutboxFile>[file('a')]);
    await o.dispose();
    o.kick();
    await o.process();
    expect(gateway.calls, isEmpty);
    expect((await loaded()).pendingCount, 1);
  });

  test('OutboxEntry JSON round-trip', () {
    final e = OutboxEntry(
      cid: 'c1',
      attachmentId: 'a',
      contentType: 'application/pdf',
      sizeBytes: 5,
      enqueuedAt: DateTime.utc(2026, 12, 2),
      fileUploaded: true,
    );
    final back = OutboxEntry.fromJson(
      jsonDecode(jsonEncode(e.toJson())) as Map<String, dynamic>,
    )!;
    expect(back.fileUploaded, isTrue);
    expect(back.enqueuedAt, e.enqueuedAt);
    expect(back.retry, e.retry);
    expect(OutboxEntry.fromJson(<String, dynamic>{'cid': 'c1'}), isNull);
  });
}
