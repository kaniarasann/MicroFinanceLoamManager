// Sprint 10c Task 36: the outbox triggers (start, connectivity regained).
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/sync/attachment_outbox.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/features/attachments/application/attachment_providers.dart';

import '../../core/sync/outbox_test_support.dart';

void main() {
  test('start kicks; offline → online wakes backed-off entries', () async {
    final tmp = Directory.systemTemp.createTempSync('runner');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final gateway = FakeStorageGateway()
      ..stateFailures['a'] = <String>['unavailable'];
    final outbox = AttachmentOutbox(
      root: tmp,
      uid: 'u1',
      gateway: gateway,
      clock: FixedClock.ist(2026, 12, 2),
      timer: TimerRecorder().call,
    );
    addTearDown(outbox.dispose);
    await outbox.load();
    await outbox.enqueueAll(<OutboxFile>[
      OutboxFile(
        cid: 'c1',
        attachmentId: 'a',
        sourcePath: sourceFile(tmp, 'a.src'),
        contentType: 'image/jpeg',
        sizeBytes: 2048,
      ),
    ]);
    final online = StreamController<bool>();
    final runner = AttachmentOutboxRunner()
      ..start(outbox, online.stream, listenLifecycle: false);
    expect(runner.isRunning, isTrue);
    await outbox.process(); // the start kick's run
    expect(gateway.calls, <String>['state:a']);
    expect(outbox.statusOf('a')!.nextAttemptAt, isNotNull);

    online.add(true); // already online: nothing
    await pumpEventQueue();
    expect(gateway.calls, hasLength(1));

    online
      ..add(false)
      ..add(true); // regained
    await pumpEventQueue();
    await outbox.process();
    expect(outbox.pendingCount, 0);
    expect(gateway.marked, <String>['a']);

    runner.dispose();
    expect(runner.isRunning, isFalse);
    await online.close();
  });

  // F5 (emulator 2026-12-03): runner start gives a failed entry one
  // automatic retry; restarting the runner in the same session does not.
  test('start retries a failed entry once per session', () async {
    final tmp = Directory.systemTemp.createTempSync('runner');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final clock = FixedClock(DateTime(2026, 12, 2, 10));
    final gateway = FakeStorageGateway()
      ..uploadFailures['a'] = List<String>.filled(
        4,
        'unauthorized',
        growable: true,
      );
    final outbox = AttachmentOutbox(
      root: tmp,
      uid: 'u1',
      gateway: gateway,
      clock: clock,
      timer: TimerRecorder().call,
    );
    addTearDown(outbox.dispose);
    await outbox.load();
    await outbox.enqueueAll(<OutboxFile>[
      OutboxFile(
        cid: 'c1',
        attachmentId: 'a',
        sourcePath: sourceFile(tmp, 'a.src'),
        contentType: 'image/jpeg',
        sizeBytes: 2048,
      ),
    ]);
    for (var i = 0; i < 3; i++) {
      await outbox.process();
      clock.now = clock.now.add(const Duration(hours: 1));
    }
    expect(outbox.statusOf('a')!.isFailed, isTrue);
    int uploads() => gateway.calls.where((String c) => c == 'upload:a').length;
    expect(uploads(), 3);

    final online = StreamController<bool>.broadcast();
    addTearDown(online.close);
    final runner = AttachmentOutboxRunner()
      ..start(outbox, online.stream, listenLifecycle: false);
    addTearDown(runner.dispose);
    await outbox.process();
    expect(uploads(), 4, reason: 'one automatic retry');
    expect(outbox.statusOf('a')!.isFailed, isTrue, reason: 'still denied');

    runner.start(outbox, online.stream, listenLifecycle: false);
    await outbox.process();
    expect(uploads(), 4, reason: 'no second automatic retry this session');
  });
}
