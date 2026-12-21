import 'dart:developer' as developer;
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../core/firebase/converters.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/ledger/financial_year.dart';
import '../../../domain/models/models.dart';

/// The loans an FY's XIRR values at its window edges (G-2), with every doc
/// their replay needs.
final class VaultLedgerData {
  const VaultLedgerData({
    required this.contracts,
    required this.installments,
    required this.transactions,
    required this.events,
    required this.promises,
    this.skippedContractIds = const <String>[],
    this.complete = true,
  });

  static const VaultLedgerData empty = VaultLedgerData(
    contracts: <Contract>[],
    installments: <Installment>[],
    transactions: <LedgerTransaction>[],
    events: <ContractEvent>[],
    promises: <Promise>[],
  );

  /// Not cancelled, disbursed on or before the window's last day.
  final List<Contract> contracts;
  final List<Installment> installments;

  /// Every transaction of [contracts] (their whole history).
  final List<LedgerTransaction> transactions;
  final List<ContractEvent> events;
  final List<Promise> promises;

  /// Loans left out because their docs did not arrive (logged, never
  /// thrown): a contract doc missing for a transaction, or an upfront loan
  /// with no installments.
  final List<String> skippedContractIds;

  /// False when the server could not be reached and the cache answered
  /// ("may be incomplete").
  final bool complete;
}

/// The one-shot FY load behind the Vault XIRR (2026-12-17 run, Section 2
/// §7): a mirror of `ReportRepository.load`.
///
/// Server first (`Source.server`), so a past FY whose loans are no longer
/// in the phone's cache is complete. When the server cannot be reached the
/// same queries run against the cache and [VaultLedgerData.complete] is
/// false. A permission error is rethrown.
///
/// Every query is scoped to `companies/{cid}` and is a single-field range,
/// equality or `in` (no composite index, no aggregation query).
class VaultLedgerRepository {
  VaultLedgerRepository({required FirebaseFirestore firestore})
    : _refs = TypedRefs(firestore);

  final TypedRefs _refs;

  /// Loads the loans of `vaultWindow(fy, startOn, today)` for company
  /// [cid]. An empty window loads nothing.
  Future<VaultLedgerData> load(
    String cid,
    FinancialYear fy, {
    required CivilDate startOn,
    required CivilDate today,
  }) async {
    final window = vaultWindow(fy, startOn, today);
    if (window.isEmpty) return VaultLedgerData.empty;
    try {
      return await fetch(cid, window, Source.server);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') rethrow;
      final cached = await fetch(cid, window, Source.cache);
      return VaultLedgerData(
        contracts: cached.contracts,
        installments: cached.installments,
        transactions: cached.transactions,
        events: cached.events,
        promises: cached.promises,
        skippedContractIds: cached.skippedContractIds,
        complete: false,
      );
    }
  }

  /// Runs the queries against [source].
  ///
  /// - Q1: `transactions` with `paidOn >= window.from`. Every loan that
  ///   was disbursed in the window, or open at its start and closed since,
  ///   has one (a payment, waiver, rollover settlement or reversal).
  /// - Q2: `contracts` with `status == 'active'` (open today, so open
  ///   through the window if disbursed by its end).
  /// - Q3: the Q1 loans Q2 did not return (`documentId in`, 30 per query).
  /// - Q4–Q6: the installments, transactions and promises of the loans to
  ///   value (`contractId in`, 30 per query).
  /// - Q7: the whole `contractEvents` collection (small, immutable).
  @visibleForTesting
  Future<VaultLedgerData> fetch(
    String cid,
    DateWindow window,
    Source source,
  ) async {
    final options = GetOptions(source: source);
    final q1 = _refs
        .transactions(cid)
        .where('paidOn', isGreaterThanOrEqualTo: window.from.toString())
        .get(options);
    final q2 = _refs
        .contracts(cid)
        .where('status', isEqualTo: ContractStatus.active.name)
        .get(options);
    final q7 = _refs.contractEvents(cid).get(options);
    await Future.wait(<Future<Object?>>[q1, q2, q7]);

    final byId = <String, Contract>{for (final c in _docs(await q2)) c.id: c};
    final touched = <String>{for (final t in _docs(await q1)) t.contractId};
    final missing = touched.difference(byId.keys.toSet()).toList()..sort();
    for (final c in await _contractsById(cid, missing, options)) {
      byId[c.id] = c;
    }

    final skipped = <String>[
      for (final id in missing)
        if (!byId.containsKey(id)) id,
    ];
    final candidates = <Contract>[
      for (final c in byId.values)
        if (c.status != ContractStatus.cancelled &&
            !c.disbursedOn.isAfter(window.to))
          c,
    ]..sort((Contract a, Contract b) => a.id.compareTo(b.id));
    final ids = <String>[for (final c in candidates) c.id];

    final children = await Future.wait(<Future<List<Object>>>[
      _byContract(_refs.installments(cid), ids, options),
      _byContract(_refs.transactions(cid), ids, options),
      _byContract(_refs.promises(cid), ids, options),
    ]);
    final installments = children[0].cast<Installment>();
    final transactions = children[1].cast<LedgerTransaction>();
    final promises = children[2].cast<Promise>();

    final withInstallments = <String>{
      for (final i in installments) i.contractId,
    };
    final contracts = <Contract>[];
    for (final c in candidates) {
      if (!c.isInterest && !withInstallments.contains(c.id)) {
        skipped.add(c.id);
        continue;
      }
      contracts.add(c);
    }
    if (skipped.isNotEmpty) {
      developer.log(
        'XIRR load skipped ${skipped.length} loan(s) with missing docs: '
        '${skipped.join(', ')}',
        name: 'vault',
      );
    }
    final kept = <String>{for (final c in contracts) c.id};
    return VaultLedgerData(
      contracts: contracts,
      installments: <Installment>[
        for (final i in installments)
          if (kept.contains(i.contractId)) i,
      ],
      transactions: <LedgerTransaction>[
        for (final t in transactions)
          if (kept.contains(t.contractId)) t,
      ],
      events: <ContractEvent>[
        for (final e in _docs(await q7))
          if (kept.contains(e.contractId)) e,
      ],
      promises: <Promise>[
        for (final p in promises)
          if (kept.contains(p.contractId)) p,
      ],
      skippedContractIds: List<String>.unmodifiable(skipped),
    );
  }

  Future<List<Contract>> _contractsById(
    String cid,
    List<String> ids,
    GetOptions options,
  ) async {
    final chunks = await Future.wait(<Future<QuerySnapshot<Contract>>>[
      for (var i = 0; i < ids.length; i += _inLimit)
        _refs
            .contracts(cid)
            .where(
              FieldPath.documentId,
              whereIn: ids.sublist(i, min(i + _inLimit, ids.length)),
            )
            .get(options),
    ]);
    return <Contract>[for (final s in chunks) ..._docs(s)];
  }

  /// Every doc of [ref] whose `contractId` is in [ids] ([_inLimit] ids per
  /// query, in parallel).
  Future<List<Object>> _byContract<T extends Object>(
    CollectionReference<T> ref,
    List<String> ids,
    GetOptions options,
  ) async {
    final chunks = await Future.wait(<Future<QuerySnapshot<T>>>[
      for (var i = 0; i < ids.length; i += _inLimit)
        ref
            .where(
              'contractId',
              whereIn: ids.sublist(i, min(i + _inLimit, ids.length)),
            )
            .get(options),
    ]);
    return <Object>[for (final s in chunks) ..._docs(s)];
  }

  /// Most values a Firestore `whereIn` takes.
  static const int _inLimit = 30;

  static List<T> _docs<T>(QuerySnapshot<T> s) => <T>[
    for (final d in s.docs) d.data(),
  ];
}
