import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/vault/data/lender_repository.dart';
import 'package:nordic_ledger/features/vault/data/vault_repository.dart';
import 'package:uuid/data.dart';
import 'package:uuid/uuid.dart';

const String kVaultCid = 'V1';
const String kOwnerUid = 'uid-owner';
const CivilDate kStart = CivilDate(2026, 4, 1);
const CivilDate kToday = CivilDate(2026, 12, 17);

const LedgerActor kOwner = LedgerActor(
  uid: kOwnerUid,
  name: 'Ravi',
  deviceId: 'dev-owner',
);
const LedgerActor kCollector = LedgerActor(
  uid: 'col',
  name: 'Suresh',
  deviceId: 'dev-col',
  role: Role.collector,
);

Money rs(int rupees) => Money.fromRupees(rupees);

/// One op of a recorded batch.
typedef VaultOp = ({String kind, String path, Map<String, dynamic>? data});

/// A [FakeFirebaseFirestore] that records every batch's ops (with the raw
/// update maps). [offline] batches apply locally but never get an ack.
final class VaultDb extends FakeFirebaseFirestore {
  bool offline = false;
  final List<VaultBatch> batches = <VaultBatch>[];

  @override
  WriteBatch batch() {
    final b = VaultBatch(super.batch(), this);
    batches.add(b);
    return b;
  }

  /// Raw doc at [path] under the company ('' = the company doc).
  Future<Map<String, dynamic>?> raw(String path) async => (await doc(
    path.isEmpty ? 'companies/$kVaultCid' : 'companies/$kVaultCid/$path',
  ).get()).data();

  Future<List<Map<String, dynamic>>> rawAll(
    String col,
  ) async => <Map<String, dynamic>>[
    for (final d in (await collection('companies/$kVaultCid/$col').get()).docs)
      <String, dynamic>{...d.data(), 'id': d.id},
  ];
}

final class VaultBatch implements WriteBatch {
  VaultBatch(this._inner, this._db);

  final WriteBatch _inner;
  final VaultDb _db;
  final List<VaultOp> ops = <VaultOp>[];

  /// The paths (relative to the company) of the docs this batch wrote.
  List<String> get paths => <String>[
    for (final o in ops) o.path.replaceFirst('companies/$kVaultCid', ''),
  ];

  List<VaultOp> get activity => <VaultOp>[
    for (final o in ops)
      if (o.path.contains('/activity/')) o,
  ];

  @override
  Future<void> commit() {
    final applied = _inner.commit();
    return _db.offline ? Completer<void>().future : applied;
  }

  @override
  void delete(DocumentReference<Object?> document) {
    ops.add((kind: 'delete', path: document.path, data: null));
    _inner.delete(document);
  }

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {
    ops.add((kind: 'set', path: document.path, data: null));
    _inner.set(document, data, options);
  }

  @override
  void update<T>(DocumentReference<T> document, T data) {
    ops.add((
      kind: 'update',
      path: document.path,
      data: Map<String, dynamic>.of(data as Map<String, dynamic>),
    ));
    _inner.update(document, data);
  }
}

/// Deterministic ids: `<prefix>-0`, `<prefix>-1`, …
final class SeqIds extends Uuid {
  SeqIds([this.prefix = 'id']);

  final String prefix;
  int n = 0;

  @override
  // The deprecated `options` parameter is part of the overridden signature.
  // ignore: deprecated_member_use
  String v4({Map<String, dynamic>? options, V4Options? config}) =>
      '$prefix-${n++}';
}

Company vaultCompany({bool enabled = false, String? defaultBank}) => Company(
  id: kVaultCid,
  name: 'Sri Lakshmi Finance',
  nameLower: 'sri lakshmi finance',
  ownerUids: const <String>[kOwnerUid],
  createdBy: kOwnerUid,
  createdAt: DateTime.utc(2026),
  vaultEnabled: enabled,
  defaultBankAccountId: defaultBank,
);

Future<void> seedVaultCompany(FakeFirebaseFirestore db) =>
    TypedRefs(db).company(kVaultCid).set(vaultCompany());

VaultRepository vaultRepo(
  FakeFirebaseFirestore db, {
  CivilDate today = kToday,
  Uuid? uuid,
}) => VaultRepository(
  firestore: db,
  clock: FixedClock.ist(today.year, today.month, today.day, 11),
  uuid: uuid ?? SeqIds(),
  commitGrace: const Duration(milliseconds: 20),
);

/// Reads the company's Vault back from [db] into a [VaultSnapshot].
Future<VaultSnapshot> readVault(FakeFirebaseFirestore db) async {
  final refs = TypedRefs(db);
  final company = (await refs.company(kVaultCid).get()).data()!;
  final settings = await refs.vaultSettings(kVaultCid).get();
  return VaultSnapshot(
    company: company,
    settings: settings.exists ? settings.data() : null,
    accounts: <VaultAccount>[
      for (final d in (await refs.vaultAccounts(kVaultCid).get()).docs)
        d.data(),
    ],
    entries: <VaultEntry>[
      for (final d in (await refs.vaultEntries(kVaultCid).get()).docs) d.data(),
    ],
    categories: <VaultCategory>[
      for (final d in (await refs.vaultCategories(kVaultCid).get()).docs)
        d.data(),
    ],
  );
}

/// Sets up a Vault: Cash ₹5,00,000 and HDFC ₹20,00,000 (ids from
/// [SeqIds] `setup-*`; HDFC is `setup-1`).
Future<VaultSnapshot> seedVault(VaultDb db, {CivilDate start = kStart}) async {
  await seedVaultCompany(db);
  await vaultRepo(db, uuid: SeqIds('setup')).setUp(
    company: vaultCompany(),
    startOn: start,
    cashOpening: rs(500000),
    banks: <VaultBankInput>[
      (name: 'HDFC Current', last4: '4521', opening: rs(2000000)),
    ],
    actor: kOwner,
  );
  return readVault(db);
}

const String kHdfc = 'setup-1';

LenderRepository lenderRepo(
  FakeFirebaseFirestore db, {
  CivilDate today = kToday,
  Uuid? uuid,
}) => LenderRepository(
  firestore: db,
  clock: FixedClock.ist(today.year, today.month, today.day, 11),
  uuid: uuid ?? SeqIds('lender'),
  commitGrace: const Duration(milliseconds: 20),
);

/// Reads the company's lenders back from [db].
Future<List<VaultLender>> readLenders(FakeFirebaseFirestore db) async =>
    <VaultLender>[
      for (final d in (await TypedRefs(db).vaultLenders(kVaultCid).get()).docs)
        d.data(),
    ];
