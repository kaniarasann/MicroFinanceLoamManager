import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';

/// Fake Firestore that behaves like production with no (or a slow) server
/// ack: a batch commit is applied to the local cache at once, so snapshot
/// listeners fire, but the commit future never completes. The repository's
/// `awaitServerAck` grace (2 s) then times out and reports "queued".
///
/// This is the window in which a still-mounted form re-validates against
/// the post-write data.
class SlowAckFirestore extends FakeFirebaseFirestore {
  /// While false, batches commit like the plain fake (seeding).
  bool slowAck = false;

  @override
  WriteBatch batch() {
    final inner = super.batch();
    return slowAck ? _SlowAckBatch(inner) : inner;
  }
}

class _SlowAckBatch implements WriteBatch {
  _SlowAckBatch(this._inner);

  final WriteBatch _inner;

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) =>
      _inner.set<T>(document, data, options);

  @override
  void update<T>(DocumentReference<T> document, T data) =>
      _inner.update<T>(document, data);

  @override
  void delete(DocumentReference<Object?> document) => _inner.delete(document);

  @override
  Future<void> commit() async {
    await _inner.commit();
    // Applied locally; the server ack never arrives.
    await Completer<void>().future;
  }
}
