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
}
