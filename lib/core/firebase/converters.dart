import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/models.dart';
import 'firestore_paths.dart';

/// Data-layer bridge between Firestore documents and the pure-Dart domain
/// models.
///
/// Domain JSON stores timestamps as ISO-8601 UTC strings. In Firestore they
/// are `Timestamp`s. This codec does the mapping, injects the doc id on read
/// and strips nothing else (the models already exclude `id` from `toJson`).
final class ModelCodec<T> {
  const ModelCodec({
    required this.fromJson,
    required this.toJson,
    required this.timestampFields,
    this.serverTimestampFields = const <String>{},
  });

  final T Function(Map<String, dynamic> json) fromJson;
  final Map<String, dynamic> Function(T value) toJson;

  /// Keys whose domain value is a `DateTime` (ISO string in JSON) and whose
  /// Firestore value is a `Timestamp`. A dotted key (`location.capturedAt`)
  /// names a field inside a nested map; a missing parent map is skipped.
  final Set<String> timestampFields;

  /// Server-owned timestamps: always written as
  /// `FieldValue.serverTimestamp()`, whatever the model holds. A cached read
  /// of a pending write sees `null` here, so the matching model field is
  /// nullable.
  final Set<String> serverTimestampFields;

  /// `withConverter` `fromFirestore` callback.
  T fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    SnapshotOptions? options,
  ) {
    final data = snapshot.data();
    if (data == null) {
      throw StateError('Document ${snapshot.reference.path} has no data');
    }
    return fromJson(<String, dynamic>{
      for (final entry in data.entries) entry.key: _readValue(entry.value),
      'id': snapshot.id,
    });
  }

  /// `withConverter` `toFirestore` callback.
  Map<String, Object?> toFirestore(T value, SetOptions? options) {
    final json = Map<String, Object?>.of(toJson(value))..remove('id');
    for (final field in timestampFields) {
      _writeTimestamp(json, field.split('.'));
    }
    for (final field in serverTimestampFields) {
      json[field] = FieldValue.serverTimestamp();
    }
    return json;
  }

  /// Converts the ISO string at [path] inside [map] to a `Timestamp`.
  static void _writeTimestamp(Map<String, Object?> map, List<String> path) {
    final raw = map[path.first];
    if (path.length == 1) {
      if (raw is String) {
        map[path.first] = Timestamp.fromDate(DateTime.parse(raw));
      }
      return;
    }
    if (raw is Map<String, dynamic>) {
      final nested = Map<String, Object?>.of(raw);
      _writeTimestamp(nested, path.sublist(1));
      map[path.first] = nested;
    }
  }

  /// Timestamps become ISO strings, also inside nested maps and lists
  /// (e.g. `user_settings.lastSeenActivityAt`).
  static Object? _readValue(Object? value) => switch (value) {
    Timestamp() => value.toDate().toUtc().toIso8601String(),
    DateTime() => value.toUtc().toIso8601String(),
    Map<String, dynamic>() => <String, dynamic>{
      for (final e in value.entries) e.key: _readValue(e.value),
    },
    List<dynamic>() => <dynamic>[for (final v in value) _readValue(v)],
    _ => value,
  };
}

/// One codec per collection.
abstract final class ModelCodecs {
  static final ModelCodec<AppUser> appUser = ModelCodec<AppUser>(
    fromJson: AppUser.fromJson,
    toJson: (AppUser v) => v.toJson(),
    timestampFields: const <String>{'createdAt'},
  );

  static final ModelCodec<Membership> membership = ModelCodec<Membership>(
    fromJson: Membership.fromJson,
    toJson: (Membership v) => v.toJson(),
    timestampFields: const <String>{'joinedAt'},
  );

  static final ModelCodec<UserSettings> userSettings = ModelCodec<UserSettings>(
    fromJson: UserSettings.fromJson,
    toJson: (UserSettings v) => v.toJson(),
    timestampFields: const <String>{'updatedAt'},
    serverTimestampFields: const <String>{'updatedAt'},
  );

  static final ModelCodec<Company> company = ModelCodec<Company>(
    fromJson: Company.fromJson,
    toJson: (Company v) => v.toJson(),
    timestampFields: const <String>{'createdAt'},
  );

  static final ModelCodec<Member> member = ModelCodec<Member>(
    fromJson: Member.fromJson,
    toJson: (Member v) => v.toJson(),
    timestampFields: const <String>{'joinedAt'},
  );

  static final ModelCodec<Invite> invite = ModelCodec<Invite>(
    fromJson: Invite.fromJson,
    toJson: (Invite v) => v.toJson(),
    timestampFields: const <String>{'createdAt', 'expiresAt', 'acceptedAt'},
  );

  static final ModelCodec<Borrower> borrower = ModelCodec<Borrower>(
    fromJson: Borrower.fromJson,
    toJson: (Borrower v) => v.toJson(),
    timestampFields: const <String>{
      'createdAt',
      'updatedAt',
      'location.capturedAt',
      'officeLocation.capturedAt',
    },
  );

  static final ModelCodec<Contract> contract = ModelCodec<Contract>(
    fromJson: Contract.fromJson,
    toJson: (Contract v) => v.toJson(),
    timestampFields: const <String>{
      'createdAt',
      'updatedAt',
      'closedAt',
      'renamedAt',
    },
  );

  static final ModelCodec<Installment> installment = ModelCodec<Installment>(
    fromJson: Installment.fromJson,
    toJson: (Installment v) => v.toJson(),
    timestampFields: const <String>{'createdAt'},
  );

  /// Activity entries: `recordedAt` is the server time (rules:
  /// `== request.time`). Written only through `ActivityWriter`.
  static final ModelCodec<ActivityEvent> activity = ModelCodec<ActivityEvent>(
    fromJson: ActivityEvent.fromJson,
    toJson: (ActivityEvent v) => v.toJson(),
    timestampFields: const <String>{'occurredAt', 'recordedAt'},
    serverTimestampFields: const <String>{'recordedAt'},
  );

  /// `recordedAt` is always the server time (rules: `== request.time`).
  static final ModelCodec<LedgerTransaction> transaction =
      ModelCodec<LedgerTransaction>(
        fromJson: LedgerTransaction.fromJson,
        toJson: (LedgerTransaction v) => v.toJson(),
        timestampFields: const <String>{'recordedAt', 'clientRecordedAt'},
        serverTimestampFields: const <String>{'recordedAt'},
      );

  /// Owner actions on interest loans (Sprint 11). `recordedAt` is always
  /// the server time (rules: `== request.time`).
  static final ModelCodec<ContractEvent> contractEvent =
      ModelCodec<ContractEvent>(
        fromJson: ContractEvent.fromJson,
        toJson: (ContractEvent v) => v.toJson(),
        timestampFields: const <String>{'recordedAt', 'clientRecordedAt'},
        serverTimestampFields: const <String>{'recordedAt'},
      );

  /// Promises to pay (Sprint 12). `recordedAt` is always the server time
  /// (rules: `== request.time`).
  static final ModelCodec<Promise> promise = ModelCodec<Promise>(
    fromJson: Promise.fromJson,
    toJson: (Promise v) => v.toJson(),
    timestampFields: const <String>{'recordedAt', 'clientRecordedAt'},
    serverTimestampFields: const <String>{'recordedAt'},
  );

  /// Vault (2026-12-17 run). `recordedAt` is always the server time
  /// (rules: `== request.time`). Edits never go through these codecs: they
  /// are raw `update()`s of the allow-listed keys plus `updatedAt`
  /// (`serverTimestamp()`) and `updatedBy`.
  static final ModelCodec<VaultSettings> vaultSettings =
      ModelCodec<VaultSettings>(
        fromJson: VaultSettings.fromJson,
        toJson: (VaultSettings v) => v.toJson(),
        timestampFields: const <String>{'recordedAt', 'clientRecordedAt'},
        serverTimestampFields: const <String>{'recordedAt'},
      );

  static final ModelCodec<VaultAccount> vaultAccount = ModelCodec<VaultAccount>(
    fromJson: VaultAccount.fromJson,
    toJson: (VaultAccount v) => v.toJson(),
    timestampFields: const <String>{
      'recordedAt',
      'clientRecordedAt',
      'updatedAt',
    },
    serverTimestampFields: const <String>{'recordedAt'},
  );

  static final ModelCodec<VaultEntry> vaultEntry = ModelCodec<VaultEntry>(
    fromJson: VaultEntry.fromJson,
    toJson: (VaultEntry v) => v.toJson(),
    timestampFields: const <String>{'recordedAt', 'clientRecordedAt'},
    serverTimestampFields: const <String>{'recordedAt'},
  );

  static final ModelCodec<VaultLender> vaultLender = ModelCodec<VaultLender>(
    fromJson: VaultLender.fromJson,
    toJson: (VaultLender v) => v.toJson(),
    timestampFields: const <String>{
      'recordedAt',
      'clientRecordedAt',
      'updatedAt',
    },
    serverTimestampFields: const <String>{'recordedAt'},
  );

  static final ModelCodec<VaultCategory> vaultCategory =
      ModelCodec<VaultCategory>(
        fromJson: VaultCategory.fromJson,
        toJson: (VaultCategory v) => v.toJson(),
        timestampFields: const <String>{'recordedAt', 'clientRecordedAt'},
        serverTimestampFields: const <String>{'recordedAt'},
      );

  /// Attachment metadata (Sprint 10). `createdAt` is the server time;
  /// `uploadedAt` / `removedAt` are set later by raw updates with
  /// `serverTimestamp()`, so they are only converted here.
  static final ModelCodec<Attachment> attachment = ModelCodec<Attachment>(
    fromJson: Attachment.fromJson,
    toJson: (Attachment v) => v.toJson(),
    timestampFields: const <String>{
      'createdAt',
      'clientCreatedAt',
      'uploadedAt',
      'removedAt',
    },
    serverTimestampFields: const <String>{'createdAt'},
  );
}

extension _TypedCollection on CollectionReference<Map<String, dynamic>> {
  CollectionReference<T> typed<T>(ModelCodec<T> codec) => withConverter<T>(
    fromFirestore: codec.fromFirestore,
    toFirestore: codec.toFirestore,
  );
}

extension _TypedDocument on DocumentReference<Map<String, dynamic>> {
  DocumentReference<T> typed<T>(ModelCodec<T> codec) => withConverter<T>(
    fromFirestore: codec.fromFirestore,
    toFirestore: codec.toFirestore,
  );
}

/// Typed collection / document references built from [FirestorePaths].
/// Repositories use these instead of raw paths.
final class TypedRefs {
  const TypedRefs(this.db);

  final FirebaseFirestore db;

  CollectionReference<T> _col<T>(String path, ModelCodec<T> codec) =>
      db.collection(path).typed(codec);

  DocumentReference<T> _doc<T>(String path, ModelCodec<T> codec) =>
      db.doc(path).typed(codec);

  // users/{uid}
  DocumentReference<AppUser> user(String uid) =>
      _doc(FirestorePaths.user(uid), ModelCodecs.appUser);

  CollectionReference<Membership> memberships(String uid) =>
      _col(FirestorePaths.memberships(uid), ModelCodecs.membership);
  DocumentReference<Membership> membership(String uid, String cid) =>
      _doc(FirestorePaths.membership(uid, cid), ModelCodecs.membership);

  // user_settings/{uid}
  DocumentReference<UserSettings> userSettings(String uid) =>
      _doc(FirestorePaths.userSettings(uid), ModelCodecs.userSettings);

  // companies/{cid}
  CollectionReference<Company> companies() =>
      _col(FirestorePaths.companiesCollection, ModelCodecs.company);
  DocumentReference<Company> company(String cid) =>
      _doc(FirestorePaths.company(cid), ModelCodecs.company);

  CollectionReference<Member> members(String cid) =>
      _col(FirestorePaths.members(cid), ModelCodecs.member);
  DocumentReference<Member> member(String cid, String uid) =>
      _doc(FirestorePaths.member(cid, uid), ModelCodecs.member);

  CollectionReference<Borrower> borrowers(String cid) =>
      _col(FirestorePaths.borrowers(cid), ModelCodecs.borrower);
  DocumentReference<Borrower> borrower(String cid, String borrowerId) =>
      _doc(FirestorePaths.borrower(cid, borrowerId), ModelCodecs.borrower);

  CollectionReference<Contract> contracts(String cid) =>
      _col(FirestorePaths.contracts(cid), ModelCodecs.contract);
  DocumentReference<Contract> contract(String cid, String contractId) =>
      _doc(FirestorePaths.contract(cid, contractId), ModelCodecs.contract);

  CollectionReference<Installment> installments(String cid) =>
      _col(FirestorePaths.installments(cid), ModelCodecs.installment);
  DocumentReference<Installment> installment(String cid, String id) =>
      _doc(FirestorePaths.installment(cid, id), ModelCodecs.installment);

  CollectionReference<LedgerTransaction> transactions(String cid) =>
      _col(FirestorePaths.transactions(cid), ModelCodecs.transaction);
  DocumentReference<LedgerTransaction> transaction(String cid, String txId) =>
      _doc(FirestorePaths.transaction(cid, txId), ModelCodecs.transaction);

  CollectionReference<ContractEvent> contractEvents(String cid) =>
      _col(FirestorePaths.contractEvents(cid), ModelCodecs.contractEvent);
  DocumentReference<ContractEvent> contractEvent(String cid, String id) =>
      _doc(FirestorePaths.contractEvent(cid, id), ModelCodecs.contractEvent);

  CollectionReference<Promise> promises(String cid) =>
      _col(FirestorePaths.promises(cid), ModelCodecs.promise);
  DocumentReference<Promise> promise(String cid, String id) =>
      _doc(FirestorePaths.promise(cid, id), ModelCodecs.promise);

  // Vault (owner only).
  DocumentReference<VaultSettings> vaultSettings(String cid) =>
      _doc(FirestorePaths.vaultSettings(cid), ModelCodecs.vaultSettings);

  CollectionReference<VaultAccount> vaultAccounts(String cid) =>
      _col(FirestorePaths.vaultAccounts(cid), ModelCodecs.vaultAccount);
  DocumentReference<VaultAccount> vaultAccount(String cid, String id) =>
      _doc(FirestorePaths.vaultAccount(cid, id), ModelCodecs.vaultAccount);

  CollectionReference<VaultEntry> vaultEntries(String cid) =>
      _col(FirestorePaths.vaultEntries(cid), ModelCodecs.vaultEntry);
  DocumentReference<VaultEntry> vaultEntry(String cid, String id) =>
      _doc(FirestorePaths.vaultEntry(cid, id), ModelCodecs.vaultEntry);

  CollectionReference<VaultLender> vaultLenders(String cid) =>
      _col(FirestorePaths.vaultLenders(cid), ModelCodecs.vaultLender);
  DocumentReference<VaultLender> vaultLender(String cid, String id) =>
      _doc(FirestorePaths.vaultLender(cid, id), ModelCodecs.vaultLender);

  CollectionReference<VaultCategory> vaultCategories(String cid) =>
      _col(FirestorePaths.vaultCategories(cid), ModelCodecs.vaultCategory);
  DocumentReference<VaultCategory> vaultCategory(String cid, String id) =>
      _doc(FirestorePaths.vaultCategory(cid, id), ModelCodecs.vaultCategory);

  CollectionReference<ActivityEvent> activity(String cid) =>
      _col(FirestorePaths.activity(cid), ModelCodecs.activity);

  CollectionReference<Attachment> attachments(String cid) =>
      _col(FirestorePaths.attachments(cid), ModelCodecs.attachment);
  DocumentReference<Attachment> attachment(String cid, String id) =>
      _doc(FirestorePaths.attachment(cid, id), ModelCodecs.attachment);

  // invites/{code}
  CollectionReference<Invite> invites() =>
      _col(FirestorePaths.invitesCollection, ModelCodecs.invite);
  DocumentReference<Invite> invite(String code) =>
      _doc(FirestorePaths.invite(code), ModelCodecs.invite);
}
