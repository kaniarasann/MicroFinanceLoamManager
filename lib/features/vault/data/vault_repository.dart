import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/firebase/activity_writer.dart';
import '../../../core/firebase/chunked_batch.dart';
import '../../../core/firebase/converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/firebase/write_outcome.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/time/ist_clock.dart';
import '../../../domain/activity/activity_builder.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../contracts/data/contract_repository.dart'
    show LedgerActor, LedgerWriteResult, optionalText;

export '../../contracts/data/contract_repository.dart'
    show LedgerActor, LedgerWriteResult;
export '../../../core/firebase/write_outcome.dart' show WriteOutcome;

/// One bank account entered at set-up (A-2).
typedef VaultBankInput = ({String name, String? last4, Money opening});

/// What the Vault write paths need to know about the active company's
/// Vault: built by the application layer from the live owner-only streams
/// (Task 6). [settings] is null before set-up.
final class VaultSnapshot {
  const VaultSnapshot({
    required this.company,
    this.settings,
    this.accounts = const <VaultAccount>[],
    this.entries = const <VaultEntry>[],
    this.categories = const <VaultCategory>[],
  });

  final Company company;
  final VaultSettings? settings;
  final List<VaultAccount> accounts;
  final List<VaultEntry> entries;
  final List<VaultCategory> categories;

  String get cid => company.id;

  /// The company's default bank id (null: none).
  String? get defaultBankId => company.defaultBankAccountId;

  VaultAccount? account(String id) {
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }
}

/// `companies/{cid}/vault*` writes (2026-12-17 run, Task 5). Owner only.
///
/// Every action is ONE [WriteBatch] (through [ChunkedBatch] with no spill,
/// so it asserts the op budget) holding the action's docs and exactly one
/// `activity` entry from [ActivityBuilder], via [ActivityWriter]. Creates
/// carry `activityId` naming that entry (the rules check it exists after
/// the batch), plus `recordedBy`, `recordedByName`, `recordedAt`
/// (`serverTimestamp()`), `clientRecordedAt`, `deviceId` and
/// `schemaVersion`. Edits are `update()`s of the rules' allow-listed keys
/// plus `updatedAt` (`serverTimestamp()`) and `updatedBy`, never a
/// whole-model `set()`. Batches queue offline ([WriteOutcome.queued]); no
/// transaction is used. Ids are client uuid v4, except the fixed `main`
/// settings doc, the `cash` account and a reversal's `rev-<originalId>`.
/// Nothing is written when a guard fails ([AppFailure]).
class VaultRepository {
  VaultRepository({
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

  // ------------------------------------------------------------- reads

  /// `vaultSettings/main` (live); null before set-up.
  Stream<VaultSettings?> watchSettings(String cid) => _refs
      .vaultSettings(cid)
      .snapshots()
      .map((DocumentSnapshot<VaultSettings> s) => s.exists ? s.data() : null);

  /// Every account, archived included (live).
  Stream<List<VaultAccount>> watchAccounts(String cid) =>
      _refs.vaultAccounts(cid).snapshots().map(_docs);

  /// Every Vault entry (live). Entries are few (owner-typed), so the whole
  /// collection is listened to; loan money is a separate query.
  Stream<List<VaultEntry>> watchEntries(String cid) =>
      _refs.vaultEntries(cid).snapshots().map(_docs);

  /// Custom expense categories (live).
  Stream<List<VaultCategory>> watchCategories(String cid) =>
      _refs.vaultCategories(cid).snapshots().map(_docs);

  /// Loan money since the Vault start (Section 2 §4): every `transactions`
  /// doc with `paidOn >= startOn`, whatever its contract's status (closed
  /// and rolled-over loans' money counts too). One range filter, so the
  /// automatic single-field `paidOn` index serves it; the type and
  /// cancelled-contract filters are applied by `vaultFlows`. Served from
  /// the persistence cache offline, pending writes included.
  Stream<List<LedgerTransaction>> watchLoanTransactionsSince(
    String cid,
    CivilDate startOn,
  ) => _refs
      .transactions(cid)
      .where('paidOn', isGreaterThanOrEqualTo: startOn.toString())
      .snapshots()
      .map(_docs);

  /// The company's cancelled contracts (single-field equality). `vaultFlows`
  /// only needs [Contract.status] to drop a cancelled loan's money; every
  /// other contract is counted.
  Stream<List<Contract>> watchCancelledContracts(String cid) => _refs
      .contracts(cid)
      .where('status', isEqualTo: ContractStatus.cancelled.name)
      .snapshots()
      .map(_docs);

  static List<T> _docs<T>(QuerySnapshot<T> s) => <T>[
    for (final d in s.docs) d.data(),
  ];

  // ------------------------------------------------------------ set-up

  /// A-2: one batch creating `vaultSettings/main`, the Cash account, the
  /// [banks], an `openingCapital` entry (dated exactly [startOn]) for every
  /// opening amount > ₹0, and setting the company's `vaultEnabled` (and
  /// `defaultBankAccountId` = the first bank, B-1), with one `vaultSetUp`
  /// entry. Expense categories are not written: the presets are code
  /// constants. At most [maxSetUpBanks] banks (rules lookup budget).
  Future<LedgerWriteResult> setUp({
    required Company company,
    required CivilDate startOn,
    required Money cashOpening,
    List<VaultBankInput> banks = const <VaultBankInput>[],
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    if (company.vaultEnabled) {
      throw const ValidationFailure(
        VaultFields.vault,
        'The Vault is already set up.',
      );
    }
    _throwFirst(
      validateVaultSetUp(
        startOn: startOn,
        today: _today,
        cashOpening: cashOpening,
        banks: banks,
      ),
    );
    final cid = company.id;
    final now = _now;
    final actId = _uuid.v4();
    final cash = _account(
      cashAccountId,
      VaultAccountKind.cash,
      'Cash',
      null,
      actId,
      actor,
      now,
    );
    final bankDocs = <(VaultAccount, Money)>[
      for (final b in banks)
        (
          _account(
            _uuid.v4(),
            VaultAccountKind.bank,
            b.name.trim(),
            optionalText(b.last4),
            actId,
            actor,
            now,
          ),
          b.opening,
        ),
    ];
    final openings = <VaultEntry>[
      for (final (VaultAccount a, Money m) in <(VaultAccount, Money)>[
        (cash, cashOpening),
        ...bankDocs,
      ])
        if (m.isPositive)
          _entry(
            id: _uuid.v4(),
            type: VaultEntryType.openingCapital,
            amount: m,
            on: startOn,
            accountId: a.id,
            activityId: actId,
            actor: actor,
            now: now,
          ),
    ];
    final defaultBank = bankDocs.isEmpty ? null : bankDocs.first.$1.id;
    final settings = VaultSettings(
      startOn: startOn,
      activityId: actId,
      recordedBy: actor.uid,
      recordedByName: actor.name,
      clientRecordedAt: now,
      deviceId: actor.deviceId,
    );
    final event = ActivityBuilder.vaultSetUp(
      id: actId,
      startOn: startOn,
      openingTotal: openings.fold(
        Money.zero,
        (Money s, VaultEntry e) => s + e.amount,
      ),
      bankCount: bankDocs.length,
      defaultBankAccountId: defaultBank,
      actor: actor.activity,
      now: now,
    );
    final b = ChunkedBatch(_db)
      ..primary((WriteBatch w) => w.set(_refs.vaultSettings(cid), settings))
      ..primary(
        (WriteBatch w) => w.update(_companyRef(cid), <String, Object?>{
          'vaultEnabled': true,
          'defaultBankAccountId': ?defaultBank,
        }),
      );
    for (final a in <VaultAccount>[cash, for (final (a, _) in bankDocs) a]) {
      b.primary((WriteBatch w) => w.set(_refs.vaultAccount(cid, a.id), a));
    }
    for (final e in openings) {
      b.primary((WriteBatch w) => w.set(_refs.vaultEntry(cid, e.id), e));
    }
    return _commit(b, cid, FirestorePaths.vaultSettingsId, event, 'set-up');
  });

  // ---------------------------------------------------------- accounts

  /// B-1: a new bank account. When the company has no default bank, it
  /// becomes the default in the same batch (`meta.madeDefault`).
  Future<LedgerWriteResult> addAccount({
    required VaultSnapshot vault,
    required String name,
    String? last4,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    _setUp(vault);
    _throwFirst(<ValidationError>[
      ...validateVaultAccountName(name, vault.accounts),
      ...validateLast4(last4),
    ]);
    final now = _now;
    final actId = _uuid.v4();
    final account = _account(
      _uuid.v4(),
      VaultAccountKind.bank,
      name.trim(),
      optionalText(last4),
      actId,
      actor,
      now,
    );
    final makeDefault = _usableBank(vault, vault.defaultBankId) == null;
    final event = ActivityBuilder.vaultAccountAdded(
      id: actId,
      account: account,
      madeDefault: makeDefault,
      actor: actor.activity,
      now: now,
    );
    final cid = vault.cid;
    final b = ChunkedBatch(_db)
      ..primary(
        (WriteBatch w) => w.set(_refs.vaultAccount(cid, account.id), account),
      );
    if (makeDefault) {
      b.primary(
        (WriteBatch w) => w.update(_companyRef(cid), <String, Object?>{
          'defaultBankAccountId': account.id,
        }),
      );
    }
    return _commit(b, cid, account.id, event, 'account');
  });

  /// Renames an account and / or changes a bank's last 4 digits. Null
  /// (nothing written) when nothing changed.
  Future<LedgerWriteResult?> editAccount({
    required VaultSnapshot vault,
    required String accountId,
    required String name,
    String? last4,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    _setUp(vault);
    final before = vault.account(accountId);
    if (before == null) throw const NotFoundFailure();
    final newLast4 = optionalText(last4);
    _throwFirst(<ValidationError>[
      ...validateVaultAccountName(name, vault.accounts, exceptId: accountId),
      ...validateLast4(newLast4),
      if (before.isCash && newLast4 != null)
        const ValidationError(VaultFields.last4, 'Cash has no account number.'),
    ]);
    final trimmed = name.trim();
    final after = before.copyWith(
      name: trimmed,
      nameLower: trimmed.toLowerCase(),
      last4: newLast4,
    );
    final now = _now;
    final event = ActivityBuilder.vaultAccountEdited(
      id: _uuid.v4(),
      before: before,
      after: after,
      actor: actor.activity,
      now: now,
    );
    if (event == null) return Future<LedgerWriteResult?>.value();
    final cid = vault.cid;
    final b = ChunkedBatch(_db)
      ..primary(
        (WriteBatch w) =>
            w.update(_refs.vaultAccount(cid, accountId), <String, Object?>{
              'name': after.name,
              'nameLower': after.nameLower,
              if (before.last4 != newLast4)
                'last4': newLast4 ?? FieldValue.delete(),
              ..._editStamp(actor),
            }),
      );
    return _commit(b, cid, accountId, event, 'account edit');
  });

  /// B-1: archives a bank whose derived [balance] is ₹0. The current
  /// default bank moves, in the same batch, to [newDefaultBankId] (another
  /// unarchived bank, required when one exists) or to none.
  Future<LedgerWriteResult> archiveAccount({
    required VaultSnapshot vault,
    required String accountId,
    required Money balance,
    String? newDefaultBankId,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    _setUp(vault);
    final account = vault.account(accountId);
    if (account == null) throw const NotFoundFailure();
    if (account.isCash) {
      throw const ValidationFailure(
        VaultFields.accountId,
        'Cash cannot be archived.',
      );
    }
    if (account.archived) {
      throw const ValidationFailure(
        VaultFields.accountId,
        'This account is already archived.',
      );
    }
    if (!balance.isZero) {
      throw const ValidationFailure(
        VaultFields.accountId,
        'Archive only when the balance is ₹0.',
      );
    }
    final wasDefault = vault.defaultBankId == accountId;
    VaultAccount? newDefault;
    if (wasDefault) {
      final others = <VaultAccount>[
        for (final a in vault.accounts)
          if (!a.isCash && !a.archived && a.id != accountId) a,
      ];
      if (others.isNotEmpty) {
        newDefault = others
            .where((VaultAccount a) => a.id == newDefaultBankId)
            .firstOrNull;
        if (newDefault == null) {
          throw const ValidationFailure(
            VaultFields.toAccountId,
            'Choose another default bank first.',
          );
        }
      }
    }
    final now = _now;
    final event = ActivityBuilder.vaultAccountArchived(
      id: _uuid.v4(),
      account: account,
      wasDefault: wasDefault,
      newDefault: newDefault,
      actor: actor.activity,
      now: now,
    );
    final cid = vault.cid;
    final b = ChunkedBatch(_db)
      ..primary(
        (WriteBatch w) => w.update(
          _refs.vaultAccount(cid, accountId),
          <String, Object?>{'archived': true, ..._editStamp(actor)},
        ),
      );
    if (wasDefault) {
      b.primary(
        (WriteBatch w) => w.update(_companyRef(cid), <String, Object?>{
          'defaultBankAccountId': newDefault?.id,
        }),
      );
    }
    return _commit(b, cid, accountId, event, 'account archive');
  });

  /// E-3: makes [accountId] (an unarchived bank) the default bank. Only
  /// transactions with no stamped account follow the new default.
  Future<LedgerWriteResult> setDefaultBank({
    required VaultSnapshot vault,
    required String accountId,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    _setUp(vault);
    final after = _usableBank(vault, accountId);
    if (after == null) {
      throw const ValidationFailure(
        VaultFields.accountId,
        'Choose a bank account that is not archived.',
      );
    }
    if (vault.defaultBankId == accountId) {
      throw const ValidationFailure(
        VaultFields.accountId,
        'This is already the default bank.',
      );
    }
    final now = _now;
    final event = ActivityBuilder.vaultDefaultBankChanged(
      id: _uuid.v4(),
      before: vault.defaultBankId == null
          ? null
          : vault.account(vault.defaultBankId!),
      after: after,
      actor: actor.activity,
      now: now,
    );
    final cid = vault.cid;
    final b = ChunkedBatch(_db)
      ..primary(
        (WriteBatch w) => w.update(_companyRef(cid), <String, Object?>{
          'defaultBankAccountId': accountId,
        }),
      );
    return _commit(b, cid, accountId, event, 'default bank');
  });

  // ----------------------------------------------------------- entries

  /// C-1: one regular entry (capital added, lender money, withdrawal or
  /// expense). [lender] is required for the lender types; a principal
  /// repayment above [lenderOutstanding] (when given) is refused (D-2).
  /// A negative balance is only a warning (B-3), never checked here.
  Future<LedgerWriteResult> recordEntry({
    required VaultSnapshot vault,
    required VaultEntryType type,
    required Money amount,
    required CivilDate on,
    required String accountId,
    VaultLender? lender,
    Money? lenderOutstanding,
    String? categoryId,
    String? note,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    final settings = _setUp(vault);
    _throwFirst(
      validateVaultEntry(
        type: type,
        amount: amount,
        on: on,
        accountId: accountId,
        accounts: vault.accounts,
        startOn: settings.startOn,
        today: _today,
        lenderId: type.isLender ? lender?.id : null,
        lenderName: lender?.name,
        lenderOutstanding: lenderOutstanding,
        categoryId: categoryId,
        categories: vault.categories,
        note: note,
      ),
    );
    final now = _now;
    final actId = _uuid.v4();
    final entry = _entry(
      id: _uuid.v4(),
      type: type,
      amount: amount,
      on: on,
      accountId: accountId,
      lenderId: type.isLender ? lender!.id : null,
      categoryId: type == VaultEntryType.expense ? categoryId : null,
      note: optionalText(note),
      activityId: actId,
      actor: actor,
      now: now,
    );
    final event = ActivityBuilder.vaultEntryRecorded(
      id: actId,
      entry: entry,
      account: vault.account(accountId)!,
      lender: type.isLender ? lender : null,
      categoryName: entry.categoryId == null
          ? null
          : _categoryName(vault, entry.categoryId!),
      actor: actor.activity,
      now: now,
    );
    return _commitEntries(vault.cid, <VaultEntry>[entry], event, 'entry');
  });

  /// B-2: a transfer between two different accounts (one entry, two legs).
  Future<LedgerWriteResult> recordTransfer({
    required VaultSnapshot vault,
    required Money amount,
    required CivilDate on,
    required String fromAccountId,
    required String toAccountId,
    String? note,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    final settings = _setUp(vault);
    _throwFirst(
      validateVaultTransfer(
        amount: amount,
        on: on,
        fromAccountId: fromAccountId,
        toAccountId: toAccountId,
        accounts: vault.accounts,
        startOn: settings.startOn,
        today: _today,
        note: note,
      ),
    );
    final now = _now;
    final actId = _uuid.v4();
    final entry = _entry(
      id: _uuid.v4(),
      type: VaultEntryType.transfer,
      amount: amount,
      on: on,
      accountId: fromAccountId,
      toAccountId: toAccountId,
      note: optionalText(note),
      activityId: actId,
      actor: actor,
      now: now,
    );
    final event = ActivityBuilder.vaultTransferRecorded(
      id: actId,
      entry: entry,
      from: vault.account(fromAccountId)!,
      to: vault.account(toAccountId)!,
      actor: actor.activity,
      now: now,
    );
    return _commitEntries(vault.cid, <VaultEntry>[entry], event, 'transfer');
  });

  /// C-3: reverses [original] on [on] with [reason]: id
  /// `rev-<originalId>`, the original's amount and account(s). Refused for
  /// a reversal and for an entry already reversed (a second `rev-` write
  /// would also be denied by the rules). [lender] labels the activity of a
  /// lender entry.
  Future<LedgerWriteResult> reverseEntry({
    required VaultSnapshot vault,
    required VaultEntry original,
    required CivilDate on,
    required String reason,
    VaultLender? lender,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    final settings = _setUp(vault);
    _throwFirst(
      validateVaultReversal(
        original: original,
        entries: vault.entries,
        on: on,
        reason: reason,
        startOn: settings.startOn,
        today: _today,
        lenders: <VaultLender>[?lender],
      ),
    );
    final now = _now;
    final actId = _uuid.v4();
    final reversal = _reversalOf(original, on, reason, actId, actor, now);
    final account =
        vault.account(original.accountId) ?? _unknown(original.accountId);
    final event = ActivityBuilder.vaultEntryReversed(
      id: actId,
      original: original,
      reversal: reversal,
      account: account,
      toAccount: original.toAccountId == null
          ? null
          : vault.account(original.toAccountId!) ??
                _unknown(original.toAccountId!),
      lender: original.type.isLender && lender?.id == original.lenderId
          ? lender
          : null,
      actor: actor.activity,
      now: now,
    );
    return _commitEntries(vault.cid, <VaultEntry>[reversal], event, 'reversal');
  });

  /// A-3 "Correct opening capital": in ONE batch, the reversal of the
  /// opening entry [original] and a new opening entry of [newAmount] in
  /// the same account, both dated at the current Vault start (the opening
  /// is corrected as at the start), under one `vaultEntryRecorded` entry.
  Future<LedgerWriteResult> correctOpening({
    required VaultSnapshot vault,
    required VaultEntry original,
    required Money newAmount,
    required String reason,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    final settings = _setUp(vault);
    if (original.type != VaultEntryType.openingCapital) {
      throw const ValidationFailure(
        VaultFields.vault,
        'Only an opening capital entry can be corrected here.',
      );
    }
    final start = settings.startOn;
    _throwFirst(
      validateVaultOpeningCorrection(
        original: original,
        entries: vault.entries,
        newAmount: newAmount,
        reason: reason,
        startOn: start,
        today: _today,
      ),
    );
    final now = _now;
    final actId = _uuid.v4();
    final reversal = _reversalOf(
      original,
      openingCorrectionOn(original, start),
      reason,
      actId,
      actor,
      now,
    );
    final replacement = _entry(
      id: _uuid.v4(),
      type: VaultEntryType.openingCapital,
      amount: newAmount,
      on: start,
      accountId: original.accountId,
      activityId: actId,
      actor: actor,
      now: now,
    );
    final event = ActivityBuilder.vaultOpeningCorrected(
      id: actId,
      original: original,
      reversal: reversal,
      replacement: replacement,
      account:
          vault.account(original.accountId) ?? _unknown(original.accountId),
      actor: actor.activity,
      now: now,
    );
    return _commitEntries(
      vault.cid,
      <VaultEntry>[reversal, replacement],
      event,
      'opening correction',
      primaryId: replacement.id,
    );
  });

  // --------------------------------------------- categories & settings

  /// C-2: a custom expense category (1–30 characters, unique ignoring
  /// case, presets included).
  Future<LedgerWriteResult> addCategory({
    required VaultSnapshot vault,
    required String name,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    _setUp(vault);
    _throwFirst(validateVaultCategoryName(name, vault.categories));
    final now = _now;
    final actId = _uuid.v4();
    final trimmed = name.trim();
    final category = VaultCategory(
      id: _uuid.v4(),
      name: trimmed,
      nameLower: trimmed.toLowerCase(),
      activityId: actId,
      recordedBy: actor.uid,
      recordedByName: actor.name,
      clientRecordedAt: now,
      deviceId: actor.deviceId,
    );
    final event = ActivityBuilder.vaultCategoryAdded(
      id: actId,
      category: category,
      actor: actor.activity,
      now: now,
    );
    final cid = vault.cid;
    final b = ChunkedBatch(_db)
      ..primary(
        (WriteBatch w) =>
            w.set(_refs.vaultCategory(cid, category.id), category),
      );
    return _commit(b, cid, category.id, event, 'category');
  });

  /// A-3: moves the Vault start to [newStart] (≤ today), re-writing
  /// `vaultSettings/main` with a new `activityId` and stamps, plus one
  /// `vaultStartChanged` entry. Refused while a non-reversed entry is dated
  /// before [newStart] ([startDateChangeBlocker]). Opening capital follows
  /// the start without a rewrite.
  Future<LedgerWriteResult> changeStartDate({
    required VaultSnapshot vault,
    required CivilDate newStart,
    required LedgerActor actor,
  }) => _guarded(() {
    _owner(actor);
    final settings = _setUp(vault);
    _throwFirst(
      validateVaultStartChange(
        current: settings.startOn,
        newStart: newStart,
        today: _today,
        entries: vault.entries,
      ),
    );
    final now = _now;
    final actId = _uuid.v4();
    final next = VaultSettings(
      startOn: newStart,
      activityId: actId,
      recordedBy: actor.uid,
      recordedByName: actor.name,
      clientRecordedAt: now,
      deviceId: actor.deviceId,
    );
    final event = ActivityBuilder.vaultStartChanged(
      id: actId,
      before: settings.startOn,
      after: newStart,
      actor: actor.activity,
      now: now,
    );
    final cid = vault.cid;
    final b = ChunkedBatch(_db)
      ..primary((WriteBatch w) => w.set(_refs.vaultSettings(cid), next));
    return _commit(b, cid, FirestorePaths.vaultSettingsId, event, 'start date');
  });

  // ----------------------------------------------------------- helpers

  CivilDate get _today => CivilDate.todayIst(_clock);

  DateTime get _now => _clock.nowIst().toUtc();

  DocumentReference<Map<String, dynamic>> _companyRef(String cid) =>
      _db.doc(FirestorePaths.company(cid));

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

  static VaultAccount? _usableBank(VaultSnapshot vault, String? id) {
    if (id == null) return null;
    final a = vault.account(id);
    return a != null && !a.isCash && !a.archived ? a : null;
  }

  static String _categoryName(VaultSnapshot vault, String id) =>
      presetExpenseCategory(id)?.name ??
      vault.categories.firstWhere((VaultCategory c) => c.id == id).name;

  /// A stand-in label for an account missing from the snapshot (a stale
  /// cache); the rules still check the account exists.
  VaultAccount _unknown(String id) => VaultAccount(
    id: id,
    kind: id == cashAccountId ? VaultAccountKind.cash : VaultAccountKind.bank,
    name: id == cashAccountId ? 'Cash' : 'Account',
    nameLower: id,
    activityId: '',
    recordedBy: '',
    recordedByName: '',
    clientRecordedAt: _now,
    deviceId: '',
  );

  static Map<String, Object?> _editStamp(LedgerActor actor) =>
      <String, Object?>{
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': actor.uid,
      };

  static VaultAccount _account(
    String id,
    VaultAccountKind kind,
    String name,
    String? last4,
    String activityId,
    LedgerActor actor,
    DateTime now,
  ) => VaultAccount(
    id: id,
    kind: kind,
    name: name,
    nameLower: name.toLowerCase(),
    last4: last4,
    activityId: activityId,
    recordedBy: actor.uid,
    recordedByName: actor.name,
    clientRecordedAt: now,
    deviceId: actor.deviceId,
  );

  static VaultEntry _entry({
    required String id,
    required VaultEntryType type,
    required Money amount,
    required CivilDate on,
    required String accountId,
    required String activityId,
    required LedgerActor actor,
    required DateTime now,
    String? toAccountId,
    String? lenderId,
    String? categoryId,
    String? note,
    String? reversesEntryId,
    String? reason,
  }) => VaultEntry(
    id: id,
    type: type,
    amount: amount,
    on: on,
    accountId: accountId,
    toAccountId: toAccountId,
    lenderId: lenderId,
    categoryId: categoryId,
    note: note,
    reversesEntryId: reversesEntryId,
    reason: reason,
    activityId: activityId,
    recordedBy: actor.uid,
    recordedByName: actor.name,
    clientRecordedAt: now,
    deviceId: actor.deviceId,
  );

  static VaultEntry _reversalOf(
    VaultEntry original,
    CivilDate on,
    String reason,
    String activityId,
    LedgerActor actor,
    DateTime now,
  ) => _entry(
    id: reversalIdFor(original.id),
    type: VaultEntryType.reversal,
    amount: original.amount,
    on: on,
    accountId: original.accountId,
    toAccountId: original.toAccountId,
    reversesEntryId: original.id,
    reason: reason.trim(),
    activityId: activityId,
    actor: actor,
    now: now,
  );

  Future<LedgerWriteResult> _commitEntries(
    String cid,
    List<VaultEntry> entries,
    ActivityEvent event,
    String what, {
    String? primaryId,
  }) {
    final b = ChunkedBatch(_db);
    for (final e in entries) {
      b.primary((WriteBatch w) => w.set(_refs.vaultEntry(cid, e.id), e));
    }
    return _commit(b, cid, primaryId ?? entries.first.id, event, what);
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

  /// Runs [body]; a guard's [AppFailure] becomes a failed future.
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
