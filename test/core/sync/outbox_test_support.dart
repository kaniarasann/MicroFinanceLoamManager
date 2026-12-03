import 'dart:async';
import 'dart:io';

import 'package:nordic_ledger/core/sync/attachment_outbox.dart';

/// A scripted [StorageGateway]: every doc is on the server as pending
/// unless [states] says otherwise; [uploadFailures] / [stateFailures] /
/// [markFailures] hold error codes thrown (one per call) before success.
final class FakeStorageGateway implements StorageGateway {
  final Map<String, RemoteAttachmentState> states =
      <String, RemoteAttachmentState>{};
  final Map<String, List<String>> uploadFailures = <String, List<String>>{};
  final Map<String, List<String>> stateFailures = <String, List<String>>{};
  final Map<String, List<String>> markFailures = <String, List<String>>{};

  /// Every call, in order (`state:id`, `upload:id`, `mark:id`, ...).
  final List<String> calls = <String>[];

  /// Storage objects: path → (contentType, customMetadata, bytes).
  final Map<String, ({String contentType, Map<String, String> meta, int size})>
  objects =
      <String, ({String contentType, Map<String, String> meta, int size})>{};

  /// Ids marked uploaded.
  final List<String> marked = <String>[];

  bool downloadFails = false;

  static String _idOf(String path) => path.split('/').last;

  static void _maybeThrow(Map<String, List<String>> plan, String id) {
    final codes = plan[id];
    if (codes != null && codes.isNotEmpty) {
      throw StorageGatewayException(codes.removeAt(0));
    }
  }

  @override
  Future<RemoteAttachmentState> remoteState(
    String cid,
    String attachmentId,
  ) async {
    calls.add('state:$attachmentId');
    _maybeThrow(stateFailures, attachmentId);
    return states[attachmentId] ?? RemoteAttachmentState.pending;
  }

  @override
  Future<void> upload({
    required String storagePath,
    required File file,
    required String contentType,
    required Map<String, String> customMetadata,
  }) async {
    final id = _idOf(storagePath);
    calls.add('upload:$id');
    _maybeThrow(uploadFailures, id);
    if (!file.existsSync()) throw StateError('no file for $id');
    objects[storagePath] = (
      contentType: contentType,
      meta: customMetadata,
      size: file.lengthSync(),
    );
  }

  @override
  Future<bool> objectExists(String storagePath) async {
    calls.add('exists:${_idOf(storagePath)}');
    return objects.containsKey(storagePath);
  }

  @override
  Future<void> markUploaded(String cid, String attachmentId) async {
    calls.add('mark:$attachmentId');
    _maybeThrow(markFailures, attachmentId);
    marked.add(attachmentId);
    states[attachmentId] = RemoteAttachmentState.uploaded;
  }

  @override
  Future<void> download(String storagePath, File destination) async {
    calls.add('download:${_idOf(storagePath)}');
    if (downloadFails) throw const StorageGatewayException('unavailable');
    await destination.writeAsString('downloaded ${_idOf(storagePath)}');
  }
}

/// A [Timer] that never fires on its own.
final class FakeTimer implements Timer {
  FakeTimer(this.delay, this.callback);

  final Duration delay;
  final void Function() callback;
  bool _active = true;

  @override
  void cancel() => _active = false;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;
}

/// Records every timer the outbox arms.
final class TimerRecorder {
  final List<FakeTimer> timers = <FakeTimer>[];

  Timer call(Duration delay, void Function() callback) {
    final t = FakeTimer(delay, callback);
    timers.add(t);
    return t;
  }

  /// The delay of the last armed timer that is still active.
  Duration? get armed {
    final active = timers.where((FakeTimer t) => t.isActive);
    return active.isEmpty ? null : active.last.delay;
  }
}

/// Writes a source file of [bytes] bytes under [dir].
String sourceFile(Directory dir, String name, {int bytes = 2048}) {
  final f = File('${dir.path}/$name')
    ..createSync(recursive: true)
    ..writeAsBytesSync(List<int>.filled(bytes, 7));
  return f.path;
}
