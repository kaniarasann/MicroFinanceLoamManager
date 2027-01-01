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
import '../../../domain/ledger/validators.dart'
    show normaliseOtherPhones, validateOtherPhones;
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
    List<BorrowerPhone>? otherPhones,
    PlacesEdit? places,
    required ActivityActor actor,
  }) async {
    final fields = _validated(name, phone);
    final others = _validatedOthers(fields.phoneE164, otherPhones);
    final p = _validatedPlaces(places ?? const PlacesEdit());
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
      officeAddress: p.officeAddress,
      officeLocation: p.officeLocation,
      otherAddress: p.otherAddress,
      primaryPlace: p.primaryPlace,
      otherPhones: others,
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
  ///
  /// Places: null [places] keeps the stored office / other / primary; a
  /// [PlacesEdit] holds their full new values (absent ones are deleted).
  /// Only changed fields are written.
  ///
  /// Other numbers: null [otherPhones] keeps the stored list (still
  /// re-checked against a changed main number); a list replaces it, and an
  /// empty list removes the field (`FieldValue.delete()`). A change shows
  /// in the entry as "Other numbers".
  Future<WriteOutcome> updateBorrower({
    required String cid,
    required Borrower before,
    required String name,
    required String phone,
    String? locality,
    String? notes,
    BorrowerLocation? location,
    bool clearLocation = false,
    List<BorrowerPhone>? otherPhones,
    PlacesEdit? places,
    required ActivityActor actor,
  }) async {
    final fields = _validated(name, phone);
    final p = places == null
        ? PlacesEdit(
            officeAddress: before.officeAddress,
            officeLocation: before.officeLocation,
            otherAddress: before.otherAddress,
            primaryPlace: before.primaryPlace,
          )
        : _validatedPlaces(places);
    final others = _validatedOthers(
      fields.phoneE164,
      otherPhones ?? before.otherPhones,
    );
    final now = _clock.nowIst().toUtc();
    final after = before.copyWith(
      name: fields.name,
      nameLower: fields.name.toLowerCase(),
      phoneE164: fields.phoneE164,
      locality: _optional(locality),
      notes: _optional(notes),
      location: clearLocation ? null : (location ?? before.location),
      officeAddress: p.officeAddress,
      officeLocation: p.officeLocation,
      otherAddress: p.otherAddress,
      primaryPlace: p.primaryPlace,
      otherPhones: others,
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
        if (after.officeAddress != before.officeAddress)
          'officeAddress': after.officeAddress ?? FieldValue.delete(),
        if (after.officeLocation != before.officeLocation)
          'officeLocation': locationValue(after.officeLocation),
        if (after.otherAddress != before.otherAddress)
          'otherAddress': after.otherAddress ?? FieldValue.delete(),
        if (after.primaryPlace != before.primaryPlace)
          'primaryPlace': after.primaryPlace?.name ?? FieldValue.delete(),
        if (!_samePhones(after.otherPhones, before.otherPhones))
          'otherPhones': otherPhonesValue(after.otherPhones),
        'updatedAt': Timestamp.fromDate(now),
      });
    _activity.addTo(batch, cid, event);
    return _commit(batch, 'borrower update');
  }

  /// Sets, replaces or (with null) clears the GPS point of [place] (home:
  /// `location`, office: `officeLocation`), plus one
  /// `borrowerLocationSet` activity entry, in one batch. Any member may do
  /// this; it is the only borrower write a collector can make (the rules
  /// allow a member update that changes only `location` and `updatedAt`,
  /// with `location.capturedBy` = the caller). [borrower] is the doc as
  /// last read. Nothing is written when the location is unchanged.
  Future<WriteOutcome> setBorrowerLocation({
    required String cid,
    required Borrower borrower,
    required BorrowerLocation? location,
    PlaceKind place = PlaceKind.home,
    required ActivityActor actor,
  }) async {
    if (place == PlaceKind.other) {
      throw ArgumentError.value(place, 'place', 'Other place has no GPS');
    }
    final now = _clock.nowIst().toUtc();
    final event = ActivityBuilder.borrowerLocationSet(
      id: _uuid.v4(),
      borrower: borrower,
      location: location,
      place: place,
      actor: actor,
      now: now,
    );
    if (event == null) return WriteOutcome.synced;
    final batch = _db.batch()
      ..update(_refs.borrower(cid, borrower.id), <String, Object?>{
        place == PlaceKind.office ? 'officeLocation' : 'location':
            locationValue(location),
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

  /// The Firestore value of an `otherPhones` field update: the list of
  /// `{e164, label?}` maps, or `FieldValue.delete()` for null / empty (a
  /// borrower with no extra numbers has no `otherPhones` key).
  static Object otherPhonesValue(List<BorrowerPhone>? phones) {
    if (phones == null || phones.isEmpty) return FieldValue.delete();
    return <Map<String, dynamic>>[for (final p in phones) p.toJson()];
  }

  static bool _samePhones(List<BorrowerPhone>? a, List<BorrowerPhone>? b) {
    final x = a ?? const <BorrowerPhone>[];
    final y = b ?? const <BorrowerPhone>[];
    if (x.length != y.length) return false;
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) return false;
    }
    return true;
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

  /// [list] normalised (numbers to E.164 as the main phone is, labels
  /// trimmed, empty → null) and validated against [primaryE164]. Throws
  /// [ValidationFailure] on the first error (field `otherPhones` or
  /// `otherPhone.N`).
  static List<BorrowerPhone>? _validatedOthers(
    String primaryE164,
    List<BorrowerPhone>? list,
  ) {
    final normalised = normaliseOtherPhones(<BorrowerPhone>[
      for (final p in list ?? const <BorrowerPhone>[])
        p.copyWith(e164: IndianPhone.toE164(p.e164) ?? p.e164),
    ]);
    if (normalised == null) return null;
    final errors = validateOtherPhones(primaryE164, normalised);
    if (errors.isNotEmpty) {
      throw ValidationFailure(errors.first.field, errors.first.message);
    }
    return normalised;
  }

  /// [p] with addresses trimmed (blank → null). Throws
  /// [ValidationFailure] (field `officeAddress` / `otherAddress`) for an
  /// address over [BorrowerValidators.addressMax].
  static PlacesEdit _validatedPlaces(PlacesEdit p) {
    for (final (field, value) in <(String, String?)>[
      ('officeAddress', p.officeAddress),
      ('otherAddress', p.otherAddress),
    ]) {
      final error = BorrowerValidators.address(value);
      if (error != null) throw ValidationFailure(field, error);
    }
    return PlacesEdit(
      officeAddress: _optional(p.officeAddress),
      officeLocation: p.officeLocation,
      otherAddress: _optional(p.otherAddress),
      primaryPlace: p.primaryPlace,
    );
  }

  static String? _optional(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  Future<WriteOutcome> _commit(WriteBatch batch, String what) =>
      awaitServerAck(batch.commit(), commitGrace, what);
}
