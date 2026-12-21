import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/firebase/firebase_providers.dart';
import 'package:nordic_ledger/core/time/clock_provider.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/ledger/vault_validation.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/auth/application/device_id_provider.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/vault/application/vault_providers.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_set_up_screen.dart';

import 'vault_test_support.dart';
import 'vault_ui_support.dart';

Finder _key(String k) => find.byKey(ValueKey<String>(k));

const String _noAmount =
    'Enter an opening amount above ₹0 for at least one account.';

List<Override> _overrides(VaultDb db) => <Override>[
  firestoreProvider.overrideWithValue(db),
  clockProvider.overrideWithValue(FixedClock.ist(2026, 12, 17, 11)),
  activeCompanyIdProvider.overrideWithValue(
    const AsyncData<String?>(kVaultCid),
  ),
  currentUidProvider.overrideWithValue(kOwnerUid),
  currentRoleProvider.overrideWithValue(Role.owner),
  ledgerActorNameProvider.overrideWithValue('Ravi'),
  deviceIdProvider.overrideWith((Ref ref) async => 'dev-owner'),
  // fake_cloud_firestore does not re-emit a converted doc ref on update.
  activeCompanyProvider.overrideWith(
    (Ref ref) => db
        .doc('companies/$kVaultCid')
        .snapshots()
        .asyncMap((_) => TypedRefs(db).company(kVaultCid).get())
        .map((DocumentSnapshot<Company> s) => s.data()),
  ),
  vaultRepositoryProvider.overrideWithValue(vaultRepo(db, uuid: SeqIds('s'))),
];

Future<VaultDb> _db(WidgetTester tester) async {
  final db = VaultDb();
  await tester.runAsync(() => seedVaultCompany(db));
  return db;
}

Future<void> _pump(
  WidgetTester tester,
  VaultDb db, {
  double width = 360,
  double textScale = 1,
}) async {
  await pumpVaultRoute(
    tester,
    overrides: _overrides(db),
    location: '/vault/setup',
    width: width,
    textScale: textScale,
    home: () => const Scaffold(body: Text('vault home')),
  );
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await pumpFrames(tester);
}

Future<void> _tapSave(WidgetTester tester) async {
  await tester.ensureVisible(_key('vault_setup_save'));
  await tester.tap(_key('vault_setup_save'));
  await pumpFrames(tester);
}

/// Lets the batch commit and the repository's ack wait finish.
Future<void> _settleWrite(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await pumpFrames(tester, 2);
  }
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  final f = find.descendant(
    of: _key(key),
    matching: find.byType(TextField),
    matchRoot: true,
  );
  await tester.ensureVisible(f.first);
  await tester.enterText(f.first, text);
  await pumpFrames(tester, 2);
}

void main() {
  for (final (double width, double scale) in <(double, double)>[
    (360, 1),
    (360, 1.3),
    (1024, 1),
    (1024, 1.3),
  ]) {
    testWidgets('${width.toInt()}dp × $scale: error visible ⇔ save blocked; '
        'a valid set-up is one batch and returns to the Vault', (
      WidgetTester tester,
    ) async {
      final db = await _db(tester);
      await _pump(tester, db, width: width, textScale: scale);
      expect(find.byType(VaultSetUpScreen), findsOneWidget);
      expect(find.text(_noAmount), findsNothing);
      expect(tester.takeException(), isNull);

      // Nothing typed: the error shows and nothing is written.
      await _tapSave(tester);
      expect(find.text(_noAmount), findsOneWidget);
      expect(db.batches, isEmpty);

      // An amount clears the error; Save writes one batch.
      await _type(tester, 'vault_setup_cash', '500000');
      expect(find.text(_noAmount), findsNothing);
      expect(find.text('₹5,00,000'), findsOneWidget, reason: 'the total');
      await _tapSave(tester);
      await _settleWrite(tester);
      expect(db.batches, hasLength(1));
      expect(db.batches.single.activity, hasLength(1));
      final settings = await tester.runAsync(
        () => db.raw('vaultSettings/main'),
      );
      expect(settings!['startOn'], '2026-12-17');
      expect((await tester.runAsync(() => db.raw('')))!['vaultEnabled'], true);
      // No back stack here: it goes to the Vault.
      expect(find.text('vault home'), findsOneWidget);
    });
  }

  testWidgets('banks: a nameless bank blocks the save with a visible '
      'error; the first bank is the default; Make default reorders', (
    WidgetTester tester,
  ) async {
    final db = await _db(tester);
    await _pump(tester, db);
    await tester.tap(_key('vault_setup_add_bank'));
    await pumpFrames(tester);
    await _type(tester, 'vault_setup_bank_opening_0', '1000000');
    await _tapSave(tester);
    expect(
      find.text(
        'Give every bank account a name of 1–$maxVaultAccountName '
        'characters.',
      ),
      findsOneWidget,
    );
    expect(db.batches, isEmpty);

    await _type(tester, 'vault_setup_bank_name_0', 'HDFC Current');
    await _type(tester, 'vault_setup_bank_last4_0', '4521');
    await tester.ensureVisible(_key('vault_setup_add_bank'));
    await tester.tap(_key('vault_setup_add_bank'));
    await pumpFrames(tester);
    await _type(tester, 'vault_setup_bank_name_1', 'SBI Savings');
    await _type(tester, 'vault_setup_bank_opening_1', '300000');
    expect(_key('vault_setup_default_pill'), findsOneWidget);
    expect(find.text('₹13,00,000'), findsOneWidget);

    await tester.ensureVisible(_key('vault_setup_bank_default_1'));
    await tester.tap(_key('vault_setup_bank_default_1'));
    await pumpFrames(tester);
    final first = tester.widget<TextField>(
      find.descendant(
        of: _key('vault_setup_bank_name_0'),
        matching: find.byType(TextField),
        matchRoot: true,
      ),
    );
    expect(first.controller!.text, 'SBI Savings');

    await _tapSave(tester);
    await _settleWrite(tester);
    expect(db.batches, hasLength(1));
    final snap = await tester.runAsync(() => readVault(db));
    final sbi = snap!.accounts.firstWhere(
      (VaultAccount a) => a.name == 'SBI Savings',
    );
    expect(snap.company.defaultBankAccountId, sbi.id);
    expect(
      snap.accounts
          .firstWhere((VaultAccount a) => a.name == 'HDFC Current')
          .last4,
      '4521',
    );
    expect(snap.entries, hasLength(2), reason: 'Cash ₹0 gets no entry');
  });

  testWidgets('at most $maxSetUpBanks banks at set-up', (
    WidgetTester tester,
  ) async {
    final db = await _db(tester);
    await _pump(tester, db);
    for (var i = 0; i < maxSetUpBanks; i++) {
      await tester.ensureVisible(_key('vault_setup_add_bank'));
      await tester.tap(_key('vault_setup_add_bank'));
      await pumpFrames(tester, 1);
    }
    await tester.ensureVisible(_key('vault_setup_add_bank'));
    final add = tester.widget<ButtonStyleButton>(_key('vault_setup_add_bank'));
    expect(add.onPressed, isNull);
    expect(_key('vault_setup_bank_limit'), findsOneWidget);
    await tester.ensureVisible(_key('vault_setup_bank_remove_9'));
    await tester.tap(_key('vault_setup_bank_remove_9'));
    await pumpFrames(tester);
    expect(_key('vault_setup_bank_limit'), findsNothing);
  });

  testWidgets('already set up: no second set-up form', (
    WidgetTester tester,
  ) async {
    final db = VaultDb();
    await tester.runAsync(() => seedVault(db));
    await _pump(tester, db);
    expect(_key('vault_setup_done'), findsOneWidget);
    expect(_key('vault_setup_save'), findsNothing);
  });
}
