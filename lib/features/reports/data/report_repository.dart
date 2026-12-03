import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../core/firebase/converters.dart';
import '../../../domain/models/models.dart';
import '../../../domain/reports/report_model.dart';
import '../../../domain/reports/report_range.dart';

/// Reads the rows a report is built from (Sprint 9d, Section 2 §6).
///
/// Server first (`Source.server`), so older ranges that are not in the
/// phone's cache are complete. When the server cannot be reached the same
/// queries run against the cache and [ReportData.complete] is false ("may
/// be incomplete").
///
/// Every query is scoped to `companies/{cid}` and is a single-field range
/// or equality (no composite index). No aggregation queries: the totals are
/// computed by `domain/reports/report_builder.dart`.
class ReportRepository {
  ReportRepository({required FirebaseFirestore firestore})
    : _refs = TypedRefs(firestore);

  final TypedRefs _refs;

  /// Loads [range] for company [cid].
  Future<ReportData> load(String cid, ReportRange range) async {
    try {
      return await fetch(cid, range, Source.server);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') rethrow;
      final cached = await fetch(cid, range, Source.cache);
      return ReportData(
        transactions: cached.transactions,
        createdContracts: cached.createdContracts,
        cancelledContracts: cached.cancelledContracts,
        transactionAttachments: cached.transactionAttachments,
        complete: false,
      );
    }
  }

  /// Runs Q1–Q4 against [source]. Q4 shares the server-first / cache
  /// fallback (and so the "may be incomplete" flag) with Q1–Q3.
  ///
  /// - Q1: `transactions` with `paidOn` in the range (civil-date strings).
  /// - Q2: `contracts` with `createdAt` in [from 00:00 IST, to+1 00:00 IST).
  /// - Q3: `contracts` with `status == 'cancelled'` (few; dated later).
  /// - Q4: `attachments` with `parentKind == 'transaction'` and
  ///   `removed == false` (metadata only; equality, no composite index),
  ///   counted per `txId` by the builder.
  @visibleForTesting
  Future<ReportData> fetch(String cid, ReportRange range, Source source) async {
    final options = GetOptions(source: source);
    final q1 = _refs
        .transactions(cid)
        .where('paidOn', isGreaterThanOrEqualTo: range.from.toString())
        .where('paidOn', isLessThanOrEqualTo: range.to.toString())
        .get(options);
    final q2 = _refs
        .contracts(cid)
        .where(
          'createdAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(
            istStartOfDayUtc(range.from),
          ),
        )
        .where(
          'createdAt',
          isLessThan: Timestamp.fromDate(istStartOfDayUtc(range.to.addDays(1))),
        )
        .get(options);
    final q3 = _refs
        .contracts(cid)
        .where('status', isEqualTo: ContractStatus.cancelled.name)
        .get(options);
    final q4 = _refs
        .attachments(cid)
        .where('parentKind', isEqualTo: AttachmentParentKind.transaction.name)
        .where('removed', isEqualTo: false)
        .get(options);
    // In parallel; the first failure is rethrown as-is.
    await Future.wait(<Future<Object?>>[q1, q2, q3, q4]);
    return ReportData(
      transactions: _docs(await q1),
      createdContracts: _docs(await q2),
      cancelledContracts: _docs(await q3),
      transactionAttachments: _docs(await q4),
    );
  }

  static List<T> _docs<T>(QuerySnapshot<T> s) => <T>[
    for (final d in s.docs) d.data(),
  ];
}
