import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/firebase/converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/models/models.dart';
import 'onboarding_queue.dart';

/// Read side of the ledger, shared by Borrowers, Contracts, Dashboard,
/// Calendar and Overdue (Section 2, "Offline-first data flow").
///
/// - Live, company-scoped listeners for the working set:
///   [watchActiveContracts], [watchActiveInstallments],
///   [watchActiveTransactions]. Persistence serves them offline.
/// - On-demand queries for history: a borrower's closed / rolled-over
///   contracts and their transactions, and one contract's docs (any
///   status).
///
/// No aggregation queries: every figure is computed from these snapshots by
/// `lib/domain/ledger/`.
class LedgerSnapshotRepository {
  LedgerSnapshotRepository({required FirebaseFirestore firestore})
    : _db = firestore,
      _refs = TypedRefs(firestore);

  final FirebaseFirestore _db;

  final TypedRefs _refs;

  /// Statuses that count as history (closed tab).
  static const List<String> historyStatuses = <String>['closed', 'rolledOver'];

  /// Statuses of a borrower's non-active loans: the Closed tab plus the
  /// Cancelled tab (Task 17b). Same (status, borrowerId) index.
  static const List<String> borrowerHistoryStatuses = <String>[
    'closed',
    'rolledOver',
    'cancelled',
  ];

  static List<T> _docs<T>(QuerySnapshot<T> s) => <T>[
    for (final d in s.docs) d.data(),
  ];

  // ------------------------------------------------------ live working set

  /// `contracts` where `status == 'active'`.
  Stream<List<Contract>> watchActiveContracts(String cid) => _refs
      .contracts(cid)
      .where('status', isEqualTo: ContractStatus.active.name)
      .snapshots()
      .map(_docs);

  /// `installments` where `contractActive == true`.
  Stream<List<Installment>> watchActiveInstallments(String cid) => _refs
      .installments(cid)
      .where('contractActive', isEqualTo: true)
      .snapshots()
      .map(_docs);

  /// `transactions` where `contractActive == true`.
  Stream<List<LedgerTransaction>> watchActiveTransactions(String cid) => _refs
      .transactions(cid)
      .where('contractActive', isEqualTo: true)
      .snapshots()
      .map(_docs);

  /// Every `contractEvents` doc of the company (Sprint 11: owner actions on
  /// interest loans). A whole-collection listener: the collection is small
  /// (a few events per interest loan) and immutable, and the active-set
  /// projections need the events of every active interest loan.
  Stream<List<ContractEvent>> watchContractEvents(String cid) =>
      _refs.contractEvents(cid).snapshots().map(_docs);

  /// One contract's events, oldest first (index `contractEvents
  /// (contractId, clientRecordedAt)`).
  Stream<List<ContractEvent>> watchContractEventsOf(
    String cid,
    String contractId,
  ) => _refs
      .contractEvents(cid)
      .where('contractId', isEqualTo: contractId)
      .orderBy('clientRecordedAt')
      .snapshots()
      .map(_docs);

  /// Every transaction of the contracts [contractIds] (any status), in
  /// single-field `whereIn` chunks of 30 merged into one list. Feeds the
  /// replays of closed interest loans (their full history is needed, not
  /// just the chart window). Emits once every chunk has delivered.
  Stream<List<LedgerTransaction>> watchTransactionsOfContracts(
    String cid,
    List<String> contractIds,
  ) {
    if (contractIds.isEmpty) {
      return Stream<List<LedgerTransaction>>.value(const <LedgerTransaction>[]);
    }
    final chunks = <List<String>>[
      for (var i = 0; i < contractIds.length; i += 30)
        contractIds.sublist(
          i,
          i + 30 > contractIds.length ? contractIds.length : i + 30,
        ),
    ];
    if (chunks.length == 1) {
      return _refs
          .transactions(cid)
          .where('contractId', whereIn: chunks.first)
          .snapshots()
          .map(_docs);
    }
    return combineLatestLists<LedgerTransaction>(
      <Stream<List<LedgerTransaction>>>[
        for (final ids in chunks)
          _refs
              .transactions(cid)
              .where('contractId', whereIn: ids)
              .snapshots()
              .map(_docs),
      ],
    );
  }

  // ------------------------------------------------------ dashboard history

  /// The company's closed and rolled-over contracts (single-field `in`
  /// query, no composite index). Feeds lifetime net disbursed / collected
  /// and the "Excess to review" indicator.
  Stream<List<Contract>> watchHistoryContracts(String cid) => _refs
      .contracts(cid)
      .where('status', whereIn: historyStatuses)
      .snapshots()
      .map(_docs);

  /// Transactions of inactive contracts with `paidOn >= since` (the chart
  /// window). Served by the existing (contractActive ASC, paidOn DESC)
  /// index.
  Stream<List<LedgerTransaction>> watchHistoryTransactions(
    String cid,
    CivilDate since,
  ) => _refs
      .transactions(cid)
      .where('contractActive', isEqualTo: false)
      .where('paidOn', isGreaterThanOrEqualTo: since.toString())
      .orderBy('paidOn', descending: true)
      .snapshots()
      .map(_docs);

  /// Installments of inactive contracts with `dueDate >= since` (the
  /// chart window). Served by the existing (contractActive ASC, dueDate
  /// ASC) index.
  Stream<List<Installment>> watchHistoryInstallments(
    String cid,
    CivilDate since,
  ) => _refs
      .installments(cid)
      .where('contractActive', isEqualTo: false)
      .where('dueDate', isGreaterThanOrEqualTo: since.toString())
      .orderBy('dueDate')
      .snapshots()
      .map(_docs);

  // ------------------------------------------------------ on demand

  /// A borrower's closed, rolled-over and cancelled contracts.
  Stream<List<Contract>> watchBorrowerHistoryContracts(
    String cid,
    String borrowerId,
  ) => _refs
      .contracts(cid)
      .where('borrowerId', isEqualTo: borrowerId)
      .where('status', whereIn: borrowerHistoryStatuses)
      .snapshots()
      .map(_docs);

  /// Transactions of a borrower's inactive (closed / rolled-over)
  /// contracts. Active ones come from [watchActiveTransactions].
  Stream<List<LedgerTransaction>> watchBorrowerHistoryTransactions(
    String cid,
    String borrowerId,
  ) => _refs
      .transactions(cid)
      .where('borrowerId', isEqualTo: borrowerId)
      .where('contractActive', isEqualTo: false)
      .snapshots()
      .map(_docs);

  /// Installments of a borrower's inactive contracts (the reliability
  /// score replays closed upfront loans in full: a FIFO allocation needs
  /// every row, not just the window). Two equality filters: served by the
  /// automatic single-field indexes (no composite).
  Stream<List<Installment>> watchBorrowerHistoryInstallments(
    String cid,
    String borrowerId,
  ) => _refs
      .installments(cid)
      .where('borrowerId', isEqualTo: borrowerId)
      .where('contractActive', isEqualTo: false)
      .snapshots()
      .map(_docs);

  /// One contract, any status (null when missing).
  Stream<Contract?> watchContract(String cid, String contractId) => _refs
      .contract(cid, contractId)
      .snapshots()
      .map((DocumentSnapshot<Contract> s) => s.exists ? s.data() : null);

  /// One contract's installments, any status.
  Stream<List<Installment>> watchContractInstallments(
    String cid,
    String contractId,
  ) => _refs
      .installments(cid)
      .where('contractId', isEqualTo: contractId)
      .snapshots()
      .map(_docs);

  /// One contract's transactions, any status.
  Stream<List<LedgerTransaction>> watchContractTransactions(
    String cid,
    String contractId,
  ) => _refs
      .transactions(cid)
      .where('contractId', isEqualTo: contractId)
      .snapshots()
      .map(_docs);

  /// One contract's onboarding sync list, or null when it has none.
  Stream<OnboardingQueue?> watchOnboardingQueue(
    String cid,
    String contractId,
  ) => _db.doc(FirestorePaths.onboardingQueue(cid, contractId)).snapshots().map(
    (DocumentSnapshot<Map<String, dynamic>> s) {
      final data = s.data();
      return data == null ? null : OnboardingQueue.fromFirestore(data);
    },
  );

  /// The company's pending sync lists with the snapshot's
  /// `hasPendingWrites`. Emits on metadata changes too; the resumer
  /// filters with `resumeTriggerChanged`, so it fires only when the id set
  /// changes or local writes reach the server (true → false).
  Stream<PendingQueues> watchPendingOnboardingQueues(String cid) => _db
      .collection(FirestorePaths.onboardingQueues(cid))
      .where('status', isEqualTo: OnboardingQueueStatus.pending.name)
      .snapshots(includeMetadataChanges: true)
      .map(
        (QuerySnapshot<Map<String, dynamic>> s) => PendingQueues(<String>{
          for (final d in s.docs) d.id,
        }, hasPendingWrites: s.metadata.hasPendingWrites),
      );

  /// Whether this device's view of one contract's transactions is
  /// server-confirmed: the snapshot came from the server with no local
  /// pending writes overlaid (same rule as `watchMemberDoc`). The
  /// onboarding repair is offered only then.
  Stream<bool> watchContractTransactionsConfirmed(
    String cid,
    String contractId,
  ) => _refs
      .transactions(cid)
      .where('contractId', isEqualTo: contractId)
      .snapshots(includeMetadataChanges: true)
      .map(
        (QuerySnapshot<LedgerTransaction> s) =>
            !s.metadata.isFromCache && !s.metadata.hasPendingWrites,
      );
}

/// Concatenates the latest list of every stream in [sources]. Emits once
/// each source has delivered, then on every change; errors pass through.
/// Cancelling the result cancels every source.
Stream<List<T>> combineLatestLists<T>(List<Stream<List<T>>> sources) {
  late final StreamController<List<T>> controller;
  final latest = List<List<T>?>.filled(sources.length, null);
  final subs = <StreamSubscription<List<T>>>[];
  void emit() {
    if (latest.any((List<T>? l) => l == null)) return;
    controller.add(<T>[for (final l in latest) ...l!]);
  }

  controller = StreamController<List<T>>(
    onListen: () {
      for (var i = 0; i < sources.length; i++) {
        subs.add(
          sources[i].listen((List<T> v) {
            latest[i] = v;
            emit();
          }, onError: controller.addError),
        );
      }
    },
    onCancel: () async {
      for (final s in subs) {
        await s.cancel();
      }
    },
  );
  return controller.stream;
}
