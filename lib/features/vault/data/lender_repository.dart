import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/firebase/activity_writer.dart';
import '../../../core/firebase/chunked_batch.dart';
import '../../../core/firebase/converters.dart';
import '../../../core/firebase/write_outcome.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/time/ist_clock.dart';
import '../../../domain/activity/activity_builder.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import 'vault_repository.dart';

/// `companies/{cid}/vaultLenders` (2026-12-17 run, Task 11). Owner only.
///
/// Each action is ONE [WriteBatch] (through [ChunkedBatch], no spill) with
/// the lender doc and exactly one `lenderAdded` / `lenderEdited` activity
/// entry via [ActivityWriter]; it queues offline ([WriteOutcome.queued]),
/// no transaction is used. A new lender gets a client uuid v4 id and the
/// Vault stamps (`activityId`, `recordedBy`, `recordedByName`,
/// `recordedAt` = server time, `clientRecordedAt`, `deviceId`,
/// `schemaVersion`). An edit is an `update()` of the rules' allow-listed
/// keys only (`name`, `nameLower`, `phoneE164`, `rates`, `updatedAt`,
/// `updatedBy`): [VaultLender.interestType], [VaultLender.dueDay] and the
/// opening amounts are fixed at creation, and a rate change APPENDS one
/// step from the next period start after today (D-1). Lender money
/// (received, principal repaid, interest paid) is a Vault entry
/// (`VaultRepository.recordEntry`), not written here.
class LenderRepository {
  LenderRepository({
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
  final Duration commitGrace;

  /// Every lender of the company (live, cache-first).
  Stream<List<VaultLender>> watchLenders(String cid) => _refs
      .vaultLenders(cid)
      .snapshots()
      .map(
        (QuerySnapshot<VaultLender> s) => <VaultLender>[
          for (final d in s.docs) d.data(),
        ],
      );

  /// D-1: a new lender with one rate step from the Vault start. The
  /// opening principal (as at the start) has no cash effect: the money is
  /// already inside opening capital. A flat lender also carries the
  /// original amount behind it; a monthly lender stores none.
  Future<LedgerWriteResult> addLender({
    required VaultSnapshot vault,
    required String name,
    String? phoneE164,
    required LenderInterestType interestType,
    required int dueDay,
    required int rateBps,
    Money openingPrincipal = Money.zero,
    Money openingOriginal = Money.zero,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    final settings = _setUp(vault);
    _throwFirst(
      validateNewLender(
        name: name,
        phoneE164: phoneE164,
        rateBps: rateBps,
        interestType: interestType,
        dueDay: dueDay,
        openingPrincipal: openingPrincipal,
        openingOriginal: openingOriginal,
      ),
    );
    final flat = interestType == LenderInterestType.flatOnOriginal;
    final now = _now;
    final actId = _uuid.v4();
    final trimmed = name.trim();
    final lender = VaultLender(
      id: _uuid.v4(),
      name: trimmed,
      nameLower: trimmed.toLowerCase(),
      phoneE164: phoneE164,
      interestType: interestType,
      dueDay: dueDay,
      rates: <LenderRate>[LenderRate(from: settings.startOn, rateBps: rateBps)],
      openingPrincipal: openingPrincipal,
      // A flat lender's original is never below its opening principal.
      openingOriginal: flat
          ? Money.max(openingOriginal, openingPrincipal)
          : Money.zero,
      activityId: actId,
      recordedBy: actor.uid,
      recordedByName: actor.name,
      clientRecordedAt: now,
      deviceId: actor.deviceId,
    );
    final event = ActivityBuilder.lenderAdded(
      id: actId,
      lender: lender,
      actor: actor.activity,
      now: now,
    );
    final b = ChunkedBatch(_db)
      ..primary(
        (WriteBatch w) =>
            w.set(_refs.vaultLender(vault.cid, lender.id), lender),
      );
    return _commit(b, vault.cid, lender.id, event, 'lender');
  });

  /// D-1: renames [lender], changes its phone ([phoneE164] null removes
  /// it) and / or its rate. A rate other than the latest step appends
  /// `{from: lenderNextPeriodStart(dueDay, today), rateBps}`, so it applies
  /// only from the next period. Null (nothing written) when nothing
  /// changed.
  Future<LedgerWriteResult?> editLender({
    required VaultSnapshot vault,
    required VaultLender lender,
    required String name,
    String? phoneE164,
    required int rateBps,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    _setUp(vault);
    final today = CivilDate.todayIst(_clock);
    _throwFirst(
      validateLenderEdit(
        before: lender,
        name: name,
        phoneE164: phoneE164,
        rateBps: rateBps,
        today: today,
      ),
    );
    final trimmed = name.trim();
    final rateChanged =
        lender.rates.isEmpty || lender.rates.last.rateBps != rateBps;
    final after = lender.copyWith(
      name: trimmed,
      nameLower: trimmed.toLowerCase(),
      phoneE164: phoneE164,
      rates: rateChanged
          ? <LenderRate>[
              ...lender.rates,
              LenderRate(
                from: lenderNextPeriodStart(lender.dueDay, today),
                rateBps: rateBps,
              ),
            ]
          : lender.rates,
    );
    final now = _now;
    final event = ActivityBuilder.lenderEdited(
      id: _uuid.v4(),
      before: lender,
      after: after,
      actor: actor.activity,
      now: now,
    );
    if (event == null) return Future<LedgerWriteResult?>.value();
    final b = ChunkedBatch(_db)
      ..primary(
        (WriteBatch w) =>
            w.update(_refs.vaultLender(vault.cid, lender.id), <String, Object?>{
              'name': after.name,
              'nameLower': after.nameLower,
              if (lender.phoneE164 != phoneE164)
                'phoneE164': phoneE164 ?? FieldValue.delete(),
              if (rateChanged)
                'rates': <Map<String, dynamic>>[
                  for (final r in after.rates) r.toJson(),
                ],
              'updatedAt': FieldValue.serverTimestamp(),
              'updatedBy': actor.uid,
            }),
      );
    return _commit(b, vault.cid, lender.id, event, 'lender edit');
  });

  // ----------------------------------------------------------- helpers

  DateTime get _now => _clock.nowIst().toUtc();

  static void _owner(LedgerActor actor) {
    if (actor.role != Role.owner) throw const PermissionDeniedFailure();
  }

  static VaultSettings _setUp(VaultSnapshot vault) {
    final s = vault.settings;
    if (s == null || !vault.company.vaultEnabled) {
      throw const ValidationFailure(
        VaultFields.vault,
        'Set up the Vault first.',
      );
    }
    return s;
  }

  Future<LedgerWriteResult> _commit(
    ChunkedBatch batch,
    String cid,
    String id,
    ActivityEvent event,
    String what,
  ) async {
    batch.primary(_activity.asOp(cid, event));
    final o = await awaitServerAck(batch.commit(), commitGrace, 'vault $what');
    return LedgerWriteResult(id, o);
  }

  static Future<T> _guarded<T>(Future<T> Function() body) {
    try {
      return body();
    } on AppFailure catch (f) {
      return Future<T>.error(f);
    }
  }

  static void _throwFirst(List<ValidationError> errors) {
    if (errors.isNotEmpty) {
      throw ValidationFailure(errors.first.field, errors.first.message);
    }
  }
}
