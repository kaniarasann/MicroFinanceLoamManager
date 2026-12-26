import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/firebase_providers.dart';
import 'package:nordic_ledger/core/time/clock_provider.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/ledger/vault_accounts.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/vault/application/vault_providers.dart';
import 'package:nordic_ledger/features/vault/data/lender_repository.dart';

import 'vault_forms_support.dart';
import 'vault_test_support.dart';

// Lenders data + UI (Task 11). Scenario (start 1 Apr 2026, today 17 Dec
// 2026): Ramesh Capital, monthly on outstanding at 1.5%, due on the 1st;
// ₹10,00,000 received into HDFC on 1 Apr; ₹1,05,000 interest paid (7
// periods) on 2 Nov. Due by 1 Dec: 8 × ₹15,000 = ₹1,20,000, so ₹15,000 is
// overdue (since 1 Dec).

const String _lid = 's-1';

Future<VaultDb> _lenderDb(WidgetTester tester) => vaultFormDb(
  tester,
  seed: (VaultDb db) async {
    final lr = lenderRepo(db, uuid: SeqIds('s'));
    await lr.addLender(
      vault: await readVault(db),
      name: 'Ramesh Capital',
      phoneE164: '+919845012890',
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
      on: const CivilDate(2026, 11, 2),
      accountId: kHdfc,
      lender: lender,
      actor: kOwner,
    );
  },
);

Future<List<VaultEntry>> _lenderEntries(
  WidgetTester tester,
  VaultDb db,
) async => (await tester.runAsync(
  () => readVault(db),
))!.entries.where((VaultEntry e) => e.lenderId == _lid).toList();

void main() {
  group('Lenders list / detail', () {
    for (final (double width, double scale) in <(double, double)>[
      (360, 1),
      (360, 1.3),
      (1024, 1),
      (1024, 1.3),
    ]) {
      testWidgets('${width.toInt()}dp × $scale: totals, status, list → '
          'detail (full screen on compact, split on expanded)', (
        WidgetTester tester,
      ) async {
        final db = await _lenderDb(tester);
        await pumpVaultForms(
          tester,
          db,
          location: '/vault/lenders',
          width: width,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(
          find.descendant(
            of: vKey('lender_total_outstanding'),
            matching: find.text('₹10,00,000'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: vKey('lender_total_due'),
            matching: find.text('₹15,000'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: vKey('lender_total_paid'),
            matching: find.text('₹1,05,000'),
          ),
          findsOneWidget,
        );
        expect(find.text('Interest overdue · ₹15,000'), findsOneWidget);
        expect(
          find.textContaining('Monthly on outstanding · 1.5% a month'),
          findsOneWidget,
        );
        if (width >= 840) {
          expect(vKey('lender_pick'), findsOneWidget);
        }

        await vTap(tester, 'lender_tile_$_lid');
        expect(tester.takeException(), isNull);
        expect(vKey('lender_detail_$_lid'), findsOneWidget);
        if (width >= 840) {
          expect(vKey('lenders_list'), findsOneWidget, reason: 'split');
          expect(vKey('lender_detail_pane'), findsOneWidget);
        } else {
          expect(
            vKey('lender_detail_scroll'),
            findsOneWidget,
            reason: 'full screen',
          );
        }
        expect(
          find.descendant(
            of: vKey('lender_outstanding'),
            matching: find.text('₹10,00,000'),
          ),
          findsOneWidget,
        );
        expect(find.text('+91 98450 12890'), findsOneWidget);
        // Periods: 1 Dec due (₹15,000 unpaid), 1 Jan accruing.
        expect(vKey('lender_period_2026-12-01'), findsOneWidget);
        expect(vKey('lender_period_2027-01-01'), findsOneWidget);
        expect(
          find.descendant(
            of: vKey('lender_period_2026-12-01'),
            matching: find.text('Due'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: vKey('lender_period_2026-11-01'),
            matching: find.text('Paid'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: vKey('lender_period_2027-01-01'),
            matching: find.text('Accruing'),
          ),
          findsOneWidget,
        );
        // History: the two entries, named on the lender.
        expect(find.text('Lender interest paid'), findsOneWidget);
        expect(find.text('Lender money received'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('no lenders: an empty state and Add lender', (
      WidgetTester tester,
    ) async {
      final db = await vaultFormDb(tester);
      await pumpVaultForms(tester, db, location: '/vault/lenders');
      expect(vKey('lenders_empty'), findsOneWidget);
      expect(vKey('lenders_add'), findsOneWidget);
    });

    testWidgets('an unknown lender id says so', (WidgetTester tester) async {
      final db = await vaultFormDb(tester);
      await pumpVaultForms(tester, db, location: '/vault/lenders/nope');
      expect(vKey('lender_not_found'), findsOneWidget);
    });
  });

  group('Add lender', () {
    for (final width in <double>[360, 1024]) {
      testWidgets('${width.toInt()}dp × 1.3: error visible ⇔ save blocked; a '
          'flat lender needs the original; one batch', (
        WidgetTester tester,
      ) async {
        final db = await vaultFormDb(tester);
        await pumpVaultForms(
          tester,
          db,
          location: '/vault/lenders',
          width: width,
          textScale: 1.3,
        );
        final before = db.batches.length;
        await vTap(tester, 'lenders_add');
        expectAdaptive(tester, 'lender_form_sheet', width);
        expect(tester.takeException(), isNull);
        expect(find.text('Enter a name.'), findsNothing);

        await vTap(tester, 'lender_form_save');
        expect(find.text('Enter a name.'), findsOneWidget);
        expect(
          find.text('Enter a rate like 1.5 (up to two decimals).'),
          findsOneWidget,
        );
        expect(find.text('Pick a due day from 1 to 31.'), findsOneWidget);
        expect(db.batches, hasLength(before));

        await vType(tester, 'lender_form_name', 'Kumar Finance');
        await vType(tester, 'lender_form_rate', '12');
        expect(
          find.text('Enter a rate above 0% and up to 10% a month.'),
          findsOneWidget,
        );
        await vType(tester, 'lender_form_rate', '2');
        expect(find.text('Enter a name.'), findsNothing);
        await vPick(tester, 'lender_form_due_day', '10th');
        expect(find.text('Pick a due day from 1 to 31.'), findsNothing);
        await vType(tester, 'lender_form_phone', '12345');
        await vTap(tester, 'lender_form_save');
        expect(
          find.text('Enter a 10-digit Indian mobile number (starts with 6–9).'),
          findsOneWidget,
        );
        expect(db.batches, hasLength(before));
        await vType(tester, 'lender_form_phone', '9845012890');

        await vTap(tester, 'lender_form_type_flatOnOriginal');
        expect(vKey('lender_form_original'), findsOneWidget);
        await vType(tester, 'lender_form_opening', '300000');
        await vTap(tester, 'lender_form_save');
        expect(
          find.text(
            'Enter the original amount: at least the ₹3,00,000 outstanding.',
          ),
          findsOneWidget,
        );
        expect(db.batches, hasLength(before), reason: 'still blocked');
        expect(vKey('lender_form_opening_note'), findsOneWidget);

        await vType(tester, 'lender_form_original', '500000');
        expect(find.textContaining('Enter the original amount'), findsNothing);
        await vTap(tester, 'lender_form_save');
        expect(db.batches, hasLength(before + 1));
        expect(db.batches.last.activity, hasLength(1));
        expect(vKey('lender_form_sheet'), findsNothing, reason: 'closed');
        final l = (await tester.runAsync(() => readLenders(db)))!.single;
        expect(l.name, 'Kumar Finance');
        expect(l.phoneE164, '+919845012890');
        expect(l.interestType, LenderInterestType.flatOnOriginal);
        expect(l.dueDay, 10);
        expect(l.rates.single.rateBps, 200);
        expect(l.openingPrincipal, rs(300000));
        expect(l.openingOriginal, rs(500000));
        // No cash effect: no entry was written.
        final entries = (await tester.runAsync(() => readVault(db)))!.entries;
        expect(entries.where((VaultEntry e) => e.lenderId != null), isEmpty);
        // The list shows it.
        expect(vKey('lender_tile_${l.id}'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('Edit lender: a new rate applies from the next period', (
    WidgetTester tester,
  ) async {
    final db = await _lenderDb(tester);
    await pumpVaultForms(tester, db, location: '/vault/lenders/$_lid');
    final before = db.batches.length;
    await vTap(tester, 'lender_edit');
    expect(vKey('lender_form_sheet'), findsOneWidget);
    expect(vKey('lender_form_fixed'), findsOneWidget);
    expect(vKey('lender_form_due_day'), findsNothing, reason: 'fixed');
    // Unchanged: closes without writing.
    await vTap(tester, 'lender_form_save');
    expect(db.batches, hasLength(before));
    expect(vKey('lender_form_sheet'), findsNothing);

    await vTap(tester, 'lender_edit');
    await vType(tester, 'lender_form_rate', '1.75');
    expect(
      find.text('The new rate applies from the next period, 1 Jan 2027.'),
      findsOneWidget,
    );
    await vTap(tester, 'lender_form_save');
    expect(db.batches, hasLength(before + 1));
    expect(db.batches.last.activity, hasLength(1));
    final l = (await tester.runAsync(() => readLenders(db)))!.single;
    expect(l.rates.last.from, const CivilDate(2027, 1, 1));
    expect(l.rates.last.rateBps, 175);
    expect(
      find.text('New rate: 1.75% a month from 1 Jan 2027'),
      findsOneWidget,
    );

    // A second change before 1 Jan is blocked with a visible error.
    await vTap(tester, 'lender_edit');
    await vType(tester, 'lender_form_rate', '2');
    expect(find.textContaining('is already saved'), findsOneWidget);
    await vTap(tester, 'lender_form_save');
    expect(db.batches, hasLength(before + 1));
  });

  group('Lender entries', () {
    for (final width in <double>[360, 1024]) {
      testWidgets('${width.toInt()}dp × 1.3: Record interest starts at the '
          'interest due, defaults to the default bank, one batch', (
        WidgetTester tester,
      ) async {
        final db = await _lenderDb(tester);
        await pumpVaultForms(
          tester,
          db,
          location: '/vault/lenders/$_lid',
          width: width,
          textScale: 1.3,
        );
        final before = db.batches.length;
        await vTap(tester, 'lender_record_interest');
        expectAdaptive(tester, 'lender_entry_sheet', width);
        expect(tester.takeException(), isNull);
        expect(find.text('Interest due ₹15,000'), findsOneWidget);
        expect(find.text('15,000'), findsOneWidget, reason: 'prefilled');
        await vTap(tester, 'lender_entry_save');
        expect(db.batches, hasLength(before + 1));
        expect(db.batches.last.activity, hasLength(1));
        final e = (await _lenderEntries(tester, db)).firstWhere(
          (VaultEntry e) =>
              e.type == VaultEntryType.lenderInterestPaid && e.on == kToday,
        );
        expect(e.amount, rs(15000));
        expect(e.accountId, kHdfc);
        expect(e.lenderId, _lid);
        // Nothing is due now: the next due shows.
        expect(find.text('Interest overdue · ₹15,000'), findsNothing);
        expect(find.text('Interest due 1 Jan · ₹15,000'), findsWidgets);
      });
    }

    testWidgets('Repay principal: above the outstanding is blocked with a '
        'message; B-3 warns but never blocks', (WidgetTester tester) async {
      final db = await _lenderDb(tester);
      await pumpVaultForms(tester, db, location: '/vault/lenders/$_lid');
      final before = db.batches.length;
      await vTap(tester, 'lender_repay');
      expect(find.text('Outstanding ₹10,00,000'), findsOneWidget);
      await vType(tester, 'lender_entry_amount', '1100000');
      await vTap(tester, 'lender_entry_save');
      expect(
        find.text('More than the ₹10,00,000 outstanding to Ramesh Capital.'),
        findsOneWidget,
      );
      expect(db.batches, hasLength(before));

      await vPick(tester, 'lender_entry_account', 'Cash');
      await vType(tester, 'lender_entry_amount', '600000');
      expect(find.textContaining('outstanding to Ramesh'), findsNothing);
      expect(vKey('lender_entry_warning'), findsOneWidget);
      expect(find.textContaining('Cash has ₹5,00,000'), findsOneWidget);
      await vTap(tester, 'lender_entry_save');
      expect(db.batches, hasLength(before + 1), reason: 'never blocked');
      final e = (await _lenderEntries(tester, db)).firstWhere(
        (VaultEntry e) => e.type == VaultEntryType.lenderPrincipalRepaid,
      );
      expect(e.amount, rs(600000));
      expect(e.accountId, cashAccountId);
      expect(
        find.descendant(
          of: vKey('lender_outstanding'),
          matching: find.text('₹4,00,000'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Money received: an inflow, no B-3 warning', (
      WidgetTester tester,
    ) async {
      final db = await _lenderDb(tester);
      await pumpVaultForms(tester, db, location: '/vault/lenders/$_lid');
      final before = db.batches.length;
      await vTap(tester, 'lender_received');
      await vTap(tester, 'lender_entry_save');
      expect(find.text('Enter an amount above ₹0.'), findsOneWidget);
      expect(db.batches, hasLength(before));
      await vType(tester, 'lender_entry_amount', '9000000');
      expect(vKey('lender_entry_warning'), findsNothing);
      await vTap(tester, 'lender_entry_save');
      expect(db.batches, hasLength(before + 1));
      expect(
        find.descendant(
          of: vKey('lender_outstanding'),
          matching: find.text('₹1,00,00,000'),
        ),
        findsOneWidget,
      );
    });

    for (final width in <double>[360, 1024]) {
      testWidgets('${width.toInt()}dp: the deep link /vault/lenders/:id/'
          'interest opens Record interest', (WidgetTester tester) async {
        final db = await _lenderDb(tester);
        await pumpVaultForms(
          tester,
          db,
          location: '/vault/lenders/$_lid/interest',
          width: width,
        );
        expectAdaptive(tester, 'lender_entry_sheet', width);
        expect(find.text('Record interest'), findsWidgets);
        expect(find.text('Interest due ₹15,000'), findsOneWidget);
        final before = db.batches.length;
        await vTap(tester, 'lender_entry_save');
        expect(db.batches, hasLength(before + 1));
        expect(vKey('lender_entry_sheet'), findsNothing);
        expect(vKey('lender_detail_$_lid'), findsOneWidget);
      });
    }
  });

  testWidgets('Vault home: the lender summary opens the Lenders list', (
    WidgetTester tester,
  ) async {
    final db = await _lenderDb(tester);
    await pumpVaultForms(tester, db, textScale: 1.3);
    // Sprint 7: the lender summary is in the Lenders tab.
    await vTab(tester, 'Lenders');
    expect(vKey('vault_lender_summary'), findsOneWidget);
    expect(
      find.descendant(
        of: vKey('vault_lender_summary'),
        matching: find.text('₹10,00,000'),
      ),
      findsOneWidget,
    );
    expect(find.text('View 1 lender'), findsOneWidget);
    await vTap(tester, 'vault_lenders');
    expect(vKey('lenders_list'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('collectors: no lender listener, no lender states', () {
    final db = VaultDb();
    final repo = _CountingLenderRepo(db);
    final c = ProviderContainer(
      overrides: <Override>[
        firestoreProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(FixedClock.ist(2026, 12, 17, 11)),
        activeCompanyIdProvider.overrideWithValue(
          const AsyncData<String?>(kVaultCid),
        ),
        currentRoleProvider.overrideWithValue(Role.collector),
        lenderRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(c.dispose);
    final sub = c.listen(lenderStatesProvider, (_, _) {});
    addTearDown(sub.close);
    expect(c.read(lenderStatesProvider).value, isEmpty);
    expect(repo.watches, 0);
  });
}

final class _CountingLenderRepo extends LenderRepository {
  _CountingLenderRepo(VaultDb db)
    : super(firestore: db, clock: FixedClock.ist(2026, 12, 17, 11));

  int watches = 0;

  @override
  Stream<List<VaultLender>> watchLenders(String cid) {
    watches++;
    return super.watchLenders(cid);
  }
}
