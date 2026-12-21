import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/ledger/lender_interest.dart';
import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart';
import '../../contracts/application/contract_providers.dart'
    show readLedgerActor;
import '../data/vault_repository.dart';
import 'vault_providers.dart';

part 'vault_actions.g.dart';

/// Vault use-cases for the screens (owner only; the repository and the
/// rules enforce it too). Each is ONE offline-capable batch with exactly
/// one activity entry (`VaultRepository`). The Vault docs are read from
/// [vaultSnapshotProvider] at save time, so the repository's guards (name
/// taken, already reversed, start-date blocker) see the latest cache.
@Riverpod(keepAlive: true)
VaultActions vaultActions(Ref ref) => VaultActions(ref);

class VaultActions {
  VaultActions(this._ref);

  final Ref _ref;

  VaultRepository get _repo => _ref.read(vaultRepositoryProvider);

  /// The Vault as of now; [NotFoundFailure] before it has loaded.
  VaultSnapshot _vault() {
    final v = _ref.read(vaultSnapshotProvider).value;
    if (v == null) throw const NotFoundFailure();
    return v;
  }

  /// A-2: one offline-capable batch with one `vaultSetUp` activity entry.
  /// The company doc is read at save time (it carries `vaultEnabled`).
  Future<LedgerWriteResult> setUp({
    required CivilDate startOn,
    required Money cashOpening,
    required List<VaultBankInput> banks,
  }) async {
    final company = await _ref.read(activeCompanyProvider.future);
    if (company == null) throw const NotFoundFailure();
    final actor = await readLedgerActor(_ref);
    return _repo.setUp(
      company: company,
      startOn: startOn,
      cashOpening: cashOpening,
      banks: banks,
      actor: actor,
    );
  }

  /// C-1: capital added, owner withdrawal or expense (the Add entry
  /// sheet). Lender money goes through [recordLenderEntry].
  Future<LedgerWriteResult> recordEntry({
    required VaultEntryType type,
    required Money amount,
    required CivilDate on,
    required String accountId,
    String? categoryId,
    String? note,
  }) async {
    final actor = await readLedgerActor(_ref);
    return _repo.recordEntry(
      vault: _vault(),
      type: type,
      amount: amount,
      on: on,
      accountId: accountId,
      categoryId: categoryId,
      note: note,
      actor: actor,
    );
  }

  /// B-2: a transfer between two of the owner's accounts.
  Future<LedgerWriteResult> recordTransfer({
    required Money amount,
    required CivilDate on,
    required String fromAccountId,
    required String toAccountId,
    String? note,
  }) async {
    final actor = await readLedgerActor(_ref);
    return _repo.recordTransfer(
      vault: _vault(),
      amount: amount,
      on: on,
      fromAccountId: fromAccountId,
      toAccountId: toAccountId,
      note: note,
      actor: actor,
    );
  }

  /// C-3: reverses [original] on [on] with [reason].
  Future<LedgerWriteResult> reverseEntry({
    required VaultEntry original,
    required CivilDate on,
    required String reason,
  }) async {
    final actor = await readLedgerActor(_ref);
    final lenderId = original.lenderId;
    return _repo.reverseEntry(
      vault: _vault(),
      original: original,
      on: on,
      reason: reason,
      // A lender entry's reversal is logged on the lender.
      lender: lenderId == null
          ? null
          : (_ref.read(vaultLendersProvider).value ?? const <VaultLender>[])
                .where((VaultLender l) => l.id == lenderId)
                .firstOrNull,
      actor: actor,
    );
  }

  /// A-3: reverses the opening entry [original] and records [newAmount],
  /// both dated on the current Vault start.
  Future<LedgerWriteResult> correctOpening({
    required VaultEntry original,
    required Money newAmount,
    required String reason,
  }) async {
    final actor = await readLedgerActor(_ref);
    return _repo.correctOpening(
      vault: _vault(),
      original: original,
      newAmount: newAmount,
      reason: reason,
      actor: actor,
    );
  }

  /// B-1: a new bank account (the default bank when there is none).
  Future<LedgerWriteResult> addAccount({
    required String name,
    String? last4,
  }) async {
    final actor = await readLedgerActor(_ref);
    return _repo.addAccount(
      vault: _vault(),
      name: name,
      last4: last4,
      actor: actor,
    );
  }

  /// Renames an account / changes a bank's last 4. Null when unchanged.
  Future<LedgerWriteResult?> editAccount({
    required String accountId,
    required String name,
    String? last4,
  }) async {
    final actor = await readLedgerActor(_ref);
    return _repo.editAccount(
      vault: _vault(),
      accountId: accountId,
      name: name,
      last4: last4,
      actor: actor,
    );
  }

  /// B-1: archives a bank whose balance today is ₹0 (derived at save
  /// time). Archiving the default bank moves the default to
  /// [newDefaultBankId] (or to none) in the same batch.
  Future<LedgerWriteResult> archiveAccount({
    required String accountId,
    String? newDefaultBankId,
  }) async {
    final actor = await readLedgerActor(_ref);
    final balances = _ref.read(vaultBalancesProvider).value;
    if (balances == null) throw const NotFoundFailure();
    return _repo.archiveAccount(
      vault: _vault(),
      accountId: accountId,
      balance: balances.of(accountId),
      newDefaultBankId: newDefaultBankId,
      actor: actor,
    );
  }

  /// E-3: a new default bank.
  Future<LedgerWriteResult> setDefaultBank({required String accountId}) async {
    final actor = await readLedgerActor(_ref);
    return _repo.setDefaultBank(
      vault: _vault(),
      accountId: accountId,
      actor: actor,
    );
  }

  /// A-3: moves the Vault start.
  Future<LedgerWriteResult> changeStartDate({
    required CivilDate newStart,
  }) async {
    final actor = await readLedgerActor(_ref);
    return _repo.changeStartDate(
      vault: _vault(),
      newStart: newStart,
      actor: actor,
    );
  }

  /// C-2: a custom expense category.
  Future<LedgerWriteResult> addCategory({required String name}) async {
    final actor = await readLedgerActor(_ref);
    return _repo.addCategory(vault: _vault(), name: name, actor: actor);
  }

  // ----------------------------------------------------------- lenders

  VaultLender _lender(String id) {
    final l = (_ref.read(vaultLendersProvider).value ?? const <VaultLender>[])
        .where((VaultLender l) => l.id == id)
        .firstOrNull;
    if (l == null) throw const NotFoundFailure();
    return l;
  }

  /// D-1: a new capital lender (one batch, one `lenderAdded` entry).
  Future<LedgerWriteResult> addLender({
    required String name,
    String? phoneE164,
    required LenderInterestType interestType,
    required int dueDay,
    required int rateBps,
    Money openingPrincipal = Money.zero,
    Money openingOriginal = Money.zero,
  }) async {
    final actor = await readLedgerActor(_ref);
    return _ref
        .read(lenderRepositoryProvider)
        .addLender(
          vault: _vault(),
          name: name,
          phoneE164: phoneE164,
          interestType: interestType,
          dueDay: dueDay,
          rateBps: rateBps,
          openingPrincipal: openingPrincipal,
          openingOriginal: openingOriginal,
          actor: actor,
        );
  }

  /// D-1: name / phone / rate (appended from the next period). Null when
  /// nothing changed.
  Future<LedgerWriteResult?> editLender({
    required String lenderId,
    required String name,
    String? phoneE164,
    required int rateBps,
  }) async {
    final actor = await readLedgerActor(_ref);
    return _ref
        .read(lenderRepositoryProvider)
        .editLender(
          vault: _vault(),
          lender: _lender(lenderId),
          name: name,
          phoneE164: phoneE164,
          rateBps: rateBps,
          actor: actor,
        );
  }

  /// C-1 / D-2: money received from, principal repaid to, or interest paid
  /// to a lender. A principal repayment above the lender's
  /// `maxRepayable(on)` (replayed from the entries at save time) is
  /// refused.
  Future<LedgerWriteResult> recordLenderEntry({
    required String lenderId,
    required VaultEntryType type,
    required Money amount,
    required CivilDate on,
    required String accountId,
    String? note,
  }) async {
    final actor = await readLedgerActor(_ref);
    final vault = _vault();
    final lender = _lender(lenderId);
    final settings = vault.settings;
    final max = type == VaultEntryType.lenderPrincipalRepaid && settings != null
        ? replayLender(
            lender,
            vault.entries,
            asOf: on,
            startOn: settings.startOn,
          ).maxRepayable(on)
        : null;
    return _repo.recordEntry(
      vault: vault,
      type: type,
      amount: amount,
      on: on,
      accountId: accountId,
      lender: lender,
      lenderOutstanding: max,
      note: note,
      actor: actor,
    );
  }
}
