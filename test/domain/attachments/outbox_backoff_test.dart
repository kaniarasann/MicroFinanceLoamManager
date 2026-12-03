import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/attachments/outbox_backoff.dart';

void main() {
  final t = DateTime.utc(2026, 12, 2, 8);

  test('outboxBackoffDelay: 30 s → 2 min → 10 min → 30 min cap', () {
    expect(outboxBackoffDelay(-1), Duration.zero);
    expect(outboxBackoffDelay(0), Duration.zero);
    expect(outboxBackoffDelay(1), const Duration(seconds: 30));
    expect(outboxBackoffDelay(2), const Duration(minutes: 2));
    expect(outboxBackoffDelay(3), const Duration(minutes: 10));
    expect(outboxBackoffDelay(4), const Duration(minutes: 30));
    expect(outboxBackoffDelay(50), const Duration(minutes: 30));
  });

  test('outboxFailureKindOf', () {
    for (final c in <String>[
      'permission-denied',
      'unauthorized',
      'storage/unauthorized',
      'firestore/PERMISSION-DENIED',
    ]) {
      expect(
        outboxFailureKindOf(c),
        OutboxFailureKind.permissionDenied,
        reason: c,
      );
    }
    for (final c in <String?>[null, '', 'unavailable', 'storage/retry-limit']) {
      expect(outboxFailureKindOf(c), OutboxFailureKind.other, reason: c);
    }
  });

  group('OutboxRetryState', () {
    test('a new entry is due at once', () {
      const s = OutboxRetryState.initial;
      expect(s.isDue(t), isTrue);
      expect(s.failed, isFalse);
      expect(s.attempts, 0);
    });

    test('other errors back off and keep retrying forever', () {
      var s = OutboxRetryState.initial;
      final expected = <Duration>[
        const Duration(seconds: 30),
        const Duration(minutes: 2),
        const Duration(minutes: 10),
        const Duration(minutes: 30),
        const Duration(minutes: 30),
        const Duration(minutes: 30),
      ];
      for (final delay in expected) {
        s = s.afterFailure(t, errorCode: 'unavailable');
        expect(s.nextAttemptAt, t.add(delay));
        expect(s.failed, isFalse);
        expect(s.lastError, 'unavailable');
      }
      expect(s.attempts, 6);
      expect(s.permissionDenials, 0);
    });

    test('isDue respects nextAttemptAt', () {
      final s = OutboxRetryState.initial.afterFailure(t);
      expect(s.isDue(t), isFalse);
      expect(s.isDue(t.add(const Duration(seconds: 29))), isFalse);
      expect(s.isDue(t.add(const Duration(seconds: 30))), isTrue);
      expect(s.isDue(t.add(const Duration(minutes: 5))), isTrue);
    });

    test('3 permission errors make the entry failed', () {
      var s = OutboxRetryState.initial
          .afterFailure(t, errorCode: 'storage/unauthorized')
          .afterFailure(t, errorCode: 'unavailable')
          .afterFailure(t, errorCode: 'permission-denied');
      expect(s.permissionDenials, 2);
      expect(s.failed, isFalse);
      expect(s.nextAttemptAt, t.add(const Duration(minutes: 10)));
      s = s.afterFailure(t, errorCode: 'unauthorized');
      expect(s.permissionDenials, 3);
      expect(s.failed, isTrue);
      expect(s.nextAttemptAt, isNull);
      expect(s.isDue(t.add(const Duration(days: 1))), isFalse);
    });

    test('Retry resets the entry', () {
      final s = OutboxRetryState.initial
          .afterFailure(t, errorCode: 'unauthorized')
          .afterFailure(t, errorCode: 'unauthorized')
          .afterFailure(t, errorCode: 'unauthorized');
      expect(s.failed, isTrue);
      final r = s.retried();
      expect(r, OutboxRetryState.initial);
      expect(r.isDue(t), isTrue);
    });

    test('deferred waits the next slot without counting a failure', () {
      final s = OutboxRetryState.initial.deferred(t);
      expect(s.attempts, 0);
      expect(s.nextAttemptAt, t.add(const Duration(seconds: 30)));
      final s2 = OutboxRetryState.initial
          .afterFailure(t, errorCode: 'x')
          .deferred(t);
      expect(s2.attempts, 1);
      expect(s2.lastError, 'x');
      expect(s2.nextAttemptAt, t.add(const Duration(minutes: 2)));
    });

    test('JSON round trip and tolerant read', () {
      final s = OutboxRetryState.initial
          .afterFailure(t, errorCode: 'unauthorized')
          .afterFailure(t);
      expect(OutboxRetryState.fromJson(s.toJson()), s);
      expect(
        OutboxRetryState.fromJson(OutboxRetryState.initial.toJson()),
        OutboxRetryState.initial,
      );
      expect(
        OutboxRetryState.fromJson(const <String, Object?>{
          'attempts': 'x',
          'permissionDenials': null,
          'nextAttemptAt': 'not a date',
          'lastError': 3,
        }),
        OutboxRetryState.initial,
      );
      expect(
        OutboxRetryState.fromJson(<String, Object?>{
          'nextAttemptAt': '2026-12-02T13:30:00.000+05:30',
        }).nextAttemptAt,
        t,
      );
    });

    test('equality, hashCode and toString', () {
      final a = OutboxRetryState(attempts: 1, nextAttemptAt: t);
      final b = OutboxRetryState(attempts: 1, nextAttemptAt: t);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == OutboxRetryState(attempts: 2, nextAttemptAt: t), isFalse);
      expect(a == const OutboxRetryState(attempts: 1), isFalse);
      // ignore: unrelated_type_equality_checks
      expect(a == 'x', isFalse);
      expect(a.toString(), contains('attempts: 1'));
    });
  });
}
