import 'dart:math';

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
        interestLoans: cached.interestLoans,
        interestTransactions: cached.interestTransactions,
        contractEvents: cached.contractEvents,
        borrowers: cached.borrowers,
        promises: cached.promises,
        promiseTransactions: cached.promiseTransactions,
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
  /// - Q5 (Sprint 11d): `contracts` with `kind == 'interest'` (equality;
  ///   upfront docs omit the field).
  /// - Q6: the whole `contractEvents` collection (small, immutable).
  /// - Q7: every transaction of the interest loans with a Q1 row or an
  ///   owner event recorded in the range (`contractId in [...]`, 30 ids per
  ///   query), so the builder can replay their whole history.
  /// - Q8 (Sprint 7): the whole `borrowers` collection (name + phone).
  /// - Q9: `promises` with `recordedOnDate >= from` (single-field range):
  ///   the promises recorded in the range plus any later withdrawal of
  ///   them.
  /// - Q10: every transaction of the loans with a promise recorded in the
  ///   range, except the interest loans Q7 already read (`contractId in`,
  ///   30 ids per query), so each outcome sees the whole window.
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
    final q5 = _refs
        .contracts(cid)
        .where('kind', isEqualTo: ContractKind.interest.name)
        .get(options);
    final q6 = _refs.contractEvents(cid).get(options);
    final q8 = _refs.borrowers(cid).get(options);
    final q9 = _refs
        .promises(cid)
        .where('recordedOnDate', isGreaterThanOrEqualTo: range.from.toString())
        .get(options);
    // In parallel; the first failure is rethrown as-is.
    await Future.wait(<Future<Object?>>[q1, q2, q3, q4, q5, q6, q8, q9]);
    final transactions = _docs(await q1);
    final promises = _docs(await q9);
    final events = _docs(await q6);
    final touched = <String>{
      for (final t in transactions) t.contractId,
      for (final e in events)
        if (range.contains(istCivilDateOf(e.clientRecordedAt))) e.contractId,
    };
    final interestLoans = <Contract>[
      for (final c in _docs(await q5))
        if (touched.contains(c.id)) c,
    ];
    final ids = <String>[for (final c in interestLoans) c.id];
    final promiseIds = <String>{
      for (final p in promises)
        if (!p.isWithdrawal && range.contains(p.recordedOnDate)) p.contractId,
    }.difference(ids.toSet()).toList();
    final q7q10 = await Future.wait(<Future<List<LedgerTransaction>>>[
      _transactionsOf(cid, ids, options),
      _transactionsOf(cid, promiseIds, options),
    ]);
    final borrowers = _docs(await q8);
    return ReportData(
      transactions: transactions,
      createdContracts: _docs(await q2),
      cancelledContracts: _docs(await q3),
      transactionAttachments: _docs(await q4),
      interestLoans: interestLoans,
      interestTransactions: q7q10[0],
      contractEvents: <ContractEvent>[
        for (final e in events)
          if (ids.contains(e.contractId)) e,
      ],
      borrowers: <String, ReportBorrower>{
        for (final b in borrowers)
          b.id: ReportBorrower(name: b.name, phoneE164: b.phoneE164),
      },
      promises: promises,
      promiseTransactions: q7q10[1],
    );
  }

  /// Every transaction of [contractIds] (`contractId in`, [_inLimit] ids
  /// per query, in parallel).
  Future<List<LedgerTransaction>> _transactionsOf(
    String cid,
    List<String> contractIds,
    GetOptions options,
  ) async {
    final chunks = await Future.wait(<Future<QuerySnapshot<LedgerTransaction>>>[
      for (var i = 0; i < contractIds.length; i += _inLimit)
        _refs
            .transactions(cid)
            .where(
              'contractId',
              whereIn: contractIds.sublist(
                i,
                min(i + _inLimit, contractIds.length),
              ),
            )
            .get(options),
    ]);
    return <LedgerTransaction>[for (final s in chunks) ..._docs(s)];
  }

  /// Most values a Firestore `whereIn` takes.
  static const int _inLimit = 30;

  static List<T> _docs<T>(QuerySnapshot<T> s) => <T>[
    for (final d in s.docs) d.data(),
  ];
}
