import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/vault_accounts.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/vault/presentation/screens/vault_settings_screen.dart';

import 'vault_forms_support.dart';
import 'vault_test_support.dart';

const String _settings = '/vault/settings';

/// Adds two ₹0 banks, SBI (`x-1`) and Axis (`x-3`), and makes SBI the
/// default bank.
Future<void> _twoEmptyBanks(VaultDb db) async {
  final repo = vaultRepo(db, uuid: SeqIds('x'));
  await repo.addAccount(vault: await readVault(db), name: 'SBI', actor: kOwner);
  await repo.addAccount(
    vault: await readVault(db),
    name: 'Axis',
    actor: kOwner,
  );
  await repo.setDefaultBank(
    vault: await readVault(db),
    accountId: 'x-1',
    actor: kOwner,
  );
}

Future<void> _menu(WidgetTester tester, String accountId, String action) async {
  await vTap(tester, 'vault_settings_menu_$accountId');
  await tester.tap(vKey('vault_settings_${action}_$accountId'));
  await vaultSettle(tester);
}

void main() {
  for (final (double width, double scale) in <(double, double)>[
    (360, 1),
    (360, 1.3),
    (1024, 1),
    (1024, 1.3),
  ]) {
    testWidgets('${width.toInt()}dp × $scale: the Manage link opens Vault '
        'settings; Add bank account: error visible ⇔ save blocked, then one '
        'batch', (WidgetTester tester) async {
      final db = await vaultFormDb(tester);
      await pumpVaultForms(tester, db, width: width, textScale: scale);
      await vMenu(tester, 'vault_manage');
      expect(find.byType(VaultSettingsScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing, reason: 'pushed');
      expect(vKey('vault_settings_balance_cash'), findsOneWidget);
      expect(find.text('₹5,00,000'), findsWidgets);
      expect(tester.takeException(), isNull);
      final before = db.batches.length;

      await vTap(tester, 'vault_settings_add_account');
      expectAdaptive(tester, 'vault_account_sheet', width);
      await vTap(tester, 'vault_account_save');
      expect(find.text('Enter a name.'), findsOneWidget);
      expect(db.batches, hasLength(before));
      await vType(tester, 'vault_account_name', 'hdfc current');
      expect(find.text('Name already used.'), findsOneWidget);
      await vTap(tester, 'vault_account_save');
      expect(db.batches, hasLength(before));

      await vType(tester, 'vault_account_name', 'SBI Savings');
      await vType(tester, 'vault_account_last4', '12');
      await vTap(tester, 'vault_account_save');
      expect(find.text('Enter exactly 4 digits.'), findsOneWidget);
      expect(db.batches, hasLength(before));
      await vType(tester, 'vault_account_last4', '0087');
      expect(find.text('Name already used.'), findsNothing);
      expect(find.text('Enter exactly 4 digits.'), findsNothing);
      await vTap(tester, 'vault_account_save');
      expect(db.batches, hasLength(before + 1));
      expect(db.batches.last.activity, hasLength(1));
      expect(vKey('vault_account_sheet'), findsNothing);
      expect(find.text('SBI Savings ··0087'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('edit: Cash can be renamed but has no account number; an '
      'unchanged edit writes nothing', (WidgetTester tester) async {
    final db = await vaultFormDb(tester);
    await pumpVaultForms(tester, db, location: _settings);
    final before = db.batches.length;
    await _menu(tester, cashAccountId, 'edit');
    expect(vKey('vault_account_last4'), findsNothing);
    await vTap(tester, 'vault_account_save');
    expect(db.batches, hasLength(before), reason: 'nothing changed');
    expect(vKey('vault_account_sheet'), findsNothing);

    await _menu(tester, cashAccountId, 'edit');
    await vType(tester, 'vault_account_name', 'Cash box');
    await vTap(tester, 'vault_account_save');
    expect(db.batches, hasLength(before + 1));
    expect(find.text('Cash box'), findsWidgets);
  });

  testWidgets('default bank: no change is blocked with a visible error; the '
      'note explains the re-attribution; one batch', (
    WidgetTester tester,
  ) async {
    final db = await vaultFormDb(tester, seed: _twoEmptyBanks);
    await pumpVaultForms(tester, db, location: _settings, width: 1024);
    final before = db.batches.length;
    await vTap(tester, 'vault_settings_default');
    expectAdaptive(tester, 'vault_default_sheet', 1024);
    await vTap(tester, 'vault_default_save');
    expect(find.text('This is already the default bank.'), findsOneWidget);
    expect(db.batches, hasLength(before));

    await vTap(tester, 'vault_default_$kHdfc');
    expect(find.text('This is already the default bank.'), findsNothing);
    expect(
      find.text(
        'Only new UPI and bank payments go to HDFC Current ··4521. Payments '
        'already recorded keep the account they were saved with. Older '
        'payments saved without an account (from before the Vault) always '
        'count in the current default bank, so they move to HDFC Current '
        '··4521. The total across accounts does not change.',
      ),
      findsOneWidget,
    );
    await vTap(tester, 'vault_default_save');
    expect(db.batches, hasLength(before + 1));
    expect(db.batches.last.activity, hasLength(1));
    final company = await tester.runAsync(() => db.raw(''));
    expect(company!['defaultBankAccountId'], kHdfc);
  });

  testWidgets('a row\'s Make default pre-selects that bank', (
    WidgetTester tester,
  ) async {
    final db = await vaultFormDb(tester, seed: _twoEmptyBanks);
    await pumpVaultForms(tester, db, location: _settings);
    await _menu(tester, 'x-3', 'makeDefault');
    await vTap(tester, 'vault_default_save');
    final company = await tester.runAsync(() => db.raw(''));
    expect(company!['defaultBankAccountId'], 'x-3');
  });

  testWidgets('archive: a balance above ₹0 is shown and blocks Save', (
    WidgetTester tester,
  ) async {
    final db = await vaultFormDb(tester);
    await pumpVaultForms(tester, db, location: _settings);
    await _menu(tester, kHdfc, 'archive');
    expect(vKey('vault_archive_balance_error'), findsOneWidget);
    expect(find.textContaining('has ₹20,00,000 today'), findsOneWidget);
    expect(vEnabled(tester, 'vault_archive_save'), isFalse);
  });

  for (final width in <double>[360, 1024]) {
    testWidgets('${width.toInt()}dp: archiving the default bank asks for '
        'the new default (error visible ⇔ save blocked) and moves it in the '
        'same batch', (WidgetTester tester) async {
      final db = await vaultFormDb(tester, seed: _twoEmptyBanks);
      await pumpVaultForms(tester, db, location: _settings, width: width);
      final before = db.batches.length;
      await _menu(tester, 'x-1', 'archive');
      expectAdaptive(tester, 'vault_archive_sheet', width);
      expect(vKey('vault_archive_balance_error'), findsNothing);
      expect(vKey('vault_archive_default_error'), findsOneWidget);
      expect(vEnabled(tester, 'vault_archive_save'), isFalse);

      await vTap(tester, 'vault_archive_default_x-3');
      expect(vKey('vault_archive_default_error'), findsNothing);
      expect(vEnabled(tester, 'vault_archive_save'), isTrue);
      await vTap(tester, 'vault_archive_save');
      expect(db.batches, hasLength(before + 1));
      final b = db.batches.last;
      expect(b.activity, hasLength(1));
      expect(b.paths, containsAll(<String>['', '/vaultAccounts/x-1']));
      final company = await tester.runAsync(() => db.raw(''));
      expect(company!['defaultBankAccountId'], 'x-3');
      expect(vKey('vault_settings_menu_x-1'), findsNothing, reason: 'archived');
    });
  }

  testWidgets('archiving the only bank (the default) says there will be no '
      'default and needs no choice', (WidgetTester tester) async {
    final db = await vaultFormDb(
      tester,
      seed: (VaultDb db) async {
        // Move HDFC's money to Cash so it can be archived.
        await vaultRepo(db, uuid: SeqIds('x')).recordTransfer(
          vault: await readVault(db),
          amount: rs(2000000),
          on: const CivilDate(2026, 12, 1),
          fromAccountId: kHdfc,
          toAccountId: cashAccountId,
          actor: kOwner,
        );
      },
    );
    await pumpVaultForms(tester, db, location: _settings);
    await _menu(tester, kHdfc, 'archive');
    expect(vKey('vault_archive_no_default'), findsOneWidget);
    expect(vEnabled(tester, 'vault_archive_save'), isTrue);
    await vTap(tester, 'vault_archive_save');
    final company = await tester.runAsync(() => db.raw(''));
    expect(company!['defaultBankAccountId'], isNull);
  });

  group('start date', () {
    Future<VaultDb> withApril10(WidgetTester tester) => vaultFormDb(
      tester,
      seed: (VaultDb db) async {
        await vaultRepo(db, uuid: SeqIds('x')).recordEntry(
          vault: await readVault(db),
          type: VaultEntryType.capitalAdded,
          amount: rs(1000),
          on: const CivilDate(2026, 4, 10),
          accountId: cashAccountId,
          actor: kOwner,
        );
      },
    );

    for (final width in <double>[360, 1024]) {
      testWidgets('${width.toInt()}dp: the blocker names the earliest entry '
          'and Save stays disabled; an allowed date saves one batch', (
        WidgetTester tester,
      ) async {
        final db = await withApril10(tester);
        await pumpVaultForms(tester, db, location: _settings, width: width);
        final before = db.batches.length;
        await vTap(tester, 'vault_settings_start');
        expectAdaptive(tester, 'vault_start_sheet', width);
        expect(find.text('Pick a different date.'), findsOneWidget);
        expect(vEnabled(tester, 'vault_start_save'), isFalse);

        await vPickDay(tester, 'vault_start_date', 15);
        expect(
          find.text(
            'Entries exist before 15 Apr 2026: reverse them first. The '
            'earliest is Capital added on 10 Apr 2026.',
          ),
          findsOneWidget,
        );
        expect(vEnabled(tester, 'vault_start_save'), isFalse);

        await vPickDay(tester, 'vault_start_date', 5);
        expect(find.textContaining('Entries exist before'), findsNothing);
        expect(vEnabled(tester, 'vault_start_save'), isTrue);
        await vTap(tester, 'vault_start_save');
        expect(db.batches, hasLength(before + 1));
        expect(db.batches.last.activity, hasLength(1));
        final s = await tester.runAsync(() => db.raw('vaultSettings/main'));
        expect(s!['startOn'], '2026-04-05');
      });
    }
  });

  group('correct opening capital', () {
    for (final width in <double>[360, 1024]) {
      testWidgets('${width.toInt()}dp: error visible ⇔ save blocked; the '
          'note warns about the start date; one batch reverses and '
          'replaces; afterwards a later start is still allowed', (
        WidgetTester tester,
      ) async {
        final db = await vaultFormDb(tester);
        await pumpVaultForms(
          tester,
          db,
          location: _settings,
          width: width,
          textScale: 1.3,
        );
        final before = db.batches.length;
        final cashOpening = (await tester.runAsync(
          () => readVault(db),
        ))!.entries.firstWhere((VaultEntry e) => e.accountId == cashAccountId);
        await vTap(tester, 'vault_settings_correct_${cashOpening.id}');
        expectAdaptive(tester, 'vault_correct_sheet', width);
        expect(tester.takeException(), isNull);
        expect(
          find.text(
            "The correction counts on the Vault start, 1 Apr 2026, and "
            "can't be undone. If the start date changes later, the corrected "
            'opening moves with it.',
          ),
          findsOneWidget,
        );

        await vTap(tester, 'vault_correct_save');
        expect(
          find.text(
            'Enter an amount above ₹0. To remove it, reverse the entry.',
          ),
          findsOneWidget,
        );
        expect(find.text('Add a reason.'), findsOneWidget);
        expect(db.batches, hasLength(before));

        await vType(tester, 'vault_correct_amount', '500000');
        expect(find.text('Enter a different amount.'), findsOneWidget);
        await vType(tester, 'vault_correct_amount', '450000');
        await vType(tester, 'vault_correct_reason', 'Typo at set-up');
        expect(find.text('Enter a different amount.'), findsNothing);
        expect(find.text('Add a reason.'), findsNothing);
        await vTap(tester, 'vault_correct_save');
        expect(db.batches, hasLength(before + 1));
        final b = db.batches.last;
        expect(b.activity, hasLength(1));
        expect(b.paths, contains('/vaultEntries/rev-${cashOpening.id}'));
        expect(
          b.paths.where((String p) => p.startsWith('/vaultEntries/')),
          hasLength(2),
        );
        expect(vKey('vault_correct_sheet'), findsNothing);
        expect(find.text('₹4,50,000'), findsWidgets);

        // The correction follows the start, so a later start is not
        // blocked by it (Sprint 3 Tester bugs 1 and 2).
        await vTap(tester, 'vault_settings_start');
        await vPickDay(tester, 'vault_start_date', 15);
        expect(find.textContaining('Entries exist before'), findsNothing);
        expect(vEnabled(tester, 'vault_start_save'), isTrue);
      });
    }
  });

  testWidgets('add category: error visible ⇔ save blocked; one batch; the '
      'new category is offered on Add entry', (WidgetTester tester) async {
    final db = await vaultFormDb(tester);
    await pumpVaultForms(tester, db, location: _settings);
    final before = db.batches.length;
    await vTap(tester, 'vault_settings_add_category');
    await vTap(tester, 'vault_category_save');
    expect(find.text('Enter a name.'), findsOneWidget);
    await vType(tester, 'vault_category_name', 'fuel');
    expect(find.text('Name already used.'), findsOneWidget);
    await vTap(tester, 'vault_category_save');
    expect(db.batches, hasLength(before));

    await vType(tester, 'vault_category_name', 'Vehicle repair');
    await vTap(tester, 'vault_category_save');
    expect(db.batches, hasLength(before + 1));
    expect(db.batches.last.activity, hasLength(1));
    expect(find.text('Vehicle repair'), findsOneWidget);
  });
}
