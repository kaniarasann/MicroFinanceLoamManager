import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/firebase/firebase_providers.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/clock_provider.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/auth/application/device_id_provider.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/vault/application/vault_providers.dart';

import 'vault_test_support.dart';
import 'vault_ui_support.dart';

// Helpers for the Vault form tests (Task 8): a real `VaultRepository` on a
// recording fake Firestore, the real providers, and the real Vault home /
// settings screens behind a minimal router.

Finder vKey(String k) => find.byKey(ValueKey<String>(k));

List<Override> vaultFormOverrides(VaultDb db) => <Override>[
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
  vaultRepositoryProvider.overrideWithValue(vaultRepo(db, uuid: SeqIds('f'))),
  lenderRepositoryProvider.overrideWithValue(lenderRepo(db, uuid: SeqIds('l'))),
];

/// A set-up Vault (Cash ₹5,00,000, HDFC Current ··4521 ₹20,00,000, start
/// 1 Apr 2026, today 17 Dec 2026), plus whatever [seed] writes.
Future<VaultDb> vaultFormDb(
  WidgetTester tester, {
  Future<void> Function(VaultDb db)? seed,
}) async {
  final db = VaultDb();
  await tester.runAsync(() async {
    await seedVault(db);
    await seed?.call(db);
  });
  return db;
}

/// Lets streams deliver and writes / acks finish.
Future<void> vaultSettle(WidgetTester tester, [int rounds = 4]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await pumpFrames(tester, 2);
  }
}

Future<void> pumpVaultForms(
  WidgetTester tester,
  VaultDb db, {
  String location = '/vault',
  double width = 360,
  double textScale = 1,
}) async {
  await pumpVaultRoute(
    tester,
    overrides: vaultFormOverrides(db),
    location: location,
    width: width,
    textScale: textScale,
  );
  await vaultSettle(tester);
}

Future<void> vTap(WidgetTester tester, String key) async {
  await tester.ensureVisible(vKey(key));
  await tester.tap(vKey(key));
  await vaultSettle(tester);
}

Future<void> vType(WidgetTester tester, String key, String text) async {
  final f = find.descendant(
    of: vKey(key),
    matching: find.byType(TextField),
    matchRoot: true,
  );
  await tester.ensureVisible(f.first);
  await tester.enterText(f.first, text);
  // Long enough for an InputDecorator error to fade out.
  await pumpFrames(tester);
}

/// Opens the dropdown [key] and picks the item showing [text].
Future<void> vPick(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(vKey(key));
  await tester.tap(vKey(key));
  await pumpFrames(tester);
  await tester.tap(find.text(text).last);
  await pumpFrames(tester);
}

/// Opens the date field [key] and picks [day] of the month shown.
Future<void> vPickDay(WidgetTester tester, String key, int day) async {
  await tester.ensureVisible(vKey(key));
  await tester.tap(vKey(key));
  await pumpFrames(tester);
  await tester.tap(find.text('$day').last);
  await pumpFrames(tester);
  await tester.tap(find.text('OK'));
  await vaultSettle(tester);
}

/// The sheet [key] is a bottom sheet on compact windows and a dialog of at
/// most 560 wide on wider ones.
void expectAdaptive(WidgetTester tester, String key, double width) {
  expect(vKey(key), findsOneWidget);
  if (width < 600) {
    expect(
      find.ancestor(of: vKey(key), matching: find.byType(BottomSheet)),
      findsOneWidget,
    );
  } else {
    expect(
      find.ancestor(of: vKey(key), matching: find.byType(Dialog)),
      findsOneWidget,
    );
    expect(
      tester.getSize(vKey(key)).width,
      lessThanOrEqualTo(AppSizes.dialogMaxWidth),
    );
  }
}

/// Whether the button [key] is enabled.
bool vEnabled(WidgetTester tester, String key) =>
    tester.widget<ButtonStyleButton>(vKey(key)).onPressed != null;

/// Opens the Vault home's ⋮ and taps its item [key] (Sprint 7 Task 15).
Future<void> vMenu(WidgetTester tester, String key) async {
  await openVaultMenu(tester);
  await tester.tap(vKey(key));
  await vaultSettle(tester);
}

/// Selects the Vault home tab [label] (Sprint 7 Task 15).
Future<void> vTab(WidgetTester tester, String label) async {
  await selectVaultTab(tester, label);
  await vaultSettle(tester);
}
