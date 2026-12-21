import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/firebase/firebase_providers.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/core/time/clock_provider.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/auth/application/auth_providers.dart';
import 'package:nordic_ledger/features/auth/application/device_id_provider.dart';
import 'package:nordic_ledger/features/auth/data/secure_key_value_store.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/notifications/application/notification_providers.dart';
import 'package:nordic_ledger/features/notifications/data/local_notification_gateway.dart';
import 'package:nordic_ledger/features/onboarding/data/user_settings_repository.dart';
import 'package:nordic_ledger/features/vault/application/vault_providers.dart';

import '../auth/auth_fakes.dart';
import '../vault/vault_test_support.dart';

// Task 12 (D-5): the scheduler merges the lender interest reminders into
// the one `replaceAll`, owners with a Vault only.

const CivilDate _dec1 = CivilDate(2026, 12, 1);

final class _Rig {
  _Rig(this.db, this.gateway, this.container);

  final VaultDb db;
  final InMemoryNotificationGateway gateway;
  final ProviderContainer container;

  List<ScheduledNotification> get lender => <ScheduledNotification>[
    for (final s in gateway.scheduled)
      if (s.plan.kind == NotificationKind.lenderInterest) s,
  ];
}

Future<void> _pump() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  await Future<void>.delayed(const Duration(milliseconds: 50));
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// A Vault (start 1 Apr 2026) with Ramesh Capital: ₹10,00,000 received on
/// 1 Apr at 1.5% a month, due on the 1st, ₹1,05,000 interest paid (May to
/// Nov), so ₹15,000 falls due on 1 Dec.
Future<VaultDb> _vaultWithLender({bool vault = true}) async {
  final db = VaultDb();
  if (!vault) {
    await seedVaultCompany(db);
    return db;
  }
  await seedVault(db);
  await lenderRepo(db, uuid: SeqIds('s')).addLender(
    vault: await readVault(db),
    name: 'Ramesh Capital',
    interestType: LenderInterestType.monthlyOnOutstanding,
    dueDay: 1,
    rateBps: 150,
    actor: kOwner,
  );
  final lender = (await readLenders(db)).single;
  final repo = vaultRepo(db, uuid: SeqIds('se'));
  await repo.recordEntry(
    vault: await readVault(db),
    type: VaultEntryType.lenderReceived,
    amount: rs(1000000),
    on: kStart,
    accountId: kHdfc,
    lender: lender,
    actor: kOwner,
  );
  await repo.recordEntry(
    vault: await readVault(db),
    type: VaultEntryType.lenderInterestPaid,
    amount: rs(105000),
    on: const CivilDate(2026, 4, 2),
    accountId: kHdfc,
    lender: lender,
    actor: kOwner,
  );
  return db;
}

Future<_Rig> _rig({
  Role role = Role.owner,
  bool vault = true,
  FixedClock? clock,
}) async {
  final db = await _vaultWithLender(vault: vault);
  final gateway = InMemoryNotificationGateway();
  final c = ProviderContainer(
    overrides: <Override>[
      firestoreProvider.overrideWithValue(db),
      clockProvider.overrideWithValue(clock ?? FixedClock.ist(2026, 12, 1, 7)),
      activeCompanyIdProvider.overrideWithValue(
        const AsyncData<String?>(kVaultCid),
      ),
      currentUidProvider.overrideWithValue(kOwnerUid),
      currentRoleProvider.overrideWithValue(role),
      activeCompanyNameProvider.overrideWithValue('Sri Lakshmi Finance'),
      ledgerActorNameProvider.overrideWithValue('Ravi'),
      deviceIdProvider.overrideWith((Ref ref) async => 'dev-owner'),
      activeCompanyProvider.overrideWith(
        (Ref ref) => db
            .doc('companies/$kVaultCid')
            .snapshots()
            .asyncMap((_) => TypedRefs(db).company(kVaultCid).get())
            .map((DocumentSnapshot<Company> s) => s.data()),
      ),
      vaultRepositoryProvider.overrideWithValue(
        vaultRepo(db, uuid: SeqIds('f')),
      ),
      lenderRepositoryProvider.overrideWithValue(
        lenderRepo(db, uuid: SeqIds('l')),
      ),
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(signedIn: kAsha),
      ),
      secureKeyValueStoreProvider.overrideWithValue(
        InMemorySecureKeyValueStore(),
      ),
      biometricServiceProvider.overrideWithValue(FakeBiometricService()),
      localNotificationGatewayProvider.overrideWithValue(gateway),
      notificationDebounceProvider.overrideWithValue(Duration.zero),
    ],
  );
  addTearDown(c.dispose);
  c.listen(collectionNotificationSchedulerProvider, (_, _) {});
  await _pump();
  return _Rig(db, gateway, c);
}

void main() {
  test('owner with a Vault: the lender reminder is scheduled at the digest '
      'time with the Record interest deep link (D-5)', () async {
    final r = await _rig();
    final n = r.lender.single;
    expect(n.plan.id, lenderInterestIdBase);
    expect(n.plan.date, _dec1);
    expect(n.plan.time, DigestTime.fallback);
    expect(n.plan.title, 'Sri Lakshmi Finance');
    expect(n.plan.body, 'Interest due to Ramesh Capital: ₹15,000 today');
    expect(
      n.payload,
      AppRoutes.withCompany(
        AppRoutes.vaultLenderInterest(n.plan.lenderId!),
        kVaultCid,
      ),
    );
    expect(AppRoutes.isNotificationTarget(n.payload), isTrue);
    // Merged into the one plan the scheduler sent.
    expect(
      r.container.read(collectionNotificationSchedulerProvider),
      contains(n.plan),
    );
  });

  test('both plans go out in a single replaceAll (the gateway replaces '
      'everything)', () async {
    final r = await _rig();
    final calls = r.gateway.replaceCalls;
    // A loan-side change re-plans: the lender reminder survives it.
    await UserSettingsRepository(firestore: r.db).setNotificationPrefs(
      kOwnerUid,
      const NotificationPrefs(digestTime: '07:30'),
    );
    await _pump();
    expect(r.gateway.replaceCalls, greaterThan(calls));
    expect(r.lender.single.plan.time, const DigestTime(7, 30));
  });

  test('recording the interest re-plans: nothing due → no reminder', () async {
    final r = await _rig();
    expect(r.lender, hasLength(1));
    final lender = (await readLenders(r.db)).single;
    await vaultRepo(r.db, uuid: SeqIds('pay')).recordEntry(
      vault: await readVault(r.db),
      type: VaultEntryType.lenderInterestPaid,
      amount: rs(15000),
      on: _dec1,
      accountId: kHdfc,
      lender: lender,
      actor: kOwner,
    );
    await _pump();
    expect(r.lender, isEmpty);
  });

  test('the lender reminder setting off → none', () async {
    final r = await _rig();
    await UserSettingsRepository(firestore: r.db).setNotificationPrefs(
      kOwnerUid,
      const NotificationPrefs(lenderReminderEnabled: false),
    );
    await _pump();
    expect(r.lender, isEmpty);
  });

  test('past the digest time, today’s lender slot is not scheduled', () async {
    final r = await _rig(clock: FixedClock.ist(2026, 12, 1, 9));
    expect(r.lender, isEmpty);
  });

  test('collectors never schedule lender reminders (and attach no lender '
      'listener)', () async {
    final r = await _rig(role: Role.collector);
    expect(r.gateway.replaceCalls, greaterThan(0));
    expect(r.lender, isEmpty);
    expect(r.container.read(vaultReadableProvider), isFalse);
    expect(r.container.read(lenderStatesProvider).value, isEmpty);
  });

  test('an owner without a Vault schedules none', () async {
    final r = await _rig(vault: false);
    expect(r.gateway.replaceCalls, greaterThan(0));
    expect(r.lender, isEmpty);
  });

  group('lender deep link', () {
    test('payload maps to /vault/lenders/:id/interest', () {
      const p = PlannedNotification(
        id: lenderInterestIdBase,
        kind: NotificationKind.lenderInterest,
        date: _dec1,
        time: DigestTime.fallback,
        title: 't',
        body: 'b',
        lenderId: 'l 1',
      );
      expect(notificationPayload(p), '/vault/lenders/l%201/interest');
    });

    test('isNotificationTarget accepts only the Record interest route', () {
      expect(
        AppRoutes.isNotificationTarget(AppRoutes.vaultLenderInterest('l-1')),
        isTrue,
      );
      expect(
        AppRoutes.isNotificationTarget(
          AppRoutes.withCompany(AppRoutes.vaultLenderInterest('l-1'), 'V1'),
        ),
        isTrue,
      );
      for (final bad in <String>[
        '/vault/lenders/l-1',
        '/vault/lenders//interest',
        '/vault/lenders/l-1/interest?x=1',
        '/vault/accounts/l-1/interest',
        '/vault/lenders/l-1/repay',
        '/vault/settings',
      ]) {
        expect(AppRoutes.isNotificationTarget(bad), isFalse, reason: bad);
      }
    });
  });
}
