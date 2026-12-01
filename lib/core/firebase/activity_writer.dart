import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/activity_event.dart';
import 'chunked_batch.dart';
import 'converters.dart';
import 'firestore_paths.dart';

/// The only place that serialises an [ActivityEvent] (Sprint 9b).
///
/// Every user action adds exactly one entry, in the same [WriteBatch] (or
/// [Transaction]) as the action's commit point, so the two always land
/// together, including offline. `recordedAt` is `serverTimestamp()` (the
/// rules require `== request.time`). Null fields are omitted, so the
/// rules' `get(field, default)` checks see absent keys, never nulls.
final class ActivityWriter {
  const ActivityWriter(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> ref(String cid, String id) =>
      _db.doc(FirestorePaths.activityDoc(cid, id));

  /// The stored map of [e].
  static Map<String, Object?> toFirestore(ActivityEvent e) {
    final data = ModelCodecs.activity.toFirestore(e, null)
      ..removeWhere((String _, Object? v) => v == null);
    final changes = data['changes'];
    if (changes is List) {
      data['changes'] = <Map<String, Object?>>[
        for (final c in changes)
          if (c is Map<String, dynamic>)
            <String, Object?>{
              for (final entry in c.entries)
                if (entry.value != null) entry.key: entry.value,
            },
      ];
    }
    return data;
  }

  void addTo(WriteBatch batch, String cid, ActivityEvent e) =>
      batch.set(ref(cid, e.id), toFirestore(e));

  void addToTx(Transaction tx, String cid, ActivityEvent e) =>
      tx.set(ref(cid, e.id), toFirestore(e));

  /// [addTo] as a one-op [BatchOp] for `ChunkedBatch.primary` and the
  /// chunk planners.
  BatchOp asOp(String cid, ActivityEvent e) =>
      (WriteBatch b) => addTo(b, cid, e);
}
