import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/firebase/firebase_providers.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/clock_provider.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/core/time/today_provider.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/vault/application/account_stamp.dart';
import 'package:nordic_ledger/features/vault/application/vault_providers.dart';
import 'package:nordic_ledger/features/vault/data/vault_repository.dart';

import '../../domain/ledger/ledger_fixtures.dart' show makeContract, tx;
import 'vault_test_support.dart';

/// The real repository on fake Firestore, counting every listener attach.
final class _CountingVaultRepo extends VaultRepository {
  _CountingVaultRepo(FakeFirebaseFirestore db)
    : super(
        firestore: db,
        clock: FixedClock.ist(2026, 12, 17, 11),
        commitGrace: const Duration(milliseconds: 20),
      );

  final List<String> attaches = <String>[];

  @override
  Stream<VaultSettings?> watchSettings(String cid) {
    attaches.add('settings');
    return super.watchSettings(cid);
  }

  @override
  Stream<List<VaultAccount>> watchAccounts(String cid) {
    attaches.add('accounts');
    return super.watchAccounts(cid);
  }

  @override
  Stream<List<VaultEntry>> watchEntries(String cid) {
    attaches.add('entries');
    return super.watchEntries(cid);
  }

  @override
  Stream<List<VaultCategory>> watchCategories(String cid) {
    attaches.add('categories');
    return super.watchCategories(cid);
  }

  @override
  Stream<List<LedgerTransaction>> watchLoanTransactionsSince(
    String cid,
    CivilDate startOn,
  ) {
    attaches.add('loanTxs:$startOn');
    return super.watchLoanTransactionsSince(cid, startOn);
  }

  @override
  Stream<List<Contract>> watchCancelledContracts(String cid) {
    attaches.add('cancelled');
    return super.watchCancelledContracts(cid);
  }
}

const FinancialYear _fy26 = FinancialYear(2026);

List<Override> _overrides(
  FakeFirebaseFirestore db,
  _CountingVaultRepo repo, {
  required Role? role,
  FixedClock? clock,
  Override? roleOverride,
}) => <Override>[
  firestoreProvider.overrideWithValue(db),
  clockProvider.overrideWithValue(clock ?? FixedClock.ist(2026, 12, 17, 11)),
  activeCompanyIdProvider.overrideWithValue(
    const AsyncData<String?>(kVaultCid),
  ),
  currentUidProvider.overrideWithValue(kOwnerUid),
  roleOverride ?? currentRoleProvider.overrideWithValue(role),
  // fake_cloud_firestore does not re-emit a converted doc ref on update, so
  // the raw doc is listened to and re-read through the codec.
  activeCompanyProvider.overrideWith(
    (Ref ref) => db
        .doc('companies/$kVaultCid')
        .snapshots()
        .asyncMap((_) => TypedRefs(db).company(kVaultCid).get())
        .map((DocumentSnapshot<Company> s) => s.data()),
  ),
  vaultRepositoryProvider.overrideWithValue(repo),
];

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Listens to every Vault provider, as the Vault home + dashboard card +
/// payment form together would.
void _listenAll(ProviderContainer c) {
  for (final ProviderListenable<Object?> p in <ProviderListenable<Object?>>[
    vaultSettingsProvider,
    vaultAccountsProvider,
    vaultEntriesProvider,
    vaultCategoriesProvider,
    vaultLoanTransactionsProvider,
    vaultCancelledContractsProvider,
    vaultFlowsProvider,
    vaultBalancesProvider,
    vaultYearsProvider,
    vaultYearSummaryProvider(_fy26),
    vaultSnapshotProvider,
    accountStampProvider,
  ]) {
    c.listen<Object?>(p, (_, _) {});
  }
}

Money _bal(ProviderContainer c, String id) =>
    c.read(vaultBalancesProvider).requireValue!.of(id);

Money _total(ProviderContainer c) =>
    c.read(vaultBalancesProvider).requireValue!.total;

/// A loan tx written in its own batch. Offline ([VaultDb.offline]) the
/// commit never completes: the doc is only in the local cache.
void _writeTx(VaultDb db, LedgerTransaction t) {
  final b = db.batch()..set(TypedRefs(db).transaction(kVaultCid, t.id), t);
  unawaited(b.commit());
}

void main() {
  late VaultDb db;
  late _CountingVaultRepo repo;

  setUp(() async {
    db = VaultDb();
    await seedVault(db);
    repo = _CountingVaultRepo(db);
  });

  ProviderContainer container(Role? role, {FixedClock? clock}) {
    final c = ProviderContainer(
      overrides: _overrides(db, repo, role: role, clock: clock),
    );
    addTearDown(c.dispose);
    return c;
  }

  group('collectors never subscribe', () {
    for (final Role? role in <Role?>[Role.collector, null]) {
      test('role ${role?.name ?? 'unknown'}: no vault listener, empty '
          'state', () async {
        final c = container(role);
        _listenAll(c);
        await _settle();
        expect(repo.attaches, isEmpty);
        expect(c.read(vaultReadableProvider), isFalse);
        expect(c.read(vaultFlowsProvider).requireValue, isEmpty);
        expect(c.read(vaultBalancesProvider).requireValue, isNull);
        expect(c.read(vaultYearsProvider), isEmpty);
        expect(c.read(vaultYearSummaryProvider(_fy26)).requireValue, isNull);
        expect(c.read(vaultSnapshotProvider).requireValue, isNull);
        expect(c.read(vaultAccountsProvider).requireValue, isEmpty);
        expect(c.read(vaultLoanTransactionsProvider).requireValue, isEmpty);
      });
    }

    test('a collector still gets the silent default-bank stamp from the '
        'company doc', () async {
      final c = container(Role.collector);
      c.listen<AccountStamp>(accountStampProvider, (_, _) {});
      await _settle();
      final stamp = c.read(accountStampProvider);
      expect(stamp.mode, AccountStampMode.silent);
      expect(stamp.showPicker, isFalse);
      expect(
        stamp.defaultFor(TxType.payment, paymentMode: PaymentMode.upi),
        kHdfc,
      );
      expect(
        stamp.defaultFor(TxType.payment, paymentMode: PaymentMode.cash),
        cashAccountId,
      );
      expect(repo.attaches, isEmpty);
    });

    test('owner → collector: figures go empty and nothing attaches after '
        'the switch', () async {
      final c = ProviderContainer(
        overrides: _overrides(
          db,
          repo,
          role: Role.owner,
          roleOverride: currentRoleProvider.overrideWith(
            (Ref ref) => ref.watch(_testRoleProvider),
          ),
        ),
      );
      addTearDown(c.dispose);
      _listenAll(c);
      await _settle();
      expect(_total(c), rs(2500000));
      final attached = repo.attaches.length;
      expect(attached, 6);

      c.read(_testRoleProvider.notifier).set(Role.collector);
      await _settle();
      expect(repo.attaches, hasLength(attached));
      expect(c.read(vaultFlowsProvider).requireValue, isEmpty);
      expect(c.read(vaultBalancesProvider).requireValue, isNull);
      expect(c.read(vaultSnapshotProvider).requireValue, isNull);
      expect(c.read(vaultAccountsProvider).requireValue, isEmpty);
      expect(c.read(accountStampProvider).mode, AccountStampMode.silent);
    });
  });

  group('owner', () {
    test('attaches each listener once; balances and FY summary from the '
        'set-up', () async {
      final c = container(Role.owner);
      _listenAll(c);
      await _settle();
      expect(repo.attaches..sort(), <String>[
        'accounts',
        'cancelled',
        'categories',
        'entries',
        'loanTxs:2026-04-01',
        'settings',
      ]);
      expect(_bal(c, cashAccountId), rs(500000));
      expect(_bal(c, kHdfc), rs(2000000));
      expect(_total(c), rs(2500000));
      expect(c.read(vaultYearsProvider), <FinancialYear>[_fy26]);
      final y = c.read(vaultYearSummaryProvider(_fy26)).requireValue!;
      expect(y.total.opening, rs(2500000));
      expect(y.total.closing, rs(2500000));
      final snap = c.read(vaultSnapshotProvider).requireValue!;
      expect(snap.settings!.startOn, kStart);
      expect(snap.accounts, hasLength(2));
      expect(snap.defaultBankId, kHdfc);
      final stamp = c.read(accountStampProvider);
      expect(stamp.showPicker, isTrue);
      expect(stamp.defaultFor(TxType.disbursement), cashAccountId);
    });

    test('balances move from a cached write before any server ack', () async {
      final c = container(Role.owner);
      _listenAll(c);
      await _settle();
      expect(_total(c), rs(2500000));

      db.offline = true; // batches land in the cache, never acked
      final vault = c.read(vaultSnapshotProvider).requireValue!;
      final r = await vaultRepo(db).recordEntry(
        vault: vault,
        type: VaultEntryType.expense,
        amount: rs(3000),
        on: const CivilDate(2026, 6, 16),
        accountId: cashAccountId,
        categoryId: 'fuel',
        actor: kOwner,
      );
      expect(r.outcome, WriteOutcome.queued);
      await _settle();
      expect(_bal(c, cashAccountId), rs(497000));

      // A collector's UPI payment stamped with the default bank (Gate 1),
      // still pending.
      _writeTx(
        db,
        tx(
          'c1',
          rs(11000),
          const CivilDate(2026, 12, 1),
          id: 'pay-1',
        ).copyWith(accountId: kHdfc),
      );
      await _settle();
      expect(_bal(c, kHdfc), rs(2011000));
      expect(_total(c), rs(2508000));
      final y = c.read(vaultYearSummaryProvider(_fy26)).requireValue!;
      expect(y.total.closing, rs(2508000));
      expect(y.total.opening, rs(2500000));
    });

    test('loan money counts from the start; cancelled loans never count; '
        'an unstamped old UPI payment follows the default bank', () async {
      await TypedRefs(db)
          .contract(kVaultCid, 'c-x')
          .set(makeContract(id: 'c-x', status: ContractStatus.cancelled));
      final c = container(Role.owner);
      _listenAll(c);
      await _settle();
      // Before the start: not even in the query.
      _writeTx(db, tx('c1', rs(7000), const CivilDate(2026, 3, 31)));
      // A cancelled loan's payout and payment.
      _writeTx(
        db,
        tx(
          'c-x',
          rs(90000),
          const CivilDate(2026, 5, 1),
          type: TxType.disbursement,
        ),
      );
      _writeTx(db, tx('c-x', rs(10000), const CivilDate(2026, 5, 8)));
      // An old UPI payment with no account → the current default (E-3).
      _writeTx(db, tx('c1', rs(5000), const CivilDate(2026, 5, 9)));
      // A disbursement with no account → Cash.
      _writeTx(
        db,
        tx(
          'c2',
          rs(40000),
          const CivilDate(2026, 5, 10),
          type: TxType.disbursement,
        ),
      );
      await _settle();
      expect(c.read(vaultLoanTransactionsProvider).requireValue, hasLength(4));
      expect(_bal(c, kHdfc), rs(2005000));
      expect(_bal(c, cashAccountId), rs(460000));
    });

    test('a default-bank change re-resolves only unstamped txs', () async {
      final c = container(Role.owner);
      _listenAll(c);
      await _settle();
      _writeTx(db, tx('c1', rs(5000), const CivilDate(2026, 5, 9)));
      _writeTx(
        db,
        tx(
          'c1',
          rs(2000),
          const CivilDate(2026, 5, 10),
        ).copyWith(accountId: kHdfc),
      );
      await _settle();
      expect(_bal(c, kHdfc), rs(2007000));
      await db.doc('companies/$kVaultCid').update(<String, Object?>{
        'defaultBankAccountId': FieldValue.delete(),
      });
      await _settle();
      // Unstamped UPI → Cash now; the stamped one stays at HDFC (Gate 1).
      expect(_bal(c, kHdfc), rs(2002000));
      expect(_bal(c, cashAccountId), rs(505000));
    });
  });

  group('memoisation per input identity', () {
    test('an unrelated company-doc change reuses the same figures', () async {
      final c = container(Role.owner);
      _listenAll(c);
      await _settle();
      final memo = c.read(vaultMemoProvider);
      final flows = c.read(vaultFlowsProvider).requireValue;
      final year = c.read(vaultYearSummaryProvider(_fy26)).requireValue;
      final bal = c.read(vaultBalancesProvider).requireValue;
      final counts = (
        memo.flowsComputeCount,
        memo.yearComputeCount,
        memo.balancesComputeCount,
      );
      expect(counts, (1, 1, 1));

      await db.doc('companies/$kVaultCid').update(<String, Object?>{
        'nextLoanNo': 9,
      });
      await _settle();
      expect(c.read(vaultFlowsProvider).requireValue, same(flows));
      expect(c.read(vaultYearSummaryProvider(_fy26)).requireValue, same(year));
      expect(c.read(vaultBalancesProvider).requireValue, same(bal));
      expect((
        memo.flowsComputeCount,
        memo.yearComputeCount,
        memo.balancesComputeCount,
      ), counts);
    });

    test('a new day re-runs the year / balances, not the flows', () async {
      final clock = FixedClock.ist(2026, 12, 17, 11);
      final c = container(Role.owner, clock: clock);
      _listenAll(c);
      await _settle();
      final memo = c.read(vaultMemoProvider);
      final flows = c.read(vaultFlowsProvider).requireValue;
      clock.now = DateTime(2026, 12, 18, 9);
      c.read(todayProvider.notifier).refresh();
      await _settle();
      expect(c.read(vaultFlowsProvider).requireValue, same(flows));
      expect(memo.flowsComputeCount, 1);
      expect(memo.yearComputeCount, 2);
      expect(memo.balancesComputeCount, 2);
    });

    test('a new snapshot recomputes the flows once', () {
      final memo = VaultMemo();
      final settings = VaultSettings(
        startOn: kStart,
        activityId: 'a',
        recordedBy: kOwnerUid,
        recordedByName: 'Ravi',
        clientRecordedAt: DateTime.utc(2026, 4),
        deviceId: 'd',
      );
      final accounts = <VaultAccount>[];
      final entries = <VaultEntry>[];
      final txs = <LedgerTransaction>[];
      final cancelled = <Contract>[];
      List<VaultFlow> run({List<LedgerTransaction>? loanTxs, String? bank}) =>
          memo.flows(
            settings: settings,
            accounts: accounts,
            entries: entries,
            loanTxs: loanTxs ?? txs,
            cancelledContracts: cancelled,
            defaultBankId: bank,
          );
      final a = run();
      expect(run(), same(a));
      expect(memo.flowsComputeCount, 1);
      expect(run(loanTxs: <LedgerTransaction>[]), isNot(same(a)));
      expect(memo.flowsComputeCount, 2);
      run(loanTxs: <LedgerTransaction>[], bank: 'b');
      expect(memo.flowsComputeCount, 3);
    });
  });

  group('accountStampFor', () {
    final off = vaultCompany();
    final on = vaultCompany(enabled: true, defaultBank: 'hdfc');
    final noBank = vaultCompany(enabled: true);

    test('no company or no Vault → nothing stamped, no picker (E-2)', () {
      for (final Role? role in <Role?>[Role.owner, Role.collector, null]) {
        expect(accountStampFor(company: null, role: role), AccountStamp.off);
        final s = accountStampFor(company: off, role: role);
        expect(s, AccountStamp.off);
        expect(s.stamps, isFalse);
        expect(s.showPicker, isFalse);
        expect(s.defaultFor(TxType.disbursement), isNull);
      }
    });

    test('owner → picker; collector / unknown → silent', () {
      expect(
        accountStampFor(company: on, role: Role.owner).mode,
        AccountStampMode.picker,
      );
      expect(
        accountStampFor(company: on, role: Role.collector).mode,
        AccountStampMode.silent,
      );
      expect(
        accountStampFor(company: on, role: null).mode,
        AccountStampMode.silent,
      );
    });

    test('defaults by type and mode', () {
      final s = accountStampFor(company: on, role: Role.collector);
      expect(s.defaultFor(TxType.disbursement), cashAccountId);
      expect(s.defaultFor(TxType.payment), cashAccountId);
      expect(
        s.defaultFor(TxType.payment, paymentMode: PaymentMode.bank),
        'hdfc',
      );
      expect(s.defaultFor(TxType.reversal), isNull);
      expect(s.defaultFor(TxType.waiver), isNull);
      final n = accountStampFor(company: noBank, role: Role.owner);
      expect(
        n.defaultFor(TxType.payment, paymentMode: PaymentMode.upi),
        cashAccountId,
      );
    });

    test('value equality', () {
      expect(
        accountStampFor(company: on, role: Role.owner),
        const AccountStamp(
          mode: AccountStampMode.picker,
          defaultBankId: 'hdfc',
        ),
      );
      expect(
        accountStampFor(company: on, role: Role.owner).hashCode,
        const AccountStamp(
          mode: AccountStampMode.picker,
          defaultBankId: 'hdfc',
        ).hashCode,
      );
      expect(AccountStamp.off.toString(), contains('none'));
    });
  });
}

/// A switchable role for the owner → collector test.
final _testRoleProvider = NotifierProvider<_TestRole, Role?>(_TestRole.new);

final class _TestRole extends Notifier<Role?> {
  @override
  Role? build() => Role.owner;

  // A setter would read oddly at the call site.
  // ignore: use_setters_to_change_properties
  void set(Role? role) => state = role;
}
