import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/activity_writer.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/vault/data/vault_repository.dart';

import '../../features/vault/vault_test_support.dart';

/// Vault run, Tasks 4–5: runs every Vault action through the real
/// [VaultRepository] (so the real `ModelCodecs`, `ActivityBuilder` and
/// `ActivityWriter` output) and writes each committed batch, as exact maps,
/// to `firebase/test/fixtures/vault_maps.json`.
/// `firebase/test/vault_fixture.test.js` replays them, step by step, against
/// `firestore.rules` in the emulator, so the writers and the rules stay in
/// sync.
///
/// Lenders have no repository yet (Task 11): their create / edit batches
/// are built here from the real `VaultLender` codec and the real
/// `lenderAdded` / `lenderEdited` builders, in the shape the rules expect
/// (an edit is an `update()` of the allow-listed keys). The loan txs carry
/// `accountId` through `ModelCodecs.transaction`.
///
/// Encoding (as s11b / s12): `{"__server": true}` is `serverTimestamp()`,
/// `{"__ts": [seconds, nanos]}` a `Timestamp`, `{"__delete": true}`
/// `deleteField()`.
const String _collectorUid = 'col';
final DateTime _t0 = DateTime.utc(2026, 12, 17, 4, 30);

void main() {
  test('dump the exact Vault batches for the rules replay', () async {
    final db = VaultDb();
    await seedVaultCompany(db);
    final repo = vaultRepo(db, uuid: SeqIds('vf'));
    final refs = TypedRefs(db);
    final activity = ActivityWriter(db);
    final steps = <Map<String, Object?>>[];
    const prefix = 'companies/$kVaultCid';

    Future<void> step(
      String name,
      String uid,
      Future<Object?> Function() run,
    ) async {
      final from = db.batches.length;
      await run();
      final batches = db.batches.skip(from).toList();
      expect(batches, hasLength(1), reason: name);
      final ops = <Map<String, Object?>>[];
      for (final o in batches.single.ops) {
        final path = o.path == prefix
            ? ''
            : o.path.substring(prefix.length + 1);
        if (o.kind == 'set') {
          final data = (await db.doc(o.path).get()).data()!;
          ops.add(<String, Object?>{
            'op': 'set',
            'path': path,
            'data': _encStored(data),
          });
        } else {
          ops.add(<String, Object?>{
            'op': 'update',
            'path': path,
            'data': _enc(o.data),
          });
        }
      }
      steps.add(<String, Object?>{'name': name, 'uid': uid, 'batch': ops});
    }

    Future<VaultSnapshot> vault() => readVault(db);

    // 1. Set-up: settings + company flags + Cash + HDFC + 2 opening entries,
    //    one `vaultSetUp` activity.
    await step(
      'set-up: settings, Cash + HDFC, opening capital',
      kOwnerUid,
      () => repo.setUp(
        company: vaultCompany(),
        startOn: kStart,
        cashOpening: rs(500000),
        banks: <VaultBankInput>[
          (name: 'HDFC Current', last4: '4521', opening: rs(2000000)),
        ],
        actor: kOwner,
      ),
    );
    var v = await vault();
    final hdfc = v.accounts.firstWhere((VaultAccount a) => !a.isCash).id;

    // 2. Accounts: add, edit (rename + clear last 4), default change,
    //    archive the default (moves the default in the same batch).
    await step(
      'add bank account ICICI',
      kOwnerUid,
      () => repo.addAccount(vault: v, name: 'ICICI Savings', actor: kOwner),
    );
    await step(
      'add bank account Axis (with last 4)',
      kOwnerUid,
      () async => repo.addAccount(
        vault: await vault(),
        name: 'Axis Current',
        last4: '7788',
        actor: kOwner,
      ),
    );
    v = await vault();
    final icici = v.accounts
        .firstWhere((VaultAccount a) => a.name == 'ICICI Savings')
        .id;
    final axis = v.accounts
        .firstWhere((VaultAccount a) => a.name == 'Axis Current')
        .id;
    await step(
      'edit account: rename Axis and clear its last 4',
      kOwnerUid,
      () => repo.editAccount(
        vault: v,
        accountId: axis,
        name: 'Axis Savings',
        last4: null,
        actor: kOwner,
      ),
    );
    await step(
      'edit account: rename Cash',
      kOwnerUid,
      () async => repo.editAccount(
        vault: await vault(),
        accountId: 'cash',
        name: 'Cash box',
        actor: kOwner,
      ),
    );
    await step(
      'set default bank Axis',
      kOwnerUid,
      () async => repo.setDefaultBank(
        vault: await vault(),
        accountId: axis,
        actor: kOwner,
      ),
    );
    await step(
      'archive the default bank Axis, default moves to ICICI',
      kOwnerUid,
      () async => repo.archiveAccount(
        vault: await vault(),
        accountId: axis,
        balance: Money.zero,
        newDefaultBankId: icici,
        actor: kOwner,
      ),
    );

    // 3. Custom expense category.
    await step(
      'add custom category Diesel',
      kOwnerUid,
      () async =>
          repo.addCategory(vault: await vault(), name: 'Diesel', actor: kOwner),
    );

    // 4. Lenders (no repository until Task 11): monthly with phone, flat
    //    with opening amounts; then an edit appending a rate.
    var lenderSeq = 0;
    VaultLender lender(
      String name,
      LenderInterestType type, {
      String? phone,
      int openingPrincipal = 0,
      int openingOriginal = 0,
    }) => VaultLender(
      id: 'len-${lenderSeq++}',
      name: name,
      nameLower: name.toLowerCase(),
      phoneE164: phone,
      interestType: type,
      dueDay: 1,
      rates: const <LenderRate>[LenderRate(from: kStart, rateBps: 150)],
      openingPrincipal: rs(openingPrincipal),
      openingOriginal: rs(openingOriginal),
      activityId: 'act-lender-$lenderSeq',
      recordedBy: kOwnerUid,
      recordedByName: kOwner.name,
      clientRecordedAt: _t0,
      deviceId: kOwner.deviceId,
    );
    final ramesh = lender(
      'Ramesh Capital',
      LenderInterestType.monthlyOnOutstanding,
      phone: '+919845012890',
    );
    final kumar = lender(
      'Kumar Finance',
      LenderInterestType.flatOnOriginal,
      openingPrincipal: 300000,
      openingOriginal: 500000,
    );
    for (final l in <VaultLender>[ramesh, kumar]) {
      await step('add lender ${l.name}', kOwnerUid, () {
        final b = db.batch()..set(refs.vaultLender(kVaultCid, l.id), l);
        activity.addTo(
          b,
          kVaultCid,
          ActivityBuilder.lenderAdded(
            id: l.activityId,
            lender: l,
            actor: kOwner.activity,
            now: _t0,
          ),
        );
        return b.commit();
      });
    }
    await step('edit lender: rename + append a rate', kOwnerUid, () {
      final after = ramesh.copyWith(
        name: 'Ramesh Capital Co',
        nameLower: 'ramesh capital co',
        rates: <LenderRate>[
          ...ramesh.rates,
          const LenderRate(from: CivilDate(2027, 1, 1), rateBps: 175),
        ],
      );
      final b = db.batch()
        ..update(refs.vaultLender(kVaultCid, ramesh.id), <String, Object?>{
          'name': after.name,
          'nameLower': after.nameLower,
          'rates': <Map<String, dynamic>>[
            for (final r in after.rates) r.toJson(),
          ],
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedBy': kOwnerUid,
        });
      activity.addTo(
        b,
        kVaultCid,
        ActivityBuilder.lenderEdited(
          id: 'act-lender-edit',
          before: ramesh,
          after: after,
          actor: kOwner.activity,
          now: _t0,
        )!,
      );
      return b.commit();
    });

    // 5. One entry of each regular type.
    const d = CivilDate(2026, 6, 16);
    Future<String> entry(
      String name,
      VaultEntryType type,
      int rupees, {
      String accountId = 'cash',
      VaultLender? lender,
      String? categoryId,
      String? note,
    }) async {
      late String id;
      await step(name, kOwnerUid, () async {
        final r = await repo.recordEntry(
          vault: await vault(),
          type: type,
          amount: rs(rupees),
          on: d,
          accountId: accountId,
          lender: lender,
          categoryId: categoryId,
          note: note,
          actor: kOwner,
        );
        id = r.id;
        return r;
      });
      return id;
    }

    await entry('entry capitalAdded', VaultEntryType.capitalAdded, 100000);
    await entry(
      'entry lenderReceived',
      VaultEntryType.lenderReceived,
      1000000,
      accountId: hdfc,
      lender: ramesh,
    );
    await entry(
      'entry lenderInterestPaid',
      VaultEntryType.lenderInterestPaid,
      15000,
      accountId: hdfc,
      lender: ramesh,
    );
    await entry(
      'entry lenderPrincipalRepaid',
      VaultEntryType.lenderPrincipalRepaid,
      15000,
      accountId: hdfc,
      lender: ramesh,
    );
    await entry(
      'entry withdrawal with note',
      VaultEntryType.withdrawal,
      20000,
      note: 'Owner draw',
    );
    final fuel = await entry(
      'entry expense preset fuel',
      VaultEntryType.expense,
      3000,
      categoryId: 'fuel',
    );
    await entry(
      'entry expense other + note',
      VaultEntryType.expense,
      500,
      categoryId: 'other',
      note: 'Courier',
    );
    v = await vault();
    await entry(
      'entry expense custom category',
      VaultEntryType.expense,
      1200,
      categoryId: v.categories.single.id,
    );
    late String transfer;
    await step('transfer Cash → HDFC', kOwnerUid, () async {
      final r = await repo.recordTransfer(
        vault: await vault(),
        amount: rs(200000),
        on: d,
        fromAccountId: 'cash',
        toAccountId: hdfc,
        actor: kOwner,
      );
      transfer = r.id;
      return r;
    });

    // 6. Reversals (deterministic `rev-` ids).
    const r = CivilDate(2026, 6, 20);
    Future<void> reverse(String name, String id, {VaultLender? lender}) =>
        step(name, kOwnerUid, () async {
          final s = await vault();
          return repo.reverseEntry(
            vault: s,
            original: s.entries.firstWhere((VaultEntry e) => e.id == id),
            on: r,
            reason: 'Entered twice',
            lender: lender,
            actor: kOwner,
          );
        });
    await reverse('reverse the fuel expense', fuel);
    await reverse('reverse the transfer (both legs)', transfer);

    // 7. Move the start a day later (only opening entries precede it),
    //    then correct the Cash opening: reversal + new opening under ONE
    //    activity, both at the new start.
    await step(
      'change the Vault start date',
      kOwnerUid,
      () async => repo.changeStartDate(
        vault: await vault(),
        newStart: const CivilDate(2026, 4, 2),
        actor: kOwner,
      ),
    );
    await step(
      'correct opening capital (reverse + new, one activity)',
      kOwnerUid,
      () async {
        final s = await vault();
        return repo.correctOpening(
          vault: s,
          original: s.entries.firstWhere(
            (VaultEntry e) =>
                e.type == VaultEntryType.openingCapital &&
                e.accountId == 'cash',
          ),
          newAmount: rs(450000),
          reason: 'Counted wrong',
          actor: kOwner,
        );
      },
    );

    // 8. Loan txs carrying `accountId` (LedgerTransaction codec).
    LedgerTransaction tx(
      String id,
      TxType type,
      String uid,
      String accountId, {
      PaymentMode? mode,
    }) => LedgerTransaction(
      id: id,
      contractId: 'c1',
      borrowerId: 'b1',
      borrowerName: 'Anita Sharma',
      loanNo: 1,
      type: type,
      amount: const Money.fromRupees(1000),
      paidOn: const CivilDate(2026, 12, 17),
      mode: mode,
      accountId: accountId,
      recordedBy: uid,
      recordedByName: uid,
      clientRecordedAt: _t0,
      deviceId: 'dev-$uid',
    );
    for (final (String name, String uid, LedgerTransaction t)
        in <(String, String, LedgerTransaction)>[
          (
            'owner disbursement stamped cash',
            kOwnerUid,
            tx('tx-disb', TxType.disbursement, kOwnerUid, 'cash'),
          ),
          (
            'owner payment stamped hdfc',
            kOwnerUid,
            tx(
              'tx-own',
              TxType.payment,
              kOwnerUid,
              hdfc,
              mode: PaymentMode.upi,
            ),
          ),
          (
            'collector UPI payment stamped default bank',
            _collectorUid,
            tx(
              'tx-col-upi',
              TxType.payment,
              _collectorUid,
              icici,
              mode: PaymentMode.upi,
            ),
          ),
          (
            'collector cash payment stamped cash',
            _collectorUid,
            tx(
              'tx-col-cash',
              TxType.payment,
              _collectorUid,
              'cash',
              mode: PaymentMode.cash,
            ),
          ),
        ]) {
      await step(
        name,
        uid,
        () => (db.batch()..set(refs.transaction(kVaultCid, t.id), t)).commit(),
      );
    }

    final out = File('firebase/test/fixtures/vault_maps.json');
    out.parent.createSync(recursive: true);
    out.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(<String, Object?>{'generatedBy': 'test/core/firebase/vault_rules_fixture_test.dart', 'ownerUid': kOwnerUid, 'collectorUid': _collectorUid, 'steps': steps})}\n',
    );

    // Shape guards: one activity per Vault step; no `id`; unset optionals
    // omitted; server recordedAt; edits never re-stamp recordedAt.
    for (final s in steps) {
      final batch = s['batch']! as List<Map<String, Object?>>;
      final paths = <String>[for (final o in batch) o['path']! as String];
      if (!paths.any((String p) => p.startsWith('transactions/'))) {
        expect(
          paths.where((String p) => p.startsWith('activity/')),
          hasLength(1),
          reason: s['name']! as String,
        );
      }
      for (final op in batch) {
        final data = op['data']! as Map<String, Object?>;
        final path = op['path']! as String;
        expect(data.containsKey('id'), isFalse);
        if (op['op'] == 'update') {
          expect(data.containsKey('recordedAt'), isFalse);
          if (path.startsWith('vault')) {
            expect(data['updatedBy'], kOwnerUid);
            expect(data['updatedAt'], <String, Object?>{'__server': true});
          }
          continue;
        }
        if (path.startsWith('vault')) {
          expect(data.values, isNot(contains(null)));
          expect(data['recordedAt'], <String, Object?>{'__server': true});
          final act = 'activity/${data['activityId']}';
          expect(paths, contains(act), reason: '$path names its activity');
        }
        if (path.startsWith('transactions/')) {
          expect(data['accountId'], isA<String>());
        }
      }
    }
    expect(steps, hasLength(28));
  });
}

/// A doc as stored, with `recordedAt` (a resolved server timestamp in the
/// fake) put back as `serverTimestamp()`.
Map<String, Object?> _encStored(Map<String, dynamic> m) => <String, Object?>{
  for (final e in m.entries)
    e.key: e.key == 'recordedAt'
        ? <String, Object?>{'__server': true}
        : _enc(e.value),
};

Object? _enc(Object? v) => switch (v) {
  final FieldValue f when f == FieldValue.delete() => <String, Object?>{
    '__delete': true,
  },
  final FieldValue _ => <String, Object?>{'__server': true},
  final Timestamp t => <String, Object?>{
    '__ts': <int>[t.seconds, t.nanoseconds],
  },
  final Map<String, dynamic> m => <String, Object?>{
    for (final e in m.entries) e.key: _enc(e.value),
  },
  final List<dynamic> l => <Object?>[for (final x in l) _enc(x)],
  _ => v,
};
