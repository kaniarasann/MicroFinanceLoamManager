import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/vault/data/vault_repository.dart';

import 'vault_test_support.dart';

const List<String> _stampKeys = <String>[
  'activityId',
  'recordedBy',
  'recordedByName',
  'recordedAt',
  'clientRecordedAt',
  'deviceId',
  'schemaVersion',
];

void main() {
  late VaultDb db;

  setUp(() => db = VaultDb());

  /// The batches written since [from]: exactly one, with exactly one
  /// activity doc; returns that batch and the activity's raw map.
  Future<(VaultBatch, Map<String, dynamic>)> oneAction(int from) async {
    final batches = db.batches.skip(from).toList();
    expect(batches, hasLength(1), reason: 'one WriteBatch per action');
    final b = batches.single;
    expect(b.activity, hasLength(1), reason: 'one activity per action');
    final path = b.activity.single.path;
    final a = (await db.doc(path).get()).data()!;
    expect(a['actorUid'], kOwnerUid);
    expect(a['actorRole'], 'owner');
    expect(a['categories'], <String>['money']);
    expect(a['recordedAt'], isA<Timestamp>());
    expect(a['deviceId'], 'dev-owner');
    return (b, <String, dynamic>{...a, 'id': path.split('/').last});
  }

  /// Every created Vault doc of [b] carries the full stamps and names the
  /// batch's activity.
  Future<void> expectStamped(VaultBatch b, String activityId) async {
    for (final o in b.ops) {
      if (o.kind != 'set' || o.path.contains('/activity/')) continue;
      final d = (await db.doc(o.path).get()).data()!;
      for (final k in _stampKeys) {
        expect(d, contains(k), reason: '${o.path} lacks $k');
      }
      expect(d['activityId'], activityId);
      expect(d['recordedBy'], kOwnerUid);
      expect(d['recordedByName'], 'Ravi');
      expect(d['recordedAt'], isA<Timestamp>());
      expect(d.containsKey('id'), isFalse);
      expect(d.values, isNot(contains(null)));
    }
  }

  Future<void> expectRefused(
    Future<Object?> Function() run,
    Matcher failure,
  ) async {
    final before = db.batches.length;
    await expectLater(run(), throwsA(failure));
    expect(db.batches.length, before, reason: 'nothing written');
  }

  Matcher validation(String messagePart) => isA<ValidationFailure>().having(
    (ValidationFailure f) => f.message,
    'message',
    contains(messagePart),
  );

  group('setUp', () {
    test('one batch: settings, company flags, Cash + banks, opening entries '
        'dated at the start, one vaultSetUp', () async {
      await seedVaultCompany(db);
      final r = await vaultRepo(db).setUp(
        company: vaultCompany(),
        startOn: kStart,
        cashOpening: rs(500000),
        banks: <VaultBankInput>[
          (name: ' HDFC Current ', last4: '4521', opening: rs(2000000)),
          (name: 'ICICI', last4: null, opening: rs(0)),
        ],
        actor: kOwner,
      );
      expect(r.id, 'main');
      expect(r.outcome, WriteOutcome.synced);
      final (b, a) = await oneAction(0);
      expect(a['type'], 'vaultSetUp');
      expect(a['subjectKind'], 'vault');
      expect(a['subjectId'], 'main');
      expect(a['amountPaise'], rs(2500000).paise);
      expect(a['meta'], <String, dynamic>{
        'startOn': '2026-04-01',
        'banks': 2,
        'defaultBankAccountId': 'id-1',
      });
      expect(b.paths, <String>[
        '/vaultSettings/main',
        '',
        '/vaultAccounts/cash',
        '/vaultAccounts/id-1',
        '/vaultAccounts/id-2',
        '/vaultEntries/id-3',
        '/vaultEntries/id-4',
        '/activity/id-0',
      ]);
      await expectStamped(b, 'id-0');
      final company = await db.raw('');
      expect(company!['vaultEnabled'], isTrue);
      expect(company['defaultBankAccountId'], 'id-1');
      final hdfc = (await db.raw('vaultAccounts/id-1'))!;
      expect(hdfc['name'], 'HDFC Current');
      expect(hdfc['nameLower'], 'hdfc current');
      expect(hdfc['kind'], 'bank');
      expect((await db.raw('vaultAccounts/id-2'))!.containsKey('last4'), false);
      final cash = (await db.raw('vaultAccounts/cash'))!;
      expect(cash['kind'], 'cash');
      expect(cash['name'], 'Cash');
      final entries = await db.rawAll('vaultEntries');
      expect(entries, hasLength(2), reason: 'no entry for a ₹0 opening');
      for (final e in entries) {
        expect(e['type'], 'openingCapital');
        expect(e['on'], '2026-04-01');
      }
      expect(
        <String, int>{
          for (final e in entries)
            e['accountId'] as String: e['amountPaise'] as int,
        },
        <String, int>{'cash': rs(500000).paise, 'id-1': rs(2000000).paise},
      );
      expect(await db.rawAll('vaultCategories'), isEmpty);
    });

    test('Cash only: no default bank is written', () async {
      await seedVaultCompany(db);
      await vaultRepo(db).setUp(
        company: vaultCompany(),
        startOn: kStart,
        cashOpening: rs(1000),
        actor: kOwner,
      );
      final upd = db.batches.single.ops.firstWhere(
        (VaultOp o) => o.kind == 'update',
      );
      expect(upd.data, <String, dynamic>{'vaultEnabled': true});
    });

    test('guards: collector, already set up, amounts, start date, names, '
        'bank cap', () async {
      await seedVaultCompany(db);
      final repo = vaultRepo(db);
      Future<LedgerWriteResult> run({
        Company? company,
        CivilDate startOn = kStart,
        int cash = 1000,
        List<VaultBankInput> banks = const <VaultBankInput>[],
        LedgerActor actor = kOwner,
      }) => repo.setUp(
        company: company ?? vaultCompany(),
        startOn: startOn,
        cashOpening: rs(cash),
        banks: banks,
        actor: actor,
      );
      await expectRefused(
        () => run(actor: kCollector),
        isA<PermissionDeniedFailure>(),
      );
      await expectRefused(
        () => run(company: vaultCompany(enabled: true)),
        validation('already set up'),
      );
      await expectRefused(() => run(cash: 0), validation('at least one'));
      await expectRefused(() => run(cash: -1), validation('below ₹0'));
      await expectRefused(
        () => run(startOn: kToday.addDays(1)),
        validation('future'),
      );
      await expectRefused(
        () => run(
          banks: <VaultBankInput>[(name: 'cash', last4: null, opening: rs(1))],
        ),
        validation('Name already used'),
      );
      await expectRefused(
        () => run(
          banks: <VaultBankInput>[(name: 'A', last4: '12', opening: rs(1))],
        ),
        validation('4 digits'),
      );
      await expectRefused(
        () => run(
          banks: <VaultBankInput>[
            for (var i = 0; i <= maxSetUpBanks; i++)
              (name: 'Bank $i', last4: null, opening: rs(1)),
          ],
        ),
        validation('at most $maxSetUpBanks'),
      );
    });

    test('offline: queued, and already in the local cache', () async {
      await seedVaultCompany(db);
      db.offline = true;
      final r = await vaultRepo(db).setUp(
        company: vaultCompany(),
        startOn: kStart,
        cashOpening: rs(1000),
        actor: kOwner,
      );
      expect(r.outcome, WriteOutcome.queued);
      final v = await readVault(db);
      expect(v.settings!.startOn, kStart);
      expect(v.company.vaultEnabled, isTrue);
      expect(v.accounts.single.id, cashAccountId);
      await oneAction(0);
    });
  });

  group('accounts', () {
    test('addAccount: a bank; the first one becomes the default', () async {
      await seedVaultCompany(db);
      await vaultRepo(db, uuid: SeqIds('s')).setUp(
        company: vaultCompany(),
        startOn: kStart,
        cashOpening: rs(1000),
        actor: kOwner,
      );
      var v = await readVault(db);
      var from = db.batches.length;
      final r = await vaultRepo(db).addAccount(
        vault: v,
        name: 'Axis Current',
        last4: '1234',
        actor: kOwner,
      );
      expect(r.id, 'id-1');
      var (b, a) = await oneAction(from);
      expect(a['type'], 'vaultAccountAdded');
      expect(a['subjectId'], 'id-1');
      expect(a['subjectLabel'], 'Axis Current ··1234');
      expect(a['meta'], <String, dynamic>{'kind': 'bank', 'madeDefault': true});
      await expectStamped(b, 'id-0');
      expect((await db.raw(''))!['defaultBankAccountId'], 'id-1');

      v = await readVault(db);
      from = db.batches.length;
      await vaultRepo(
        db,
        uuid: SeqIds('x'),
      ).addAccount(vault: v, name: 'SBI', actor: kOwner);
      (b, a) = await oneAction(from);
      expect(a['meta'], <String, dynamic>{'kind': 'bank'});
      expect(b.paths, <String>['/vaultAccounts/x-1', '/activity/x-0']);
      expect((await db.raw(''))!['defaultBankAccountId'], 'id-1');
    });

    test('addAccount guards: duplicate name (any case), before set-up, '
        'collector', () async {
      final v = await seedVault(db);
      final repo = vaultRepo(db);
      await expectRefused(
        () => repo.addAccount(vault: v, name: 'hdfc CURRENT', actor: kOwner),
        validation('Name already used'),
      );
      await expectRefused(
        () => repo.addAccount(vault: v, name: ' ', actor: kOwner),
        validation('Enter a name'),
      );
      await expectRefused(
        () => repo.addAccount(
          vault: VaultSnapshot(company: vaultCompany()),
          name: 'Axis',
          actor: kOwner,
        ),
        validation('Set up the Vault first'),
      );
      await expectRefused(
        () => repo.addAccount(vault: v, name: 'Axis', actor: kCollector),
        isA<PermissionDeniedFailure>(),
      );
    });

    test('editAccount: update() of the allow-listed keys + updatedAt / '
        'updatedBy only; recordedAt is untouched', () async {
      final v = await seedVault(db);
      final before = (await db.raw('vaultAccounts/$kHdfc'))!;
      final from = db.batches.length;
      final r = await vaultRepo(db).editAccount(
        vault: v,
        accountId: kHdfc,
        name: 'HDFC Savings',
        last4: '',
        actor: kOwner,
      );
      expect(r!.id, kHdfc);
      final (b, a) = await oneAction(from);
      expect(a['type'], 'vaultAccountEdited');
      expect(a['changes'], <Map<String, dynamic>>[
        <String, dynamic>{
          'field': 'Name',
          'before': 'HDFC Current',
          'after': 'HDFC Savings',
        },
        <String, dynamic>{'field': 'Last 4 digits', 'before': '4521'},
      ]);
      final upd = b.ops.firstWhere((VaultOp o) => o.kind == 'update');
      expect(upd.data!.keys.toSet(), <String>{
        'name',
        'nameLower',
        'last4',
        'updatedAt',
        'updatedBy',
      });
      expect(upd.data!['last4'], FieldValue.delete());
      expect(upd.data!['updatedAt'], FieldValue.serverTimestamp());
      expect(upd.data!['updatedBy'], kOwnerUid);
      final after = (await db.raw('vaultAccounts/$kHdfc'))!;
      expect(after['recordedAt'], before['recordedAt']);
      expect(after['activityId'], before['activityId']);
      expect(after.containsKey('last4'), isFalse);
      expect(after['nameLower'], 'hdfc savings');
    });

    test('editAccount: nothing changed writes nothing; Cash has no last 4; '
        'unknown account', () async {
      final v = await seedVault(db);
      final repo = vaultRepo(db);
      final from = db.batches.length;
      expect(
        await repo.editAccount(
          vault: v,
          accountId: kHdfc,
          name: 'HDFC Current ',
          last4: '4521',
          actor: kOwner,
        ),
        isNull,
      );
      expect(db.batches.length, from);
      await expectRefused(
        () => repo.editAccount(
          vault: v,
          accountId: cashAccountId,
          name: 'Cash',
          last4: '1234',
          actor: kOwner,
        ),
        validation('Cash has no account number'),
      );
      await expectRefused(
        () => repo.editAccount(
          vault: v,
          accountId: 'nope',
          name: 'X',
          actor: kOwner,
        ),
        isA<NotFoundFailure>(),
      );
      // Renaming Cash is allowed (Cash itself stays).
      await repo.editAccount(
        vault: v,
        accountId: cashAccountId,
        name: 'Cash box',
        actor: kOwner,
      );
      expect((await db.raw('vaultAccounts/cash'))!['name'], 'Cash box');
    });

    test('archiveAccount: ₹0 balance only; Cash never; the default moves in '
        'the same batch', () async {
      var v = await seedVault(db);
      final repo = vaultRepo(db, uuid: SeqIds('a'));
      await repo.addAccount(vault: v, name: 'ICICI', actor: kOwner);
      v = await readVault(db);
      final icici = v.accounts.firstWhere(
        (VaultAccount a) => a.name == 'ICICI',
      );
      await expectRefused(
        () => repo.archiveAccount(
          vault: v,
          accountId: kHdfc,
          balance: rs(1),
          newDefaultBankId: icici.id,
          actor: kOwner,
        ),
        validation('balance is ₹0'),
      );
      await expectRefused(
        () => repo.archiveAccount(
          vault: v,
          accountId: cashAccountId,
          balance: rs(0),
          actor: kOwner,
        ),
        validation('Cash cannot be archived'),
      );
      await expectRefused(
        () => repo.archiveAccount(
          vault: v,
          accountId: kHdfc,
          balance: rs(0),
          actor: kOwner,
        ),
        validation('another default bank'),
      );

      final from = db.batches.length;
      await repo.archiveAccount(
        vault: v,
        accountId: kHdfc,
        balance: rs(0),
        newDefaultBankId: icici.id,
        actor: kOwner,
      );
      final (b, a) = await oneAction(from);
      expect(a['type'], 'vaultAccountArchived');
      expect(a['meta'], <String, dynamic>{
        'wasDefault': true,
        'newDefaultBankAccountId': icici.id,
      });
      final ups = <String, Map<String, dynamic>?>{
        for (final o in b.ops)
          if (o.kind == 'update') o.path: o.data,
      };
      expect(ups['companies/$kVaultCid'], <String, dynamic>{
        'defaultBankAccountId': icici.id,
      });
      expect(
        ups['companies/$kVaultCid/vaultAccounts/$kHdfc']!.keys.toSet(),
        <String>{'archived', 'updatedAt', 'updatedBy'},
      );
      expect((await db.raw('vaultAccounts/$kHdfc'))!['archived'], isTrue);
      expect((await db.raw(''))!['defaultBankAccountId'], icici.id);

      v = await readVault(db);
      await expectRefused(
        () => repo.archiveAccount(
          vault: v,
          accountId: kHdfc,
          balance: rs(0),
          actor: kOwner,
        ),
        validation('already archived'),
      );
      // The last bank: the default moves to none.
      await repo.archiveAccount(
        vault: v,
        accountId: icici.id,
        balance: rs(0),
        actor: kOwner,
      );
      expect((await db.raw(''))!['defaultBankAccountId'], isNull);
    });

    test(
      'archiveAccount: a non-default bank leaves the company alone',
      () async {
        var v = await seedVault(db);
        final repo = vaultRepo(db, uuid: SeqIds('a'));
        await repo.addAccount(vault: v, name: 'ICICI', actor: kOwner);
        v = await readVault(db);
        final from = db.batches.length;
        await repo.archiveAccount(
          vault: v,
          accountId: 'a-1',
          balance: rs(0),
          newDefaultBankId: 'ignored',
          actor: kOwner,
        );
        final (b, a) = await oneAction(from);
        expect(b.paths, <String>['/vaultAccounts/a-1', '/activity/a-2']);
        expect(a.containsKey('changes'), isFalse);
      },
    );

    test('setDefaultBank: company field + one entry; guards', () async {
      var v = await seedVault(db);
      final repo = vaultRepo(db, uuid: SeqIds('d'));
      await repo.addAccount(vault: v, name: 'ICICI', actor: kOwner);
      v = await readVault(db);
      final from = db.batches.length;
      await repo.setDefaultBank(vault: v, accountId: 'd-1', actor: kOwner);
      final (b, a) = await oneAction(from);
      expect(a['type'], 'vaultDefaultBankChanged');
      expect(a['changes'], <Map<String, dynamic>>[
        <String, dynamic>{
          'field': 'Default bank',
          'before': 'HDFC Current ··4521',
          'after': 'ICICI',
        },
      ]);
      expect(b.paths, <String>['', '/activity/d-2']);
      expect((await db.raw(''))!['defaultBankAccountId'], 'd-1');

      v = await readVault(db);
      await expectRefused(
        () => repo.setDefaultBank(vault: v, accountId: 'd-1', actor: kOwner),
        validation('already the default'),
      );
      await expectRefused(
        () => repo.setDefaultBank(
          vault: v,
          accountId: cashAccountId,
          actor: kOwner,
        ),
        validation('not archived'),
      );
      await expectRefused(
        () =>
            repo.setDefaultBank(vault: v, accountId: kHdfc, actor: kCollector),
        isA<PermissionDeniedFailure>(),
      );
    });
  });

  group('entries', () {
    test('recordEntry: an expense with a preset category', () async {
      final v = await seedVault(db);
      final from = db.batches.length;
      final r = await vaultRepo(db).recordEntry(
        vault: v,
        type: VaultEntryType.expense,
        amount: rs(3000),
        on: const CivilDate(2026, 6, 16),
        accountId: cashAccountId,
        categoryId: 'fuel',
        note: ' Diesel ',
        actor: kOwner,
      );
      expect(r.id, 'id-1');
      final (b, a) = await oneAction(from);
      await expectStamped(b, 'id-0');
      expect(a['type'], 'vaultEntryRecorded');
      expect(a['subjectKind'], 'vault');
      expect(a['subjectLabel'], 'Cash');
      expect(a['amountPaise'], 300000);
      expect(a['meta'], <String, dynamic>{
        'entryType': 'expense',
        'entryId': 'id-1',
        'accountId': 'cash',
        'on': '2026-06-16',
        'categoryId': 'fuel',
        'category': 'Fuel',
      });
      final e = (await db.raw('vaultEntries/id-1'))!;
      expect(e['type'], 'expense');
      expect(e['note'], 'Diesel');
      expect(e['amountPaise'], 300000);
      expect(e.containsKey('lenderId'), isFalse);
    });

    test('recordEntry: a lender entry is on the lender', () async {
      final v = await seedVault(db);
      final lender = VaultLender(
        id: 'len-1',
        name: 'Ramesh Capital',
        nameLower: 'ramesh capital',
        interestType: LenderInterestType.monthlyOnOutstanding,
        dueDay: 1,
        rates: const <LenderRate>[LenderRate(from: kStart, rateBps: 150)],
        activityId: 'x',
        recordedBy: kOwnerUid,
        recordedByName: 'Ravi',
        clientRecordedAt: DateTime.utc(2026),
        deviceId: 'd',
      );
      final from = db.batches.length;
      await vaultRepo(db).recordEntry(
        vault: v,
        type: VaultEntryType.lenderInterestPaid,
        amount: rs(15000),
        on: const CivilDate(2026, 5, 1),
        accountId: kHdfc,
        lender: lender,
        categoryId: 'fuel',
        actor: kOwner,
      );
      final (_, a) = await oneAction(from);
      expect(a['subjectKind'], 'lender');
      expect(a['subjectId'], 'len-1');
      expect(a['subjectLabel'], 'Ramesh Capital');
      final e = (await db.raw('vaultEntries/id-1'))!;
      expect(e['lenderId'], 'len-1');
      expect(e.containsKey('categoryId'), isFalse, reason: 'expense only');

      await expectRefused(
        () => vaultRepo(db).recordEntry(
          vault: v,
          type: VaultEntryType.lenderPrincipalRepaid,
          amount: rs(10001),
          on: kToday,
          accountId: kHdfc,
          lender: lender,
          lenderOutstanding: rs(10000),
          actor: kOwner,
        ),
        validation('More than the ₹10,000 outstanding to Ramesh Capital'),
      );
      await expectRefused(
        () => vaultRepo(db).recordEntry(
          vault: v,
          type: VaultEntryType.lenderReceived,
          amount: rs(1),
          on: kToday,
          accountId: kHdfc,
          actor: kOwner,
        ),
        validation('Choose a lender'),
      );
    });

    test('recordEntry guards', () async {
      var v = await seedVault(db);
      final repo = vaultRepo(db);
      Future<LedgerWriteResult> run({
        VaultEntryType type = VaultEntryType.capitalAdded,
        int amount = 100,
        CivilDate on = kToday,
        String accountId = cashAccountId,
        String? categoryId,
        String? note,
        LedgerActor actor = kOwner,
      }) => repo.recordEntry(
        vault: v,
        type: type,
        amount: rs(amount),
        on: on,
        accountId: accountId,
        categoryId: categoryId,
        note: note,
        actor: actor,
      );
      await expectRefused(() => run(amount: 0), validation('above ₹0'));
      await expectRefused(
        () => run(on: kStart.addDays(-1)),
        validation('on or after the Vault start, 1 Apr 2026'),
      );
      await expectRefused(
        () => run(on: kToday.addDays(1)),
        validation('future'),
      );
      await expectRefused(
        () => run(accountId: 'nope'),
        validation('Choose an account'),
      );
      await expectRefused(
        () => run(type: VaultEntryType.transfer),
        validation('Choose an entry type'),
      );
      await expectRefused(
        () => run(type: VaultEntryType.openingCapital),
        validation('Choose an entry type'),
      );
      await expectRefused(
        () => run(type: VaultEntryType.expense),
        validation('Choose a category'),
      );
      await expectRefused(
        () => run(type: VaultEntryType.expense, categoryId: 'other'),
        validation('Add a note for "Other"'),
      );
      await expectRefused(() => run(note: 'x' * 201), validation('within 200'));
      await expectRefused(
        () => run(actor: kCollector),
        isA<PermissionDeniedFailure>(),
      );
      // An archived account is not offered.
      v = VaultSnapshot(
        company: v.company,
        settings: v.settings,
        accounts: <VaultAccount>[
          for (final a in v.accounts)
            a.id == kHdfc ? a.copyWith(archived: true) : a,
        ],
      );
      await expectRefused(
        () => run(accountId: kHdfc),
        validation('Choose an account'),
      );
    });

    test('recordEntry: a custom category', () async {
      var v = await seedVault(db);
      final repo = vaultRepo(db, uuid: SeqIds('c'));
      await repo.addCategory(vault: v, name: 'Diesel', actor: kOwner);
      v = await readVault(db);
      final from = db.batches.length;
      await repo.recordEntry(
        vault: v,
        type: VaultEntryType.expense,
        amount: rs(1200),
        on: kToday,
        accountId: cashAccountId,
        categoryId: 'c-1',
        actor: kOwner,
      );
      final (_, a) = await oneAction(from);
      expect((a['meta'] as Map<String, dynamic>)['category'], 'Diesel');
    });

    test('recordTransfer: one entry naming both accounts', () async {
      final v = await seedVault(db);
      final from = db.batches.length;
      await vaultRepo(db).recordTransfer(
        vault: v,
        amount: rs(200000),
        on: kToday,
        fromAccountId: cashAccountId,
        toAccountId: kHdfc,
        actor: kOwner,
      );
      final (b, a) = await oneAction(from);
      await expectStamped(b, 'id-0');
      expect(a['type'], 'vaultTransferRecorded');
      expect(a['subjectLabel'], 'Cash → HDFC Current ··4521');
      final e = (await db.raw('vaultEntries/id-1'))!;
      expect(e['type'], 'transfer');
      expect(e['accountId'], 'cash');
      expect(e['toAccountId'], kHdfc);

      await expectRefused(
        () => vaultRepo(db).recordTransfer(
          vault: v,
          amount: rs(1),
          on: kToday,
          fromAccountId: kHdfc,
          toAccountId: kHdfc,
          actor: kOwner,
        ),
        validation('different account'),
      );
      await expectRefused(
        () => vaultRepo(db).recordTransfer(
          vault: v,
          amount: rs(0),
          on: kToday,
          fromAccountId: 'x',
          toAccountId: 'y',
          actor: kOwner,
        ),
        validation('above ₹0'),
      );
    });

    test('reverseEntry: rev-<id>, the original amount and accounts, a '
        'reason; at most once; never a reversal', () async {
      var v = await seedVault(db);
      final repo = vaultRepo(db, uuid: SeqIds('r'));
      await repo.recordTransfer(
        vault: v,
        amount: rs(200000),
        on: const CivilDate(2026, 6, 16),
        fromAccountId: cashAccountId,
        toAccountId: kHdfc,
        actor: kOwner,
      );
      v = await readVault(db);
      final original = v.entries.firstWhere(
        (VaultEntry e) => e.type == VaultEntryType.transfer,
      );
      await expectRefused(
        () => repo.reverseEntry(
          vault: v,
          original: original,
          on: kToday,
          reason: '  ',
          actor: kOwner,
        ),
        validation('Add a reason'),
      );
      final from = db.batches.length;
      final r = await repo.reverseEntry(
        vault: v,
        original: original,
        on: const CivilDate(2026, 6, 20),
        reason: ' Entered twice ',
        actor: kOwner,
      );
      expect(r.id, 'rev-${original.id}');
      final (b, a) = await oneAction(from);
      await expectStamped(b, a['id'] as String);
      expect(a['type'], 'vaultEntryReversed');
      expect(a['reason'], 'Entered twice');
      expect(a['amountPaise'], rs(200000).paise);
      final rev = (await db.raw('vaultEntries/rev-${original.id}'))!;
      expect(rev['type'], 'reversal');
      expect(rev['reversesEntryId'], original.id);
      expect(rev['amountPaise'], rs(200000).paise);
      expect(rev['accountId'], 'cash');
      expect(rev['toAccountId'], kHdfc);
      expect(rev['on'], '2026-06-20');
      expect(rev['reason'], 'Entered twice');

      v = await readVault(db);
      await expectRefused(
        () => repo.reverseEntry(
          vault: v,
          original: original,
          on: kToday,
          reason: 'Again',
          actor: kOwner,
        ),
        validation('Already reversed'),
      );
      final reversal = v.entries.firstWhere((VaultEntry e) => e.isReversal);
      await expectRefused(
        () => repo.reverseEntry(
          vault: v,
          original: reversal,
          on: kToday,
          reason: 'Again',
          actor: kOwner,
        ),
        validation('A reversal cannot be reversed'),
      );
    });

    test('correctOpening: reversal + new opening, both at the start, ONE '
        'vaultEntryRecorded', () async {
      var v = await seedVault(db);
      final original = v.entries.firstWhere(
        (VaultEntry e) => e.accountId == cashAccountId,
      );
      final from = db.batches.length;
      final r = await vaultRepo(db).correctOpening(
        vault: v,
        original: original,
        newAmount: rs(450000),
        reason: 'Counted wrong',
        actor: kOwner,
      );
      expect(r.id, 'id-1');
      final (b, a) = await oneAction(from);
      await expectStamped(b, 'id-0');
      expect(b.paths, <String>[
        '/vaultEntries/rev-${original.id}',
        '/vaultEntries/id-1',
        '/activity/id-0',
      ]);
      expect(a['type'], 'vaultEntryRecorded');
      expect(a['amountPaise'], rs(450000).paise);
      expect(a['reason'], 'Counted wrong');
      expect((a['meta'] as Map<String, dynamic>)['corrected'], isTrue);
      expect(
        (a['meta'] as Map<String, dynamic>)['previousPaise'],
        rs(500000).paise,
      );
      final rev = (await db.raw('vaultEntries/rev-${original.id}'))!;
      expect(rev['on'], '2026-04-01');
      expect(rev['amountPaise'], rs(500000).paise);
      final next = (await db.raw('vaultEntries/id-1'))!;
      expect(next['type'], 'openingCapital');
      expect(next['on'], '2026-04-01');
      expect(next['accountId'], 'cash');

      v = await readVault(db);
      final cash = balancesAsOf(
        vaultFlows(
          settings: v.settings!,
          accounts: v.accounts,
          entries: v.entries,
          loanTxs: const <LedgerTransaction>[],
          contractsById: const <String, Contract>{},
          defaultBankId: v.defaultBankId,
        ),
        <String>{for (final a in v.accounts) a.id},
        kToday,
      );
      expect(cash.byAccount[cashAccountId], rs(450000));

      await expectRefused(
        () => vaultRepo(db).correctOpening(
          vault: v,
          original: original,
          newAmount: rs(1),
          reason: 'x',
          actor: kOwner,
        ),
        validation('Already reversed'),
      );
      final hdfcOpening = v.entries.firstWhere(
        (VaultEntry e) => e.accountId == kHdfc,
      );
      await expectRefused(
        () => vaultRepo(db).correctOpening(
          vault: v,
          original: hdfcOpening,
          newAmount: hdfcOpening.amount,
          reason: 'x',
          actor: kOwner,
        ),
        validation('different amount'),
      );
      await expectRefused(
        () => vaultRepo(db).correctOpening(
          vault: v,
          original: hdfcOpening,
          newAmount: rs(0),
          reason: 'x',
          actor: kOwner,
        ),
        validation('reverse the entry'),
      );
      final notOpening = v.entries.firstWhere((VaultEntry e) => e.isReversal);
      await expectRefused(
        () => vaultRepo(db).correctOpening(
          vault: v,
          original: notOpening,
          newAmount: rs(1),
          reason: 'x',
          actor: kOwner,
        ),
        validation('Only an opening capital entry'),
      );
    });

    test('offline: an entry is queued and its activity rides the same '
        'batch', () async {
      final v = await seedVault(db);
      db.offline = true;
      final from = db.batches.length;
      final r = await vaultRepo(db).recordEntry(
        vault: v,
        type: VaultEntryType.withdrawal,
        amount: rs(20000),
        on: kToday,
        accountId: cashAccountId,
        actor: kOwner,
      );
      expect(r.outcome, WriteOutcome.queued);
      await oneAction(from);
      expect(await db.raw('vaultEntries/${r.id}'), isNotNull);
    });
  });

  group('categories and settings', () {
    test('addCategory: a custom category; preset and duplicate names are '
        'refused', () async {
      var v = await seedVault(db);
      final repo = vaultRepo(db);
      final from = db.batches.length;
      await repo.addCategory(vault: v, name: ' Diesel ', actor: kOwner);
      final (b, a) = await oneAction(from);
      await expectStamped(b, 'id-0');
      expect(a['type'], 'vaultCategoryAdded');
      expect(a['subjectLabel'], 'Diesel');
      expect((await db.raw('vaultCategories/id-1'))!['nameLower'], 'diesel');
      v = await readVault(db);
      await expectRefused(
        () => repo.addCategory(vault: v, name: 'DIESEL', actor: kOwner),
        validation('Name already used'),
      );
      await expectRefused(
        () =>
            repo.addCategory(vault: v, name: 'phone & internet', actor: kOwner),
        validation('Name already used'),
      );
      await expectRefused(
        () => repo.addCategory(vault: v, name: 'x' * 31, actor: kOwner),
        validation('within 30'),
      );
    });

    test('changeStartDate: re-writes settings with a new activityId and '
        'stamps, one vaultStartChanged', () async {
      final v = await seedVault(db);
      final before = (await db.raw('vaultSettings/main'))!;
      final from = db.batches.length;
      await vaultRepo(db).changeStartDate(
        vault: v,
        newStart: const CivilDate(2026, 9, 15),
        actor: kOwner,
      );
      final (b, a) = await oneAction(from);
      await expectStamped(b, 'id-0');
      expect(a['type'], 'vaultStartChanged');
      expect(a['changes'], <Map<String, dynamic>>[
        <String, dynamic>{
          'field': 'Start date',
          'before': '1 Apr 2026',
          'after': '15 Sep 2026',
        },
      ]);
      final after = (await db.raw('vaultSettings/main'))!;
      expect(after['startOn'], '2026-09-15');
      expect(after['activityId'], isNot(before['activityId']));
      expect(after.keys.toSet(), before.keys.toSet());
    });

    test('changeStartDate: refused while an entry is dated before the new '
        'start; allowed once it is reversed', () async {
      var v = await seedVault(db);
      final repo = vaultRepo(db, uuid: SeqIds('s'));
      await repo.recordEntry(
        vault: v,
        type: VaultEntryType.capitalAdded,
        amount: rs(10000),
        on: const CivilDate(2026, 6, 1),
        accountId: cashAccountId,
        actor: kOwner,
      );
      v = await readVault(db);
      await expectRefused(
        () => repo.changeStartDate(
          vault: v,
          newStart: const CivilDate(2026, 9, 15),
          actor: kOwner,
        ),
        validation(
          'Entries exist before 15 Sep 2026: reverse them first. The '
          'earliest is Capital added on 1 Jun 2026.',
        ),
      );
      await expectRefused(
        () => repo.changeStartDate(vault: v, newStart: kStart, actor: kOwner),
        validation('different date'),
      );
      await expectRefused(
        () => repo.changeStartDate(
          vault: v,
          newStart: kToday.addDays(1),
          actor: kOwner,
        ),
        validation('future'),
      );
      final added = v.entries.firstWhere(
        (VaultEntry e) => e.type == VaultEntryType.capitalAdded,
      );
      await repo.reverseEntry(
        vault: v,
        original: added,
        on: kToday,
        reason: 'Wrong',
        actor: kOwner,
      );
      v = await readVault(db);
      await repo.changeStartDate(
        vault: v,
        newStart: const CivilDate(2026, 9, 15),
        actor: kOwner,
      );
      expect((await db.raw('vaultSettings/main'))!['startOn'], '2026-09-15');
    });
  });

  group('reads', () {
    test('watchers stream the cached docs', () async {
      await seedVault(db);
      final repo = vaultRepo(db);
      expect((await repo.watchSettings(kVaultCid).first)!.startOn, kStart);
      expect(await repo.watchAccounts(kVaultCid).first, hasLength(2));
      expect(await repo.watchEntries(kVaultCid).first, hasLength(2));
      expect(await repo.watchCategories(kVaultCid).first, isEmpty);
      expect(await repo.watchSettings('other').first, isNull);
    });
  });
}
