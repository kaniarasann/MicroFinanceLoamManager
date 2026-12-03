/// Pure retry policy for the attachment upload outbox (Section 2 addendum
/// 2026-12-02, §3 "Backoff"). The outbox persists [OutboxRetryState] in its
/// manifest and asks it when an entry is next due. "Now" is always passed
/// in; nothing here reads a clock.
library;

/// Delays after the 1st, 2nd, 3rd and later failed attempts.
const List<Duration> outboxBackoffSchedule = <Duration>[
  Duration(seconds: 30),
  Duration(minutes: 2),
  Duration(minutes: 10),
  Duration(minutes: 30),
];

/// Permission errors tolerated before an entry is marked failed (the rules
/// may not have propagated yet, or the parent doc has not synced).
const int outboxMaxPermissionDenials = 3;

/// The delay before the next attempt after [failures] failed attempts:
/// 30 s → 2 min → 10 min → 30 min (cap). Zero when nothing has failed.
Duration outboxBackoffDelay(int failures) {
  if (failures <= 0) return Duration.zero;
  final i = failures > outboxBackoffSchedule.length
      ? outboxBackoffSchedule.length - 1
      : failures - 1;
  return outboxBackoffSchedule[i];
}

/// How an upload attempt failed.
enum OutboxFailureKind {
  /// Storage `permission-denied` / `unauthorized` (or Firestore
  /// `permission-denied` on the status update).
  permissionDenied,

  /// Anything else (network, timeout, server): retried forever.
  other,
}

/// The failure kind of a Firebase error [code] (`unauthorized`,
/// `permission-denied`, optionally prefixed like `storage/unauthorized`).
OutboxFailureKind outboxFailureKindOf(String? code) {
  final c = code?.toLowerCase() ?? '';
  final bare = c.contains('/') ? c.substring(c.lastIndexOf('/') + 1) : c;
  return bare == 'unauthorized' || bare == 'permission-denied'
      ? OutboxFailureKind.permissionDenied
      : OutboxFailureKind.other;
}

/// The retry bookkeeping of one outbox entry.
final class OutboxRetryState {
  const OutboxRetryState({
    this.attempts = 0,
    this.permissionDenials = 0,
    this.nextAttemptAt,
    this.lastError,
  });

  /// A new entry, due at once.
  static const OutboxRetryState initial = OutboxRetryState();

  /// Failed attempts so far.
  final int attempts;

  /// Permission errors so far; [outboxMaxPermissionDenials] makes the entry
  /// [failed].
  final int permissionDenials;

  /// When the entry is next due (UTC); null = now. Null too once [failed].
  final DateTime? nextAttemptAt;

  /// The last error code, for diagnostics.
  final String? lastError;

  /// No more automatic retries; the UI shows "Upload failed · Retry".
  bool get failed => permissionDenials >= outboxMaxPermissionDenials;

  /// Whether the entry should be attempted at [now].
  bool isDue(DateTime now) {
    if (failed) return false;
    final next = nextAttemptAt;
    return next == null || !next.isAfter(now);
  }

  /// The state after an attempt at [now] failed with [errorCode].
  OutboxRetryState afterFailure(DateTime now, {String? errorCode}) {
    final kind = outboxFailureKindOf(errorCode);
    final denials =
        permissionDenials +
        (kind == OutboxFailureKind.permissionDenied ? 1 : 0);
    final failures = attempts + 1;
    final next = OutboxRetryState(
      attempts: failures,
      permissionDenials: denials,
      lastError: errorCode,
    );
    if (next.failed) return next;
    return OutboxRetryState(
      attempts: failures,
      permissionDenials: denials,
      nextAttemptAt: now.add(outboxBackoffDelay(failures)),
      lastError: errorCode,
    );
  }

  /// A deferral at [now] that is not a failure (e.g. the metadata doc is
  /// not on the server yet): the next slot of the schedule, counters kept.
  OutboxRetryState deferred(DateTime now) => OutboxRetryState(
    attempts: attempts,
    permissionDenials: permissionDenials,
    nextAttemptAt: now.add(outboxBackoffDelay(attempts + 1)),
    lastError: lastError,
  );

  /// The user tapped Retry: counters reset, due at once.
  OutboxRetryState retried() => initial;

  /// Manifest form.
  Map<String, Object?> toJson() => <String, Object?>{
    'attempts': attempts,
    'permissionDenials': permissionDenials,
    'nextAttemptAt': nextAttemptAt?.toUtc().toIso8601String(),
    'lastError': lastError,
  };

  /// Reads [toJson]'s output; missing or malformed fields fall back to the
  /// initial values.
  factory OutboxRetryState.fromJson(Map<String, Object?> json) {
    final next = json['nextAttemptAt'];
    final attempts = json['attempts'];
    final denials = json['permissionDenials'];
    final error = json['lastError'];
    return OutboxRetryState(
      attempts: attempts is int ? attempts : 0,
      permissionDenials: denials is int ? denials : 0,
      nextAttemptAt: next is String ? DateTime.tryParse(next)?.toUtc() : null,
      lastError: error is String ? error : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is OutboxRetryState &&
      other.attempts == attempts &&
      other.permissionDenials == permissionDenials &&
      other.nextAttemptAt == nextAttemptAt &&
      other.lastError == lastError;

  @override
  int get hashCode =>
      Object.hash(attempts, permissionDenials, nextAttemptAt, lastError);

  @override
  String toString() =>
      'OutboxRetryState(attempts: $attempts, denials: $permissionDenials, '
      'next: $nextAttemptAt, failed: $failed)';
}
