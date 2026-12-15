import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/firebase/activity_writer.dart';
import '../../../core/firebase/converters.dart';
import '../../../core/firebase/write_outcome.dart';
import '../../../core/phone/indian_phone.dart';
import '../../../core/time/ist_clock.dart';
import '../../../core/validation/borrower_validators.dart';
import '../../../domain/activity/activity_builder.dart';
import '../../../domain/models/models.dart';

export '../../../core/firebase/write_outcome.dart';

/// The result of [BorrowerRepository.createBorrower].
final class BorrowerCreated {
  const BorrowerCreated(this.id, this.outcome);

  final String id;
  final WriteOutcome outcome;
}

/// `companies/{cid}/borrowers`. Owner-only writes (mirrored by the rules:
/// create/update if owner, `createdBy == uid`, `createdBy` / `createdAt`
/// never change, delete never; archive instead). The one exception is
/// [BorrowerRepository.setBorrowerLocation], open to any member.
///
/// Every write is ONE 2-op [WriteBatch]: the borrower doc plus its
/// `activity` entry (Sprint 9b), so both land together and queue offline.
/// The call waits up to [commitGrace] for the server ack, so a rules
/// rejection while online still surfaces.
class BorrowerRepository {
  BorrowerRepository({
    required FirebaseFirestore firestore,
    required Clock clock,
    Uuid uuid = const Uuid(),
    this.commitGrace = const Duration(seconds: 2),
  }) : _db = firestore,
       _refs = TypedRefs(firestore),
       _activity = ActivityWriter(firestore),
       _clock = clock,
       _uuid = uuid;

  final FirebaseFirestore _db;
  final TypedRefs _refs;
  final ActivityWriter _activity;
  final Clock _clock;
  final Uuid _uuid;

  /// How long a write waits for the server ack before it counts as queued.
  final Duration commitGrace;

  /// A fresh client uuid v4 for a borrower about to be created (the add
  /// form takes it up front, so it can treat that id as itself).
  String newBorrowerId() => _uuid.v4();

  /// Non-archived borrowers, ordered by `nameLower`
  /// (index: archived ASC, nameLower ASC).
  Stream<List<Borrower>> watchBorrowers(String cid) => _refs
      .borrowers(cid)
      .where('archived', isEqualTo: false)
      .orderBy('nameLower')
      .snapshots()
      .map(
        (QuerySnapshot<Borrower> s) => <Borrower>[
          for (final d in s.docs) d.data(),
        ],
      );

  /// One borrower (null when missing).
  Stream<Borrower?> watchBorrower(String cid, String id) => _refs
      .borrower(cid, id)
      .snapshots()
      .map((DocumentSnapshot<Borrower> s) => s.exists ? s.data() : null);

  /// Creates a borrower with a client uuid v4 id, plus a `borrowerAdded`
  /// activity entry. Validates first (throws [ValidationFailure]); [phone]
  /// may be in any common form and is stored as E.164. [id] is a
  /// pre-generated id (see [newBorrowerId]); a new one when null.
  Future<BorrowerCreated> createBorrower({
    required String cid,
    String? id,
    required String name,
    required String phone,
    String? locality,
    String? notes,
    BorrowerLocation? location,
    required ActivityActor actor,
  }) async {
    final fields = _validated(name, phone);
    final borrowerId = id ?? _uuid.v4();
    final now = _clock.nowIst().toUtc();
    final borrower = Borrower(
      id: borrowerId,
      name: fields.name,
      nameLower: fields.name.toLowerCase(),
      phoneE164: fields.phoneE164,
      locality: _optional(locality),
      notes: _optional(notes),
      location: location,
      createdBy: actor.uid,
      createdAt: now,
      updatedAt: now,
    );
    final batch = _db.batch()..set(_refs.borrower(cid, borrowerId), borrower);
    _activity.addTo(
      batch,
      cid,
      ActivityBuilder.borrowerAdded(
        id: _uuid.v4(),
        borrower: borrower,
        actor: actor,
        now: now,
      ),
    );
    final outcome = await _commit(batch, 'borrower create');
    return BorrowerCreated(borrowerId, outcome);
  }

  /// Updates the editable fields of [before] (the borrower as the form
  /// loaded it) and writes a `borrowerEdited` entry with before → after.
  /// When nothing changed nothing is written (returns
  /// [WriteOutcome.synced]). `createdBy` / `createdAt` are untouched.
  ///
  /// Location: a non-null [location] replaces the stored one;
  /// [clearLocation] removes it (`FieldValue.delete()`); otherwise it is
  /// kept. A location change shows in the entry as "Location".
  Future<WriteOutcome> updateBorrower({
    required String cid,
    required Borrower before,
    required String name,
    required String phone,
    String? locality,
    String? notes,
    BorrowerLocation? location,
    bool clearLocation = false,
    required ActivityActor actor,
  }) async {
    final fields = _validated(name, phone);
    final now = _clock.nowIst().toUtc();
    final after = before.copyWith(
      name: fields.name,
      nameLower: fields.name.toLowerCase(),
      phoneE164: fields.phoneE164,
      locality: _optional(locality),
      notes: _optional(notes),
      location: clearLocation ? null : (location ?? before.location),
    );
    final event = ActivityBuilder.borrowerEdited(
      id: _uuid.v4(),
      before: before,
      after: after,
      actor: actor,
      now: now,
    );
    if (event == null) return WriteOutcome.synced;
    final batch = _db.batch()
      ..update(_refs.borrower(cid, before.id), <String, Object?>{
        'name': after.name,
        'nameLower': after.nameLower,
        'phoneE164': after.phoneE164,
        'locality': after.locality,
        'notes': after.notes,
        if (after.location != before.location)
          'location': locationValue(after.location),
        'updatedAt': Timestamp.fromDate(now),
      });
    _activity.addTo(batch, cid, event);
    return _commit(batch, 'borrower update');
  }

  /// Sets, replaces or (with null) clears [borrower]'s location, plus one
  /// `borrowerLocationSet` activity entry, in one batch. Any member may do
  /// this; it is the only borrower write a collector can make (the rules
  /// allow a member update that changes only `location` and `updatedAt`,
  /// with `location.capturedBy` = the caller). [borrower] is the doc as
  /// last read. Nothing is written when the location is unchanged.
  Future<WriteOutcome> setBorrowerLocation({
    required String cid,
    required Borrower borrower,
    required BorrowerLocation? location,
    required ActivityActor actor,
  }) async {
    final now = _clock.nowIst().toUtc();
    final event = ActivityBuilder.borrowerLocationSet(
      id: _uuid.v4(),
      borrower: borrower,
      location: location,
      actor: actor,
      now: now,
    );
    if (event == null) return WriteOutcome.synced;
    final batch = _db.batch()
      ..update(_refs.borrower(cid, borrower.id), <String, Object?>{
        'location': locationValue(location),
        'updatedAt': Timestamp.fromDate(now),
      });
    _activity.addTo(batch, cid, event);
    return _commit(batch, 'borrower location');
  }

  /// The Firestore value of a `location` field update: the map with a
  /// `Timestamp` `capturedAt`, or `FieldValue.delete()` for null (a
  /// borrower with no location has no `location` key).
  static Object locationValue(BorrowerLocation? location) {
    if (location == null) return FieldValue.delete();
    return <String, Object?>{
      ...location.toJson(),
      'capturedAt': Timestamp.fromDate(location.capturedAt),
    };
  }

  /// Hides a borrower from the list (plus a `borrowerArchived` entry).
  /// Nothing is ever deleted.
  Future<WriteOutcome> archiveBorrower(
    String cid,
    Borrower borrower, {
    required ActivityActor actor,
  }) {
    final now = _clock.nowIst().toUtc();
    final batch = _db.batch()
      ..update(_refs.borrower(cid, borrower.id), <String, Object?>{
        'archived': true,
        'updatedAt': Timestamp.fromDate(now),
      });
    _activity.addTo(
      batch,
      cid,
      ActivityBuilder.borrowerArchived(
        id: _uuid.v4(),
        borrower: borrower,
        actor: actor,
        now: now,
      ),
    );
    return _commit(batch, 'borrower archive');
  }

  ({String name, String phoneE164}) _validated(String name, String phone) {
    final trimmed = name.trim();
    final nameError = BorrowerValidators.name(trimmed);
    if (nameError != null) throw ValidationFailure('name', nameError);
    final e164 = IndianPhone.toE164(phone);
    if (e164 == null) {
      throw const ValidationFailure('phone', IndianPhone.invalidMessage);
    }
    return (name: trimmed, phoneE164: e164);
  }

  static String? _optional(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  Future<WriteOutcome> _commit(WriteBatch batch, String what) =>
      awaitServerAck(batch.commit(), commitGrace, what);
}
