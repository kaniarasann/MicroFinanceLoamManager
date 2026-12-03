import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import '../../domain/attachments/outbox_backoff.dart';
import '../firebase/firestore_paths.dart';
import '../time/ist_clock.dart';

/// The persistent attachment upload queue (Section 2 addendum 2026-12-02,
/// §3 "Outbox"). It is the only code that uploads attachment files.
///
/// - **Per uid:** files and `manifest.json` live in
///   `{root}/attachment_outbox/{uid}/`. Signing out keeps them; they resume
///   when the same uid signs in again.
/// - **Enqueue first:** [enqueueAll] copies every file and writes the
///   manifest (atomically: temp file + rename) **before** the caller
///   commits the Firestore batch. A copy failure throws and nothing is
///   written.
/// - **Processing** ([process]) is serialised: one file at a time, in
///   enqueue order. Each attempt first asks the server whether the
///   metadata doc has landed (the Storage rule reads it); only then is the
///   file uploaded and the doc marked uploaded. On success the file moves
///   to the view cache `{root}/attachment_cache/{id}`.
/// - **Retries:** `outbox_backoff.dart` (30 s → 2 min → 10 min → 30 min);
///   3 permission errors make an entry failed until [retry] (or the one
///   automatic [retryFailedOnce] of the next session).
/// - Uploads run only while the process is alive (no WorkManager); a
///   killed app resumes on its next launch.
final class AttachmentOutbox {
  AttachmentOutbox({
    required Directory root,
    required this.uid,
    required StorageGateway gateway,
    required Clock clock,
    OutboxTimerFactory? timer,
    this.orphanAfter = const Duration(hours: 1),
  }) : dir = Directory('${root.path}/attachment_outbox/$uid'),
       cacheDir = attachmentCacheDir(root),
       _gateway = gateway,
       _clock = clock,
       _timerFactory = timer ?? Timer.new;

  /// The signed-in user this outbox belongs to.
  final String uid;

  /// `{root}/attachment_outbox/{uid}`: the queued files and the manifest.
  final Directory dir;

  /// `{root}/attachment_cache`: uploaded and downloaded files.
  final Directory cacheDir;

  /// An entry whose metadata doc is on neither the server nor this
  /// device's cache this long after enqueue was never committed (the app
  /// died between the copy and the batch, or the batch was rejected): it is
  /// dropped with its file.
  final Duration orphanAfter;

  final StorageGateway _gateway;
  final Clock _clock;
  final OutboxTimerFactory _timerFactory;

  /// Enqueue order (insertion order of the map).
  final Map<String, OutboxEntry> _entries = <String, OutboxEntry>{};
  final StreamController<List<OutboxItemStatus>> _changes =
      StreamController<List<OutboxItemStatus>>.broadcast();

  Future<void> _manifestChain = Future<void>.value();
  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;
  String? _uploadingId;
  Timer? _timer;

  /// Entries [retryFailedOnce] already retried in this session.
  final Set<String> _autoRetried = <String>{};

  static const String _fileMissing = 'file-missing';

  /// The view cache directory under [root].
  static Directory attachmentCacheDir(Directory root) =>
      Directory('${root.path}/attachment_cache');

  File get _manifest => File('${dir.path}/manifest.json');

  File _fileOf(String id) => File('${dir.path}/$id');

  DateTime _now() => _clock.nowIst().toUtc();

  // ------------------------------------------------------------- reading

  /// Every queued entry, in enqueue order.
  List<OutboxItemStatus> get items => <OutboxItemStatus>[
    for (final e in _entries.values) _statusOf(e),
  ];

  /// Files on this device that have not uploaded yet (failed included).
  int get pendingCount => _entries.length;

  /// Emits [items] after every change.
  Stream<List<OutboxItemStatus>> get changes => _changes.stream;

  /// The status of [attachmentId], or null when it is not queued here.
  OutboxItemStatus? statusOf(String attachmentId) {
    final e = _entries[attachmentId];
    return e == null ? null : _statusOf(e);
  }

  /// The queued file of [attachmentId] (null when not queued here).
  File? localFile(String attachmentId) {
    if (!_entries.containsKey(attachmentId)) return null;
    final f = _fileOf(attachmentId);
    return f.existsSync() ? f : null;
  }

  OutboxItemStatus _statusOf(OutboxEntry e) => OutboxItemStatus(
    attachmentId: e.attachmentId,
    cid: e.cid,
    phase: e.retry.failed
        ? OutboxPhase.failed
        : e.attachmentId == _uploadingId
        ? OutboxPhase.uploading
        : OutboxPhase.waiting,
    attempts: e.retry.attempts,
    nextAttemptAt: e.retry.nextAttemptAt,
    lastError: e.retry.lastError,
  );

  // ------------------------------------------------------------- loading

  /// Reads the manifest (after a restart). A missing manifest is an empty
  /// queue; a corrupt one is logged and treated as empty, and entries whose
  /// file is gone are dropped.
  Future<void> load() async {
    await dir.create(recursive: true);
    _entries.clear();
    final f = _manifest;
    if (f.existsSync()) {
      try {
        final raw = jsonDecode(await f.readAsString());
        final list = raw is Map<String, dynamic> ? raw['entries'] : null;
        if (list is List) {
          for (final item in list) {
            if (item is! Map<String, dynamic>) continue;
            final e = OutboxEntry.fromJson(item);
            if (e == null || !_fileOf(e.attachmentId).existsSync()) continue;
            _entries[e.attachmentId] = e;
          }
        }
      } on Object catch (e, st) {
        developer.log(
          'Outbox manifest unreadable',
          name: 'attachments.outbox',
          error: e,
          stackTrace: st,
        );
      }
    }
    _emit();
  }

  // ------------------------------------------------------------ mutating

  /// Copies each file into the outbox and records it in the manifest, all
  /// or nothing. Throws [OutboxCopyException] (nothing is queued) when a
  /// copy or the manifest write fails. Call it **before** committing the
  /// Firestore batch that creates the metadata docs.
  Future<void> enqueueAll(List<OutboxFile> files) async {
    if (files.isEmpty) return;
    final copied = <File>[];
    try {
      await dir.create(recursive: true);
      for (final f in files) {
        final part = File('${dir.path}/${f.attachmentId}.part');
        await File(f.sourcePath).copy(part.path);
        copied.add(part);
        copied.add(await part.rename(_fileOf(f.attachmentId).path));
      }
      final now = _now();
      for (final f in files) {
        _entries[f.attachmentId] = OutboxEntry(
          cid: f.cid,
          attachmentId: f.attachmentId,
          contentType: f.contentType,
          sizeBytes: f.sizeBytes,
          enqueuedAt: now,
        );
      }
      await _persist();
    } on Object catch (e, st) {
      for (final f in files) {
        _entries.remove(f.attachmentId);
      }
      for (final c in copied) {
        await _deleteQuietly(c);
      }
      developer.log(
        'Outbox enqueue failed',
        name: 'attachments.outbox',
        error: e,
        stackTrace: st,
      );
      throw OutboxCopyException(e);
    }
    _emit();
  }

  /// Drops [attachmentIds] and their files (the batch that would have
  /// created their docs failed).
  Future<void> discard(Iterable<String> attachmentIds) async {
    var changed = false;
    for (final id in attachmentIds) {
      if (_entries.remove(id) != null) changed = true;
      await _deleteQuietly(_fileOf(id));
    }
    if (!changed) return;
    await _persist();
    _emit();
  }

  /// The user tapped Retry on [attachmentId]: counters reset, processed at
  /// once.
  Future<void> retry(String attachmentId) async {
    final e = _entries[attachmentId];
    if (e == null) return;
    _entries[attachmentId] = e.copyWith(retry: e.retry.retried());
    await _persist();
    _emit();
    kick();
  }

  /// The outbox started (app start, sign-in, runner start): every failed
  /// entry gets ONE automatic retry per outbox instance (one session), so
  /// it recovers once the server-side cause is fixed (e.g. a missing IAM
  /// role granted later) without a tap. It becomes due now with one
  /// permission denial left, so a further denial returns it to failed at
  /// once (no loop within a session); other errors back off as usual.
  /// A lost file (`file-missing`) is skipped: no retry can help it.
  ///
  /// The in-memory reset happens synchronously, so a [kick] right after
  /// this call (without awaiting it) already sees the entries due.
  Future<void> retryFailedOnce() async {
    var changed = false;
    for (final e in _entries.values.toList()) {
      if (!e.retry.failed || e.retry.lastError == _fileMissing) continue;
      if (!_autoRetried.add(e.attachmentId)) continue;
      _entries[e.attachmentId] = e.copyWith(
        retry: OutboxRetryState(
          attempts: e.retry.attempts,
          permissionDenials: outboxMaxPermissionDenials - 1,
          lastError: e.retry.lastError,
        ),
      );
      changed = true;
    }
    if (!changed) return;
    _emit();
    await _persist();
  }

  /// Connectivity came back: every entry that is not failed becomes due
  /// now (backoff counters kept), then the queue is processed.
  Future<void> wake() async {
    var changed = false;
    for (final e in _entries.values.toList()) {
      if (e.retry.failed || e.retry.nextAttemptAt == null) continue;
      _entries[e.attachmentId] = e.copyWith(
        retry: OutboxRetryState(
          attempts: e.retry.attempts,
          permissionDenials: e.retry.permissionDenials,
          lastError: e.retry.lastError,
        ),
      );
      changed = true;
    }
    if (changed) await _persist();
    kick();
  }

  /// Starts [process] without waiting for it.
  void kick() {
    if (_disposed) return;
    unawaited(process());
  }

  // ---------------------------------------------------------- processing

  /// Processes every due entry, one at a time, in enqueue order. A call
  /// while a run is in progress makes that run go round once more and
  /// returns its future.
  Future<void> process() {
    if (_disposed) return Future<void>.value();
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    final run = _run();
    _running = run;
    return run.whenComplete(() {
      _running = null;
      _scheduleTimer();
    });
  }

  Future<void> _run() async {
    do {
      _again = false;
      while (!_disposed) {
        final now = _now();
        final next = _entries.values
            .where((OutboxEntry e) => e.retry.isDue(now))
            .firstOrNull;
        if (next == null) break;
        await _attempt(next);
      }
    } while (_again && !_disposed);
  }

  Future<void> _attempt(OutboxEntry entry) async {
    final id = entry.attachmentId;
    _uploadingId = id;
    _emit();
    try {
      final state = await _gateway.remoteState(entry.cid, id);
      switch (state) {
        case RemoteAttachmentState.uploaded:
          await _complete(entry);
        case RemoteAttachmentState.absent
            when !_now().isBefore(entry.enqueuedAt.add(orphanAfter)):
          developer.log(
            'Outbox orphan $id dropped',
            name: 'attachments.outbox',
          );
          await discard(<String>[id]);
        case RemoteAttachmentState.absent || RemoteAttachmentState.localOnly:
          // The batch has not reached the server yet: not a failure.
          await _update(
            id,
            (OutboxEntry e) => e.copyWith(retry: e.retry.deferred(_now())),
          );
        case RemoteAttachmentState.pending:
          await _upload(entry);
      }
    } on StorageGatewayException catch (e) {
      await _fail(id, e.code);
    } on Object catch (e, st) {
      developer.log(
        'Outbox attempt failed',
        name: 'attachments.outbox',
        error: e,
        stackTrace: st,
      );
      await _fail(id, 'unknown');
    } finally {
      _uploadingId = null;
      _emit();
    }
  }

  Future<void> _upload(OutboxEntry entry) async {
    final id = entry.attachmentId;
    final path = FirestorePaths.attachmentStoragePath(entry.cid, id);
    if (!entry.fileUploaded) {
      final file = _fileOf(id);
      if (!file.existsSync()) {
        // Nothing left to upload: park it as failed (Retry won't help, but
        // the entry stays visible instead of vanishing silently).
        await _update(
          id,
          (OutboxEntry e) => e.copyWith(
            retry: const OutboxRetryState(
              permissionDenials: outboxMaxPermissionDenials,
              lastError: _fileMissing,
            ),
          ),
        );
        return;
      }
      try {
        await _gateway.upload(
          storagePath: path,
          file: file,
          contentType: entry.contentType,
          customMetadata: <String, String>{
            'cid': entry.cid,
            'attachmentId': id,
          },
        );
      } on StorageGatewayException catch (e) {
        // A create is never an overwrite: a denial may mean an earlier
        // attempt uploaded it but died before recording that.
        if (outboxFailureKindOf(e.code) != OutboxFailureKind.permissionDenied ||
            !await _gateway.objectExists(path)) {
          rethrow;
        }
      }
      await _update(id, (OutboxEntry e) => e.copyWith(fileUploaded: true));
    }
    await _gateway.markUploaded(entry.cid, id);
    await _complete(entry);
  }

  /// Moves the file to the view cache and drops the entry.
  Future<void> _complete(OutboxEntry entry) async {
    final id = entry.attachmentId;
    final file = _fileOf(id);
    if (file.existsSync()) {
      try {
        await cacheDir.create(recursive: true);
        final target = File('${cacheDir.path}/$id');
        if (target.existsSync()) await target.delete();
        try {
          await file.rename(target.path);
        } on FileSystemException {
          await file.copy(target.path);
          await file.delete();
        }
      } on Object catch (e, st) {
        developer.log(
          'Outbox cache move failed',
          name: 'attachments.outbox',
          error: e,
          stackTrace: st,
        );
        await _deleteQuietly(file);
      }
    }
    _entries.remove(id);
    await _persist();
  }

  Future<void> _fail(String id, String code) => _update(
    id,
    (OutboxEntry e) =>
        e.copyWith(retry: e.retry.afterFailure(_now(), errorCode: code)),
  );

  Future<void> _update(String id, OutboxEntry Function(OutboxEntry) f) async {
    final e = _entries[id];
    if (e == null) return; // discarded meanwhile
    _entries[id] = f(e);
    await _persist();
  }

  // --------------------------------------------------------------- timer

  /// Arms one timer for the earliest future attempt.
  void _scheduleTimer() {
    _timer?.cancel();
    _timer = null;
    if (_disposed) return;
    DateTime? earliest;
    for (final e in _entries.values) {
      final next = e.retry.nextAttemptAt;
      if (e.retry.failed || next == null) continue;
      if (earliest == null || next.isBefore(earliest)) earliest = next;
    }
    if (earliest == null) return;
    final wait = earliest.difference(_now());
    _timer = _timerFactory(wait.isNegative ? Duration.zero : wait, kick);
  }

  // ------------------------------------------------------------ manifest

  /// Writes the manifest atomically (temp file + rename), serialised so
  /// writes never interleave. Each write snapshots the current entries.
  Future<void> _persist() {
    final next = _manifestChain.then((_) => _writeManifest());
    _manifestChain = next.catchError((Object _) {});
    return next;
  }

  Future<void> _writeManifest() async {
    await dir.create(recursive: true);
    final json = jsonEncode(<String, Object?>{
      'version': 1,
      'entries': <Map<String, Object?>>[
        for (final e in _entries.values) e.toJson(),
      ],
    });
    final tmp = File('${_manifest.path}.tmp');
    await tmp.writeAsString(json, flush: true);
    await tmp.rename(_manifest.path);
  }

  static Future<void> _deleteQuietly(File f) async {
    try {
      if (f.existsSync()) await f.delete();
    } on Object {
      // Best effort.
    }
  }

  void _emit() {
    if (_disposed || _changes.isClosed) return;
    _changes.add(items);
  }

  /// Stops the timer and the change stream. Queued files stay on disk.
  Future<void> dispose() async {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    await _changes.close();
  }
}

/// Creates the backoff timer (injectable so tests can capture the delay).
typedef OutboxTimerFactory =
    Timer Function(Duration delay, void Function() callback);

/// Where the metadata doc of a queued file is.
enum RemoteAttachmentState {
  /// On the server with status `pending`: upload now.
  pending,

  /// On the server with status `uploaded` (an earlier run finished).
  uploaded,

  /// Only in this device's cache: the batch is still queued.
  localOnly,

  /// Neither on the server nor in the local cache.
  absent,
}

/// A failed Storage / Firestore call, with its Firebase error code
/// (`unauthorized`, `permission-denied`, `unavailable`, ...).
final class StorageGatewayException implements Exception {
  const StorageGatewayException(this.code, [this.message]);

  final String code;
  final String? message;

  @override
  String toString() => 'StorageGatewayException($code: $message)';
}

/// The cloud side of the outbox and the file cache, abstracted so both can
/// be tested without Firebase. Every method throws
/// [StorageGatewayException] on a Firebase error.
abstract interface class StorageGateway {
  /// The metadata doc's state, read from the **server**
  /// (`Source.server`), falling back to the local cache to tell
  /// [RemoteAttachmentState.localOnly] from [RemoteAttachmentState.absent].
  Future<RemoteAttachmentState> remoteState(String cid, String attachmentId);

  /// `putFile` with `contentType` and `customMetadata {cid, attachmentId}`.
  Future<void> upload({
    required String storagePath,
    required File file,
    required String contentType,
    required Map<String, String> customMetadata,
  });

  /// Whether the Storage object exists (an earlier upload finished).
  Future<bool> objectExists(String storagePath);

  /// `{status: 'uploaded', uploadedAt: serverTimestamp}` on the doc.
  Future<void> markUploaded(String cid, String attachmentId);

  /// Downloads the object to [destination].
  Future<void> download(String storagePath, File destination);
}

/// A file to enqueue.
final class OutboxFile {
  const OutboxFile({
    required this.cid,
    required this.attachmentId,
    required this.sourcePath,
    required this.contentType,
    required this.sizeBytes,
  });

  final String cid;
  final String attachmentId;
  final String sourcePath;
  final String contentType;
  final int sizeBytes;
}

/// The file could not be copied into the outbox (nothing was queued).
final class OutboxCopyException implements Exception {
  const OutboxCopyException(this.cause);

  final Object cause;

  @override
  String toString() => 'OutboxCopyException($cause)';
}

/// One manifest entry.
final class OutboxEntry {
  const OutboxEntry({
    required this.cid,
    required this.attachmentId,
    required this.contentType,
    required this.sizeBytes,
    required this.enqueuedAt,
    this.retry = OutboxRetryState.initial,
    this.fileUploaded = false,
  });

  final String cid;
  final String attachmentId;
  final String contentType;
  final int sizeBytes;

  /// UTC.
  final DateTime enqueuedAt;
  final OutboxRetryState retry;

  /// The Storage upload finished; only the status update is left.
  final bool fileUploaded;

  OutboxEntry copyWith({OutboxRetryState? retry, bool? fileUploaded}) =>
      OutboxEntry(
        cid: cid,
        attachmentId: attachmentId,
        contentType: contentType,
        sizeBytes: sizeBytes,
        enqueuedAt: enqueuedAt,
        retry: retry ?? this.retry,
        fileUploaded: fileUploaded ?? this.fileUploaded,
      );

  Map<String, Object?> toJson() => <String, Object?>{
    'cid': cid,
    'attachmentId': attachmentId,
    'contentType': contentType,
    'sizeBytes': sizeBytes,
    'enqueuedAt': enqueuedAt.toUtc().toIso8601String(),
    'fileUploaded': fileUploaded,
    ...retry.toJson(),
  };

  /// Null when a required field is missing or malformed.
  static OutboxEntry? fromJson(Map<String, dynamic> json) {
    final cid = json['cid'];
    final id = json['attachmentId'];
    final type = json['contentType'];
    final size = json['sizeBytes'];
    final at = json['enqueuedAt'];
    final enqueuedAt = at is String ? DateTime.tryParse(at)?.toUtc() : null;
    if (cid is! String ||
        id is! String ||
        type is! String ||
        size is! int ||
        enqueuedAt == null) {
      return null;
    }
    return OutboxEntry(
      cid: cid,
      attachmentId: id,
      contentType: type,
      sizeBytes: size,
      enqueuedAt: enqueuedAt,
      retry: OutboxRetryState.fromJson(json),
      fileUploaded: json['fileUploaded'] == true,
    );
  }
}

/// What the UI shows for a file queued on this device.
enum OutboxPhase {
  /// Waiting to upload (or waiting for the next retry).
  waiting,

  /// Uploading now.
  uploading,

  /// Gave up after repeated permission errors: "Upload failed · Retry".
  failed,
}

/// The outbox state of one attachment on this device.
final class OutboxItemStatus {
  const OutboxItemStatus({
    required this.attachmentId,
    required this.cid,
    required this.phase,
    this.attempts = 0,
    this.nextAttemptAt,
    this.lastError,
  });

  final String attachmentId;
  final String cid;
  final OutboxPhase phase;

  /// Failed attempts so far.
  final int attempts;

  /// When the next automatic attempt is due (UTC), null when due now or
  /// failed.
  final DateTime? nextAttemptAt;
  final String? lastError;

  bool get isFailed => phase == OutboxPhase.failed;

  /// Waiting after at least one failed attempt ("retrying").
  bool get isRetrying => phase == OutboxPhase.waiting && attempts > 0;

  @override
  bool operator ==(Object other) =>
      other is OutboxItemStatus &&
      other.attachmentId == attachmentId &&
      other.cid == cid &&
      other.phase == phase &&
      other.attempts == attempts &&
      other.nextAttemptAt == nextAttemptAt &&
      other.lastError == lastError;

  @override
  int get hashCode =>
      Object.hash(attachmentId, cid, phase, attempts, nextAttemptAt, lastError);
}
