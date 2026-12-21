import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/vault/data/vault_repository.dart';

import 'vault_test_support.dart';

// LenderRepository (Task 11): one batch + exactly one activity per action,
// the rules' shapes (create keys, update allow-list, append-only rates).

const List<String> _createKeys = <String>[
  'name',
  'nameLower',
  'phoneE164',
  'interestType',
  'dueDay',
  'rates',
  'openingPrincipalPaise',
  'openingOriginalPaise',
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
  late VaultSnapshot vault;

  setUp(() async {
    db = VaultDb();
    vault = await seedVault(db);
  });

  Matcher validation(String part) => isA<ValidationFailure>().having(
    (ValidationFailure f) => f.message,
    'message',
    contains(part),
  );

  Future<Map<String, dynamic>> lastActivity() async {
    final b = db.batches.last;
    expect(b.activity, hasLength(1), reason: 'one activity per action');
    return (await db.doc(b.activity.single.path).get()).data()!;
  }

  Future<VaultLender> addRamesh({String? phone = '+919845012890'}) async {
    final r = await lenderRepo(db, uuid: SeqIds('l')).addLender(
      vault: vault,
      name: '  Ramesh Capital ',
      phoneE164: phone,
      interestType: LenderInterestType.monthlyOnOutstanding,
      dueDay: 20,
      rateBps: 150,
      actor: kOwner,
    );
    expect(r.id, 'l-1');
    return (await readLenders(db)).single;
  }

  group('addLender', () {
    test(
      'one batch: the lender + one lenderAdded activity, rules keys',
      () async {
        final before = db.batches.length;
        final l = await addRamesh();
        expect(db.batches, hasLength(before + 1));
        final b = db.batches.last;
        expect(b.paths, <String>['/vaultLenders/l-1', '/activity/l-0']);
        final raw = (await db.raw('vaultLenders/l-1'))!;
        expect(
          _createKeys.toSet().containsAll(raw.keys),
          isTrue,
          reason: '$raw',
        );
        expect(raw['name'], 'Ramesh Capital');
        expect(raw['nameLower'], 'ramesh capital');
        expect(raw['phoneE164'], '+919845012890');
        expect(raw['interestType'], 'monthlyOnOutstanding');
        expect(raw['dueDay'], 20);
        expect(raw['rates'], <Map<String, Object>>[
          <String, Object>{'from': '2026-04-01', 'rateBps': 150},
        ]);
        expect(raw['openingPrincipalPaise'], 0);
        expect(raw['openingOriginalPaise'], 0);
        expect(raw['activityId'], 'l-0');
        expect(raw['recordedBy'], kOwnerUid);
        expect(raw['recordedAt'], isA<Timestamp>());
        expect(l.rates.single.from, kStart, reason: 'from the Vault start');
        final a = await lastActivity();
        expect(a['type'], 'lenderAdded');
        expect(a['subjectKind'], 'lender');
        expect(a['subjectId'], 'l-1');
      },
    );

    test('no phone: the field is omitted; flat keeps the original', () async {
      await lenderRepo(db, uuid: SeqIds('k')).addLender(
        vault: vault,
        name: 'Kumar Finance',
        interestType: LenderInterestType.flatOnOriginal,
        dueDay: 10,
        rateBps: 200,
        openingPrincipal: rs(300000),
        openingOriginal: rs(500000),
        actor: kOwner,
      );
      final raw = (await db.raw('vaultLenders/k-1'))!;
      expect(raw.containsKey('phoneE164'), isFalse);
      expect(raw['openingPrincipalPaise'], rs(300000).paise);
      expect(raw['openingOriginalPaise'], rs(500000).paise);
      final a = await lastActivity();
      expect(a['amountPaise'], rs(300000).paise);
    });

    test('a monthly lender stores no original amount', () async {
      await lenderRepo(db, uuid: SeqIds('m')).addLender(
        vault: vault,
        name: 'Murugan',
        interestType: LenderInterestType.monthlyOnOutstanding,
        dueDay: 1,
        rateBps: 100,
        openingPrincipal: rs(200000),
        openingOriginal: rs(900000),
        actor: kOwner,
      );
      expect((await db.raw('vaultLenders/m-1'))!['openingOriginalPaise'], 0);
    });

    test('guards write nothing', () async {
      final before = db.batches.length;
      Future<void> refused(Future<Object?> Function() f, Matcher m) =>
          expectLater(f(), throwsA(m));
      final repo = lenderRepo(db);
      await refused(
        () => repo.addLender(
          vault: vault,
          name: 'X',
          interestType: LenderInterestType.monthlyOnOutstanding,
          dueDay: 1,
          rateBps: 150,
          actor: kCollector,
        ),
        isA<PermissionDeniedFailure>(),
      );
      await refused(
        () => repo.addLender(
          vault: vault,
          name: 'X',
          interestType: LenderInterestType.monthlyOnOutstanding,
          dueDay: 1,
          rateBps: 1001,
          actor: kOwner,
        ),
        validation('up to 10%'),
      );
      await refused(
        () => repo.addLender(
          vault: VaultSnapshot(company: vaultCompany()),
          name: 'X',
          interestType: LenderInterestType.monthlyOnOutstanding,
          dueDay: 1,
          rateBps: 150,
          actor: kOwner,
        ),
        validation('Set up the Vault first'),
      );
      expect(db.batches, hasLength(before));
    });
  });

  group('editLender', () {
    test('a rate change appends a step from the next period start', () async {
      final l = await addRamesh();
      final before = db.batches.length;
      final r = await lenderRepo(db, uuid: SeqIds('e')).editLender(
        vault: vault,
        lender: l,
        name: 'Ramesh Capital',
        phoneE164: l.phoneE164,
        rateBps: 175,
        actor: kOwner,
      );
      expect(r, isNotNull);
      expect(db.batches, hasLength(before + 1));
      final b = db.batches.last;
      final update = b.ops.firstWhere((VaultOp o) => o.kind == 'update');
      expect(update.data!.keys.toSet(), <String>{
        'name',
        'nameLower',
        'rates',
        'updatedAt',
        'updatedBy',
      });
      final after = (await readLenders(db)).single;
      // Today 17 Dec 2026, due day 20: the next period starts 20 Dec.
      expect(
        after.rates.map((LenderRate x) => (x.from, x.rateBps)),
        <(CivilDate, int)>[(kStart, 150), (const CivilDate(2026, 12, 20), 175)],
      );
      final a = await lastActivity();
      expect(a['type'], 'lenderEdited');
      expect(a['meta']['rateFrom'], '2026-12-20');
    });

    test('removing the phone deletes the field; rename only', () async {
      final l = await addRamesh();
      await lenderRepo(db, uuid: SeqIds('e')).editLender(
        vault: vault,
        lender: l,
        name: 'Ramesh Capital Co',
        rateBps: 150,
        actor: kOwner,
      );
      final raw = (await db.raw('vaultLenders/l-1'))!;
      expect(raw.containsKey('phoneE164'), isFalse);
      expect(raw['name'], 'Ramesh Capital Co');
      expect(raw['rates'], hasLength(1));
      final update = db.batches.last.ops.firstWhere(
        (VaultOp o) => o.kind == 'update',
      );
      expect(update.data!.containsKey('rates'), isFalse);
    });

    test('nothing changed: null, nothing written', () async {
      final l = await addRamesh();
      final before = db.batches.length;
      final r = await lenderRepo(db).editLender(
        vault: vault,
        lender: l,
        name: 'Ramesh Capital',
        phoneE164: l.phoneE164,
        rateBps: 150,
        actor: kOwner,
      );
      expect(r, isNull);
      expect(db.batches, hasLength(before));
    });

    test('a second change before the saved step starts is refused', () async {
      final l = await addRamesh();
      await lenderRepo(db, uuid: SeqIds('e')).editLender(
        vault: vault,
        lender: l,
        name: l.name,
        phoneE164: l.phoneE164,
        rateBps: 175,
        actor: kOwner,
      );
      final saved = (await readLenders(db)).single;
      final before = db.batches.length;
      await expectLater(
        lenderRepo(db).editLender(
          vault: vault,
          lender: saved,
          name: saved.name,
          phoneE164: saved.phoneE164,
          rateBps: 200,
          actor: kOwner,
        ),
        throwsA(validation('20 Dec 2026 is already saved')),
      );
      expect(db.batches, hasLength(before));
    });

    test('collectors are refused', () async {
      final l = await addRamesh();
      await expectLater(
        lenderRepo(db).editLender(
          vault: vault,
          lender: l,
          name: 'Other',
          rateBps: 150,
          actor: kCollector,
        ),
        throwsA(isA<PermissionDeniedFailure>()),
      );
    });
  });

  test('watchLenders emits the saved lenders', () async {
    await addRamesh();
    final first = await lenderRepo(db).watchLenders(kVaultCid).first;
    expect(first.single.name, 'Ramesh Capital');
    expect(first.single.id, 'l-1');
  });
}
