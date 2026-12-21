import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'vault_fixtures.dart';

Map<String, dynamic> _withId(Map<String, dynamic> json, String id) =>
    <String, dynamic>{...json, 'id': id};

void main() {
  const on = CivilDate(2026, 4, 1);

  group('Vault model JSON', () {
    test('enums serialise as their lowerCamel Dart names', () {
      final e = entry(
        VaultEntryType.lenderPrincipalRepaid,
        const Money.fromRupees(100),
        on,
        lenderId: 'l1',
      );
      expect(e.toJson()['type'], 'lenderPrincipalRepaid');
      expect(vaultAccount('cash').toJson()['kind'], 'cash');
      expect(vaultAccount(hdfc).toJson()['kind'], 'bank');
      for (final t in VaultEntryType.values) {
        final json = entry(t, const Money.fromRupees(1), on).toJson();
        expect(json['type'], t.name);
        expect(VaultEntry.fromJson(_withId(json, 'x')).type, t);
      }
      for (final t in LenderInterestType.values) {
        final l = _lender(t);
        expect(l.toJson()['interestType'], t.name);
      }
    });

    test('VaultSettings round-trips and defaults its id to main', () {
      final s = vaultSettings(on);
      final json = s.toJson();
      expect(json.containsKey('id'), isFalse);
      expect(json['startOn'], '2026-04-01');
      expect(json.containsKey('recordedAt'), isFalse);
      expect(VaultSettings.fromJson(json), s);
      expect(s.id, 'main');
    });

    test('VaultAccount round-trips; isCash; optional keys omitted', () {
      final a = vaultAccount(hdfc).copyWith(last4: '1234');
      final json = a.toJson();
      expect(json['last4'], '1234');
      expect(json['archived'], false);
      expect(json.containsKey('updatedAt'), isFalse);
      expect(VaultAccount.fromJson(_withId(json, hdfc)), a);
      expect(a.isCash, isFalse);
      expect(vaultAccount('cash').isCash, isTrue);
    });

    test(
      'VaultEntry round-trips, omits unset keys, and stores amountPaise',
      () {
        final e = entry(
          VaultEntryType.transfer,
          const Money.fromRupees(200000),
          on,
          id: 't1',
          toAccountId: hdfc,
        );
        final json = e.toJson();
        expect(json['amountPaise'], 20000000);
        expect(json['on'], '2026-04-01');
        expect(json['toAccountId'], hdfc);
        for (final k in <String>[
          'lenderId',
          'categoryId',
          'note',
          'reversesEntryId',
          'reason',
          'recordedAt',
        ]) {
          expect(json.containsKey(k), isFalse, reason: k);
        }
        expect(VaultEntry.fromJson(_withId(json, 't1')), e);
      },
    );

    test('VaultEntry helpers', () {
      final e = entry(VaultEntryType.expense, const Money.fromRupees(3000), on);
      expect(e.isReversal, isFalse);
      expect(e.effectiveRecordedAt, vt0);
      final synced = e.copyWith(recordedAt: DateTime.utc(2026, 4, 2));
      expect(synced.effectiveRecordedAt, DateTime.utc(2026, 4, 2));
      final r = reversalOf(e, on);
      expect(r.isReversal, isTrue);
      expect(r.id, 'rev-${e.id}');
      expect(reversalIdFor('abc'), 'rev-abc');
      expect(
        VaultEntryType.values.where((VaultEntryType t) => t.isLender),
        <VaultEntryType>[
          VaultEntryType.lenderReceived,
          VaultEntryType.lenderPrincipalRepaid,
          VaultEntryType.lenderInterestPaid,
        ],
      );
    });

    test('VaultLender round-trips with its rate schedule', () {
      final l = _lender(LenderInterestType.flatOnOriginal).copyWith(
        phoneE164: '+919845012890',
        openingPrincipal: const Money.fromRupees(100000),
        openingOriginal: const Money.fromRupees(150000),
      );
      final json = l.toJson();
      expect(json['rates'], <Map<String, dynamic>>[
        <String, dynamic>{'from': '2026-04-01', 'rateBps': 150},
      ]);
      expect(json['openingPrincipalPaise'], 10000000);
      expect(json['openingOriginalPaise'], 15000000);
      expect(VaultLender.fromJson(_withId(json, 'l1')), l);
      final bare = <String, dynamic>{...json}
        ..remove('openingPrincipalPaise')
        ..remove('openingOriginalPaise');
      final parsed = VaultLender.fromJson(_withId(bare, 'l1'));
      expect(parsed.openingPrincipal, Money.zero);
      expect(parsed.openingOriginal, Money.zero);
      expect(
        LenderRate.fromJson(<String, dynamic>{
          'from': '2026-05-01',
          'rateBps': 200,
        }),
        const LenderRate(from: CivilDate(2026, 5, 1), rateBps: 200),
      );
    });

    test('every optional field round-trips', () {
      final at = DateTime.utc(2026, 4, 2);
      final s = vaultSettings(on).copyWith(recordedAt: at);
      expect(VaultSettings.fromJson(s.toJson()), s);
      final a = vaultAccount(hdfc).copyWith(
        recordedAt: at,
        updatedAt: at,
        updatedBy: 'uid-owner',
        last4: '0042',
        archived: true,
      );
      expect(VaultAccount.fromJson(_withId(a.toJson(), hdfc)), a);
      final e = entry(
        VaultEntryType.reversal,
        const Money.fromRupees(5),
        on,
        id: 'rev-x',
        toAccountId: hdfc,
        lenderId: 'l1',
        categoryId: 'fuel',
        note: 'n',
        reversesEntryId: 'x',
        reason: 'r',
      ).copyWith(recordedAt: at);
      expect(VaultEntry.fromJson(_withId(e.toJson(), 'rev-x')), e);
      final l = _lender(
        LenderInterestType.monthlyOnOutstanding,
      ).copyWith(recordedAt: at, updatedAt: at, updatedBy: 'uid-owner');
      expect(VaultLender.fromJson(_withId(l.toJson(), 'l1')), l);
      final c = VaultCategory(
        id: 'cat1',
        name: 'Courier',
        nameLower: 'courier',
        activityId: 'a1',
        recordedBy: 'uid-owner',
        recordedByName: 'Kani',
        recordedAt: at,
        clientRecordedAt: vt0,
        deviceId: 'dev',
      );
      expect(VaultCategory.fromJson(_withId(c.toJson(), 'cat1')), c);
    });

    test('VaultCategory round-trips', () {
      final c = VaultCategory(
        id: 'cat1',
        name: 'Courier',
        nameLower: 'courier',
        activityId: 'a1',
        recordedBy: 'uid-owner',
        recordedByName: 'Kani',
        clientRecordedAt: vt0,
        deviceId: 'dev',
      );
      final json = c.toJson();
      expect(json.containsKey('id'), isFalse);
      expect(VaultCategory.fromJson(_withId(json, 'cat1')), c);
    });
  });

  group('LedgerTransaction.accountId (E-2)', () {
    LedgerTransaction tx0({String? accountId}) => LedgerTransaction(
      id: 'tx1',
      contractId: 'c1',
      borrowerId: 'b1',
      borrowerName: 'Anita',
      loanNo: 4,
      type: TxType.payment,
      amount: const Money.fromRupees(11000),
      paidOn: const CivilDate(2026, 5, 1),
      mode: PaymentMode.cash,
      accountId: accountId,
      recordedBy: 'uid',
      recordedByName: 'Suresh',
      clientRecordedAt: DateTime.utc(2026, 5, 1),
      deviceId: 'dev',
    );

    test('a tx without an account serialises exactly as before', () {
      expect(tx0().toJson(), <String, dynamic>{
        'contractId': 'c1',
        'borrowerId': 'b1',
        'borrowerName': 'Anita',
        'loanNo': 4,
        'contractActive': true,
        'type': 'payment',
        'amountPaise': 1100000,
        'paidOn': '2026-05-01',
        'mode': 'cash',
        'reference': null,
        'note': null,
        'reversesTxId': null,
        'relatedContractId': null,
        'rescheduleInfo': null,
        'origin': 'live',
        'openingBalance': false,
        'recordedBy': 'uid',
        'recordedByName': 'Suresh',
        'recordedAt': null,
        'clientRecordedAt': '2026-05-01T00:00:00.000Z',
        'deviceId': 'dev',
        'schemaVersion': 1,
      });
    });

    test('a stamped tx carries accountId and round-trips', () {
      final t = tx0(accountId: hdfc);
      final json = t.toJson();
      expect(json['accountId'], hdfc);
      expect(LedgerTransaction.fromJson(_withId(json, 'tx1')), t);
      expect(
        LedgerTransaction.fromJson(_withId(tx0().toJson(), 'tx1')).accountId,
        isNull,
      );
    });
  });

  group('Company Vault fields', () {
    final base = <String, dynamic>{
      'id': 'co1',
      'name': 'Sri Lakshmi Finance',
      'nameLower': 'sri lakshmi finance',
      'ownerUids': <String>['u1'],
      'createdBy': 'u1',
      'createdAt': '2026-01-01T00:00:00.000Z',
    };

    test('absent fields read as no Vault', () {
      final c = Company.fromJson(base);
      expect(c.vaultEnabled, isFalse);
      expect(c.defaultBankAccountId, isNull);
    });

    test('read from the doc but never written by toJson', () {
      final c = Company.fromJson(<String, dynamic>{
        ...base,
        'vaultEnabled': true,
        'defaultBankAccountId': hdfc,
      });
      expect(c.vaultEnabled, isTrue);
      expect(c.defaultBankAccountId, hdfc);
      final json = c.toJson();
      expect(json.containsKey('vaultEnabled'), isFalse);
      expect(json.containsKey('defaultBankAccountId'), isFalse);
    });
  });
}

VaultLender _lender(LenderInterestType type) => VaultLender(
  id: 'l1',
  name: 'Ramesh Capital',
  nameLower: 'ramesh capital',
  interestType: type,
  dueDay: 1,
  rates: <LenderRate>[
    const LenderRate(from: CivilDate(2026, 4, 1), rateBps: 150),
  ],
  activityId: 'a-l1',
  recordedBy: 'uid-owner',
  recordedByName: 'Kani',
  clientRecordedAt: vt0,
  deviceId: 'dev',
);
