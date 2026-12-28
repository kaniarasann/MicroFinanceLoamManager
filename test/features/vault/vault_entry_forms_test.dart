import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/vault_accounts.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'vault_forms_support.dart';
import 'vault_test_support.dart';

const String _noAmount = 'Enter an amount above ₹0.';

void main() {
  group('Add entry', () {
    for (final (double width, double scale) in <(double, double)>[
      (360, 1),
      (360, 1.3),
      (1024, 1),
      (1024, 1.3),
    ]) {
      testWidgets('${width.toInt()}dp × $scale: error visible ⇔ save blocked; '
          '"Other" requires a note; a valid entry is one batch', (
        WidgetTester tester,
      ) async {
        final db = await vaultFormDb(tester);
        await pumpVaultForms(tester, db, width: width, textScale: scale);
        final before = db.batches.length;
        await vTap(tester, 'vault_add_entry');
        expectAdaptive(tester, 'vault_entry_sheet', width);
        expect(tester.takeException(), isNull);
        // Lender types are not offered here (Task 11).
        expect(vKey('vault_entry_type_expense'), findsOneWidget);
        expect(vKey('vault_entry_type_capitalAdded'), findsOneWidget);
        expect(vKey('vault_entry_type_withdrawal'), findsOneWidget);
        expect(vKey('vault_entry_type_lenderReceived'), findsNothing);
        expect(vKey('vault_entry_type_lenderInterestPaid'), findsNothing);
        expect(find.text(_noAmount), findsNothing);

        // Nothing typed: the errors show and nothing is written.
        await vTap(tester, 'vault_entry_save');
        expect(find.text(_noAmount), findsOneWidget);
        expect(find.text('Choose a category.'), findsOneWidget);
        expect(db.batches, hasLength(before));

        await vType(tester, 'vault_entry_amount', '3000');
        await vPick(tester, 'vault_entry_category', 'Other');
        expect(find.text(_noAmount), findsNothing);
        expect(find.text('Choose a category.'), findsNothing);
        expect(find.text('Add a note for "Other".'), findsOneWidget);
        await vTap(tester, 'vault_entry_save');
        expect(db.batches, hasLength(before), reason: 'note still missing');

        await vType(tester, 'vault_entry_note', 'Tea for staff');
        expect(find.text('Add a note for "Other".'), findsNothing);
        await vTap(tester, 'vault_entry_save');
        expect(db.batches, hasLength(before + 1));
        expect(db.batches.last.activity, hasLength(1));
        expect(vKey('vault_entry_sheet'), findsNothing, reason: 'closed');
        final e = (await tester.runAsync(() => readVault(db)))!.entries
            .firstWhere((VaultEntry e) => e.type == VaultEntryType.expense);
        expect(e.amount, rs(3000));
        expect(e.categoryId, otherCategoryId);
        expect(e.note, 'Tea for staff');
        expect(e.accountId, cashAccountId);
        expect(e.on, const CivilDate(2026, 12, 17));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('B-3: an outflow below ₹0 warns but still saves', (
      WidgetTester tester,
    ) async {
      final db = await vaultFormDb(tester);
      await pumpVaultForms(tester, db);
      final before = db.batches.length;
      await vTap(tester, 'vault_add_entry');
      await vTap(tester, 'vault_entry_type_withdrawal');
      await vType(tester, 'vault_entry_amount', '400000');
      expect(vKey('vault_entry_warning'), findsNothing);
      await vType(tester, 'vault_entry_amount', '600000');
      expect(vKey('vault_entry_warning'), findsOneWidget);
      expect(
        find.text(
          'Cash has ₹5,00,000 on 17 Dec 2026. This takes it below ₹0, to '
          '−₹1,00,000. You can still save.',
        ),
        findsOneWidget,
      );
      // Capital added is an inflow: no warning.
      await vTap(tester, 'vault_entry_type_capitalAdded');
      expect(vKey('vault_entry_warning'), findsNothing);
      await vTap(tester, 'vault_entry_type_withdrawal');
      expect(vEnabled(tester, 'vault_entry_save'), isTrue);
      await vTap(tester, 'vault_entry_save');
      expect(db.batches, hasLength(before + 1), reason: 'never blocked');
    });

    testWidgets('the account picker hides archived accounts', (
      WidgetTester tester,
    ) async {
      final db = await vaultFormDb(
        tester,
        seed: (VaultDb db) async {
          final repo = vaultRepo(db, uuid: SeqIds('x'));
          await repo.addAccount(
            vault: await readVault(db),
            name: 'Old Axis',
            actor: kOwner,
          );
          await repo.archiveAccount(
            vault: await readVault(db),
            accountId: 'x-1',
            balance: rs(0),
            actor: kOwner,
          );
        },
      );
      await pumpVaultForms(tester, db);
      await vTap(tester, 'vault_add_entry');
      await tester.tap(vKey('vault_entry_account'));
      await vaultSettle(tester, 1);
      expect(find.text('HDFC Current ··4521'), findsWidgets);
      expect(find.text('Old Axis'), findsNothing);
    });
  });

  group('Transfer', () {
    for (final width in <double>[360, 1024]) {
      testWidgets('${width.toInt()}dp: error visible ⇔ save blocked; Cash → '
          'default bank; one batch', (WidgetTester tester) async {
        final db = await vaultFormDb(tester);
        await pumpVaultForms(tester, db, width: width, textScale: 1.3);
        final before = db.batches.length;
        await vMenu(tester, 'vault_transfer');
        expectAdaptive(tester, 'vault_transfer_sheet', width);
        expect(tester.takeException(), isNull);
        expect(find.text('Balance ₹5,00,000'), findsOneWidget);
        expect(find.text('Balance ₹20,00,000'), findsOneWidget);

        await vTap(tester, 'vault_transfer_save');
        expect(find.text(_noAmount), findsOneWidget);
        expect(db.batches, hasLength(before));

        await vType(tester, 'vault_transfer_amount', '200000');
        expect(find.text(_noAmount), findsNothing);
        expect(find.text('Transfer ₹2,00,000'), findsOneWidget);
        await vTap(tester, 'vault_transfer_save');
        expect(db.batches, hasLength(before + 1));
        expect(db.batches.last.activity, hasLength(1));
        final t = (await tester.runAsync(() => readVault(db)))!.entries
            .firstWhere((VaultEntry e) => e.type == VaultEntryType.transfer);
        expect(t.accountId, cashAccountId);
        expect(t.toAccountId, kHdfc);
        expect(t.amount, rs(200000));
      });
    }

    testWidgets('the same account twice is blocked with a visible error; '
        'swap; B-3 warns on the source but never blocks', (
      WidgetTester tester,
    ) async {
      final db = await vaultFormDb(tester);
      await pumpVaultForms(tester, db);
      final before = db.batches.length;
      await vMenu(tester, 'vault_transfer');
      await vPick(tester, 'vault_transfer_to', 'Cash');
      await vType(tester, 'vault_transfer_amount', '100');
      expect(find.text('Choose a different account.'), findsOneWidget);
      await vTap(tester, 'vault_transfer_save');
      expect(db.batches, hasLength(before));

      await vPick(tester, 'vault_transfer_to', 'HDFC Current ··4521');
      expect(find.text('Choose a different account.'), findsNothing);
      await vTap(tester, 'vault_transfer_swap');
      await vType(tester, 'vault_transfer_amount', '2100000');
      expect(vKey('vault_transfer_warning'), findsOneWidget);
      expect(
        find.textContaining('HDFC Current ··4521 has ₹20,00,000'),
        findsOneWidget,
      );
      await vTap(tester, 'vault_transfer_save');
      expect(db.batches, hasLength(before + 1));
      final t = (await tester.runAsync(() => readVault(db)))!.entries
          .firstWhere((VaultEntry e) => e.type == VaultEntryType.transfer);
      expect(t.accountId, kHdfc);
      expect(t.toAccountId, cashAccountId);
    });
  });

  group('Reverse entry', () {
    Future<VaultDb> withFuel(WidgetTester tester) => vaultFormDb(
      tester,
      seed: (VaultDb db) async {
        await vaultRepo(db, uuid: SeqIds('x')).recordEntry(
          vault: await readVault(db),
          type: VaultEntryType.expense,
          amount: rs(3000),
          on: const CivilDate(2026, 12, 16),
          accountId: cashAccountId,
          categoryId: 'fuel',
          actor: kOwner,
        );
      },
    );

    for (final width in <double>[360, 1024]) {
      testWidgets('${width.toInt()}dp: the reason is required (error visible '
          '⇔ save blocked); one batch writes rev-<id>', (
        WidgetTester tester,
      ) async {
        final db = await withFuel(tester);
        await pumpVaultForms(tester, db, width: width, textScale: 1.3);
        final before = db.batches.length;
        await vTap(tester, 'vault_item_x-1_cash');
        expectAdaptive(tester, 'vault_reversal_sheet', width);
        expect(find.text('Expense · Fuel'), findsWidgets);
        expect(
          find.textContaining('Cash goes back up by ₹3,000.'),
          findsOneWidget,
        );
        expect(vKey('vault_reversal_warning'), findsNothing);
        expect(tester.takeException(), isNull);

        await vTap(tester, 'vault_reversal_save');
        expect(find.text('Add a reason.'), findsOneWidget);
        expect(db.batches, hasLength(before));

        await vType(tester, 'vault_reversal_reason', 'Entered twice');
        expect(find.text('Add a reason.'), findsNothing);
        await vTap(tester, 'vault_reversal_save');
        expect(db.batches, hasLength(before + 1));
        expect(db.batches.last.paths, contains('/vaultEntries/rev-x-1'));
        expect(db.batches.last.activity, hasLength(1));
        expect(vKey('vault_reversal_sheet'), findsNothing);
        // Now marked; tapping the reversed row does nothing.
        expect(vKey('vault_item_reversed_x-1'), findsOneWidget);
        await vTap(tester, 'vault_item_x-1_cash');
        expect(vKey('vault_reversal_sheet'), findsNothing);
      });
    }

    testWidgets('B-3: reversing an inflow that takes the account below ₹0 '
        'warns but still saves', (WidgetTester tester) async {
      final db = await vaultFormDb(
        tester,
        seed: (VaultDb db) async {
          final repo = vaultRepo(db, uuid: SeqIds('x'));
          await repo.recordEntry(
            vault: await readVault(db),
            type: VaultEntryType.capitalAdded,
            amount: rs(100000),
            on: const CivilDate(2026, 12, 1),
            accountId: cashAccountId,
            actor: kOwner,
          );
          await repo.recordEntry(
            vault: await readVault(db),
            type: VaultEntryType.withdrawal,
            amount: rs(550000),
            on: const CivilDate(2026, 12, 2),
            accountId: cashAccountId,
            actor: kOwner,
          );
        },
      );
      await pumpVaultForms(tester, db);
      final before = db.batches.length;
      await vTap(tester, 'vault_item_x-1_cash');
      expect(vKey('vault_reversal_sheet'), findsOneWidget);
      expect(vKey('vault_reversal_warning'), findsOneWidget);
      expect(find.textContaining('Cash has ₹50,000'), findsOneWidget);
      await vType(tester, 'vault_reversal_reason', 'Not received');
      expect(vEnabled(tester, 'vault_reversal_save'), isTrue);
      await vTap(tester, 'vault_reversal_save');
      expect(db.batches, hasLength(before + 1));
    });
  });
}
