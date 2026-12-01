import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/firebase/converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../domain/activity/activity_feed.dart';
import '../../../domain/models/models.dart';

/// One page of the feed, newest first. [cursor] is the last (oldest) doc,
/// for "Load older"; [hasMore] is true when the page was full.
final class ActivityPage {
  const ActivityPage({
    required this.events,
    required this.cursor,
    required this.hasMore,
  });

  final List<ActivityEvent> events;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
  final bool hasMore;
}

/// Reads `companies/{cid}/activity` (owners only; the rules deny
/// collectors). Writes happen only through `ActivityWriter`, inside each
/// action's batch.
///
/// Every feed query orders by `occurredAt` DESC. The optional filters use
/// only the three deployed composite indexes:
/// - `categories` CONTAINS + `occurredAt` DESC;
/// - `actorUid` ASC + `occurredAt` DESC;
/// - `categories` CONTAINS + `actorUid` ASC + `occurredAt` DESC.
///
/// The date range is a range on `occurredAt` itself, so it needs no extra
/// index. The badge query is single-field (`recordedAt`).
class ActivityRepository {
  ActivityRepository({required FirebaseFirestore firestore}) : _db = firestore;

  final FirebaseFirestore _db;

  /// Untyped on purpose: each doc is decoded on its own (see [_decode]), so
  /// a malformed or newer-schema entry is skipped instead of failing the
  /// whole snapshot.
  CollectionReference<Map<String, dynamic>> _col(String cid) =>
      _db.collection(FirestorePaths.activity(cid));

  /// Most entries the badge listener reads (own entries included).
  static const int badgeQueryLimit = activityBadgeCap + 1;

  /// The feed query for [filter] over [window] (null = any time).
  Query<Map<String, dynamic>> feedQuery(
    String cid, {
    ActivityCategory? category,
    String? actorUid,
    ActivityWindow? window,
  }) {
    Query<Map<String, dynamic>> q = _col(cid);
    if (category != null) {
      q = q.where('categories', arrayContains: category.name);
    }
    if (actorUid != null) q = q.where('actorUid', isEqualTo: actorUid);
    if (window != null) {
      q = q
          .where(
            'occurredAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(window.from),
          )
          .where('occurredAt', isLessThan: Timestamp.fromDate(window.to));
    }
    return q.orderBy('occurredAt', descending: true);
  }

  /// The newest page, live (new entries appear as they sync).
  Stream<ActivityPage> watchFirstPage(
    String cid, {
    ActivityCategory? category,
    String? actorUid,
    ActivityWindow? window,
    int limit = activityPageSize,
  }) => feedQuery(cid, category: category, actorUid: actorUid, window: window)
      .limit(limit)
      .snapshots()
      .map((QuerySnapshot<Map<String, dynamic>> s) => _page(s, limit));

  /// The page after [after] (one read, cache or server).
  Future<ActivityPage> fetchPageAfter(
    String cid,
    DocumentSnapshot<Map<String, dynamic>> after, {
    ActivityCategory? category,
    String? actorUid,
    ActivityWindow? window,
    int limit = activityPageSize,
  }) async {
    try {
      final s = await feedQuery(
        cid,
        category: category,
        actorUid: actorUid,
        window: window,
      ).startAfterDocument(after).limit(limit).get();
      return _page(s, limit);
    } on Object catch (e, st) {
      throw mapFirebaseException(e, st);
    }
  }

  /// Entries the server recorded after [since] (the unread badge), oldest
  /// first, at most [badgeQueryLimit]. The caller drops its own entries.
  Stream<List<ActivityEvent>> watchRecordedSince(String cid, DateTime since) =>
      _col(cid)
          .where('recordedAt', isGreaterThan: Timestamp.fromDate(since))
          .orderBy('recordedAt')
          .limit(badgeQueryLimit)
          .snapshots()
          .map((QuerySnapshot<Map<String, dynamic>> s) => _decode(s.docs));

  static ActivityPage _page(QuerySnapshot<Map<String, dynamic>> s, int limit) =>
      ActivityPage(
        events: _decode(s.docs),
        cursor: s.docs.isEmpty ? null : s.docs.last,
        hasMore: s.docs.length >= limit,
      );

  /// Decodes each doc on its own, so one malformed entry never breaks the
  /// feed (it is skipped and logged).
  static List<ActivityEvent> _decode(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final out = <ActivityEvent>[];
    for (final d in docs) {
      try {
        out.add(ModelCodecs.activity.fromFirestore(d, null));
      } on Object catch (e) {
        developer.log(
          'Skipped unreadable activity ${d.id}',
          name: 'activity',
          error: e,
        );
      }
    }
    return out;
  }
}
