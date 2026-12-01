import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';

/// A [FakeFirebaseFirestore] that records, per [WriteBatch], the paths it
/// wrote (Sprint 9b: proves the activity doc shares a commit with the
/// action). [offline] batches apply locally but never get a server ack.
final class PathRecordingFirestore extends FakeFirebaseFirestore {
  bool offline = false;
  final List<PathRecordingBatch> batches = <PathRecordingBatch>[];

  @override
  WriteBatch batch() {
    final b = PathRecordingBatch(super.batch(), this);
    batches.add(b);
    return b;
  }

  /// Batches created after index [from].
  List<PathRecordingBatch> since(int from) => batches.skip(from).toList();
}

final class PathRecordingBatch implements WriteBatch {
  PathRecordingBatch(this._inner, this._db);

  final WriteBatch _inner;
  final PathRecordingFirestore _db;
  final List<String> paths = <String>[];

  int get ops => paths.length;

  /// Paths of `companies/*/activity/*` docs in this batch.
  List<String> get activity => <String>[
    for (final p in paths)
      if (RegExp(r'^companies/[^/]+/activity/[^/]+$').hasMatch(p)) p,
  ];

  bool writes(String pathPart) => paths.any((String p) => p.contains(pathPart));

  @override
  Future<void> commit() {
    final applied = _inner.commit();
    return _db.offline ? Completer<void>().future : applied;
  }

  @override
  void delete(DocumentReference<Object?> document) {
    paths.add(document.path);
    _inner.delete(document);
  }

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {
    paths.add(document.path);
    _inner.set(document, data, options);
  }

  @override
  void update<T>(DocumentReference<T> document, T data) {
    paths.add(document.path);
    _inner.update(document, data);
  }
}

/// Every activity doc of company [cid], raw.
Future<List<Map<String, dynamic>>> activityDocs(
  FakeFirebaseFirestore db,
  String cid,
) async => <Map<String, dynamic>>[
  for (final d in (await db.collection('companies/$cid/activity').get()).docs)
    <String, dynamic>{...d.data(), 'id': d.id},
];
