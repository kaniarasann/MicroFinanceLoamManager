import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/app.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/ledger/notification_plan.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/notifications/data/local_notification_gateway.dart';
import 'package:nordic_ledger/features/vault/data/vault_repository.dart';

import '../auth/auth_fakes.dart';
import '../onboarding/onboarding_test_support.dart';
import '../vault/vault_test_support.dart';

// Task 12 (D-5): tapping a lender interest reminder opens that lender's
// Record interest form, through the real app shell and its deep-link gate.

Future<AuthHarness> _pumpLocked(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(400, 900);
  addTearDown(tester.view.reset);
  // 07:00 IST on 1 Dec 2026: before the 08:00 digest, on the due date.
  final h = AuthHarness(signedIn: kAsha, clock: FixedClock.ist(2026, 12, 1, 7));
  await tester.runAsync(() async {
    await h.mpin.setMpin(kAsha.uid, '2468');
    await OnboardingFixtures.company(
      h.db,
      cid: kVaultCid,
      name: 'Sri Lakshmi Finance',
      owners: <String>[kAsha.uid],
    );
    await OnboardingFixtures.membership(
      h.db,
      uid: kAsha.uid,
      cid: kVaultCid,
      name: 'Sri Lakshmi Finance',
    );
    final company = (await readVault(h.db)).company;
    await vaultRepo(h.db, uuid: SeqIds('setup')).setUp(
      company: company,
      startOn: kStart,
      cashOpening: rs(500000),
      banks: <VaultBankInput>[
        (name: 'HDFC Current', last4: '4521', opening: rs(2000000)),
      ],
      actor: kOwner,
    );
    await lenderRepo(h.db, uuid: SeqIds('s')).addLender(
      vault: await readVault(h.db),
      name: 'Ramesh Capital',
      interestType: LenderInterestType.monthlyOnOutstanding,
      dueDay: 1,
      rateBps: 150,
      actor: kOwner,
    );
    final lender = (await readLenders(h.db)).single;
    final repo = vaultRepo(h.db, uuid: SeqIds('se'));
    await repo.recordEntry(
      vault: await readVault(h.db),
      type: VaultEntryType.lenderReceived,
      amount: rs(1000000),
      on: kStart,
      accountId: kHdfc,
      lender: lender,
      actor: kOwner,
    );
    await repo.recordEntry(
      vault: await readVault(h.db),
      type: VaultEntryType.lenderInterestPaid,
      amount: rs(105000),
      on: const CivilDate(2026, 4, 2),
      accountId: kHdfc,
      lender: lender,
      actor: kOwner,
    );
  });
  await tester.pumpWidget(
    ProviderScope(overrides: h.overrides, child: const App()),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return h;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _unlock(WidgetTester tester) async {
  for (final d in '2468'.split('')) {
    await tester.tap(find.byKey(ValueKey<String>('pin_key_$d')));
    await tester.pump();
  }
  await _settle(tester);
}

void main() {
  testWidgets('tapping the lender interest reminder opens Record interest '
      'for that lender', (WidgetTester tester) async {
    final h = await _pumpLocked(tester);
    await _unlock(tester);

    final reminder = h.notifications.scheduled.singleWhere(
      (ScheduledNotification s) =>
          s.plan.kind == NotificationKind.lenderInterest,
    );
    expect(reminder.plan.body, 'Interest due to Ramesh Capital: ₹15,000 today');

    h.notifications.tap(reminder.payload);
    await _settle(tester);
    expect(
      find.byKey(const ValueKey<String>('lender_entry_sheet')),
      findsOneWidget,
    );
    expect(find.text('Record interest'), findsWidgets);
    expect(find.text('Interest due ₹15,000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
