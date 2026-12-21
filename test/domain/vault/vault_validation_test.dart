import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

final DateTime _t = DateTime.utc(2026, 12, 17);
const CivilDate _start = CivilDate(2026, 4, 1);
const CivilDate _today = CivilDate(2026, 12, 17);

VaultAccount _acct(String id, String name, {bool archived = false}) =>
    VaultAccount(
      id: id,
      kind: id == 'cash' ? VaultAccountKind.cash : VaultAccountKind.bank,
      name: name,
      nameLower: name.toLowerCase(),
      archived: archived,
      activityId: 'a',
      recordedBy: 'u',
      recordedByName: 'R',
      clientRecordedAt: _t,
      deviceId: 'd',
    );

VaultCategory _cat(String id, String name) => VaultCategory(
  id: id,
  name: name,
  nameLower: name.toLowerCase(),
  activityId: 'a',
  recordedBy: 'u',
  recordedByName: 'R',
  clientRecordedAt: _t,
  deviceId: 'd',
);

VaultEntry _entry(String id, VaultEntryType type) => VaultEntry(
  id: id,
  type: type,
  amount: const Money.fromRupees(100),
  on: _start,
  accountId: 'cash',
  activityId: 'a',
  recordedBy: 'u',
  recordedByName: 'R',
  clientRecordedAt: _t,
  deviceId: 'd',
);

final List<VaultAccount> _accounts = <VaultAccount>[
  _acct('cash', 'Cash'),
  _acct('hdfc', 'HDFC'),
  _acct('old', 'Old bank', archived: true),
];

List<String> _msgs(List<ValidationError> e) => <String>[
  for (final x in e) x.message,
];

Money _rs(int r) => Money.fromRupees(r);

void main() {
  test('account name: required, ≤ 40, unique ignoring case (self skipped)', () {
    expect(_msgs(validateVaultAccountName(' ', _accounts)), <String>[
      'Enter a name.',
    ]);
    expect(
      _msgs(validateVaultAccountName('x' * 41, _accounts)).single,
      contains('40'),
    );
    expect(_msgs(validateVaultAccountName('old BANK', _accounts)), <String>[
      'Name already used.',
    ]);
    expect(
      validateVaultAccountName('HDFC', _accounts, exceptId: 'hdfc'),
      isEmpty,
    );
    expect(validateVaultAccountName('Axis', _accounts), isEmpty);
  });

  test('last 4, note, start', () {
    expect(validateLast4(null), isEmpty);
    expect(validateLast4(' '), isEmpty);
    expect(validateLast4('1234'), isEmpty);
    expect(validateLast4('12a4'), hasLength(1));
    expect(validateVaultNote(null), isEmpty);
    expect(validateVaultNote('x' * 200), isEmpty);
    expect(validateVaultNote('x' * 201), hasLength(1));
    expect(validateVaultStart(_today, _today), isEmpty);
    expect(validateVaultStart(_today.addDays(1), _today), hasLength(1));
  });

  test('set-up', () {
    List<String> run({
      CivilDate start = _start,
      int cash = 1,
      List<({String name, String? last4, Money opening})> banks =
          const <({String name, String? last4, Money opening})>[],
    }) => _msgs(
      validateVaultSetUp(
        startOn: start,
        today: _today,
        cashOpening: _rs(cash),
        banks: banks,
      ),
    );
    expect(run(), isEmpty);
    expect(run(cash: 0), <String>[
      'Enter an opening amount above ₹0 for at least one account.',
    ]);
    expect(
      run(
        cash: 0,
        banks: <({String name, String? last4, Money opening})>[
          (name: 'A', last4: null, opening: _rs(5)),
        ],
      ),
      isEmpty,
    );
    expect(run(cash: -1), <String>['Opening amounts cannot be below ₹0.']);
    expect(run(start: _today.addDays(1)), hasLength(1));
    expect(
      run(
        banks: <({String name, String? last4, Money opening})>[
          (name: '', last4: null, opening: _rs(0)),
          (name: 'x' * 41, last4: null, opening: _rs(0)),
          (name: 'A', last4: '1', opening: _rs(0)),
          (name: 'a', last4: null, opening: _rs(0)),
          (name: 'CASH', last4: null, opening: _rs(0)),
        ],
      ),
      <String>[
        'Give every bank account a name of 1–40 characters.',
        'Give every bank account a name of 1–40 characters.',
        'Enter exactly 4 digits.',
        'Name already used.',
        'Name already used.',
      ],
    );
    expect(
      run(
        banks: <({String name, String? last4, Money opening})>[
          for (var i = 0; i <= maxSetUpBanks; i++)
            (name: 'B$i', last4: null, opening: _rs(0)),
        ],
      ).single,
      contains('at most $maxSetUpBanks'),
    );
  });

  test('date window', () {
    expect(validateVaultDate(_start, startOn: _start, today: _today), isEmpty);
    expect(validateVaultDate(_today, startOn: _start, today: _today), isEmpty);
    expect(
      _msgs(
        validateVaultDate(_start.addDays(-1), startOn: _start, today: _today),
      ).single,
      'Pick a date on or after the Vault start, 1 Apr 2026.',
    );
    expect(
      _msgs(
        validateVaultDate(_today.addDays(1), startOn: _start, today: _today),
      ).single,
      'The date cannot be in the future.',
    );
  });

  group('entry', () {
    List<ValidationError> run({
      VaultEntryType type = VaultEntryType.capitalAdded,
      int amount = 100,
      String? accountId = 'cash',
      String? lenderId,
      String? lenderName,
      Money? outstanding,
      String? categoryId,
      String? note,
    }) => validateVaultEntry(
      type: type,
      amount: _rs(amount),
      on: _today,
      accountId: accountId,
      accounts: _accounts,
      startOn: _start,
      today: _today,
      lenderId: lenderId,
      lenderName: lenderName,
      lenderOutstanding: outstanding,
      categoryId: categoryId,
      categories: <VaultCategory>[_cat('c1', 'Diesel')],
      note: note,
    );

    test('valid entries of each regular type', () {
      expect(run(), isEmpty);
      expect(run(type: VaultEntryType.withdrawal, accountId: 'hdfc'), isEmpty);
      expect(run(type: VaultEntryType.expense, categoryId: 'fuel'), isEmpty);
      expect(run(type: VaultEntryType.expense, categoryId: 'c1'), isEmpty);
      expect(
        run(type: VaultEntryType.expense, categoryId: 'other', note: 'Tea'),
        isEmpty,
      );
      expect(run(type: VaultEntryType.lenderReceived, lenderId: 'l1'), isEmpty);
      expect(
        run(
          type: VaultEntryType.lenderPrincipalRepaid,
          lenderId: 'l1',
          amount: 100,
          outstanding: _rs(100),
        ),
        isEmpty,
      );
    });

    test('failures', () {
      for (final t in <VaultEntryType>[
        VaultEntryType.openingCapital,
        VaultEntryType.transfer,
        VaultEntryType.reversal,
      ]) {
        expect(_msgs(run(type: t)), <String>['Choose an entry type.']);
      }
      expect(_msgs(run(amount: 0)), <String>['Enter an amount above ₹0.']);
      expect(_msgs(run(accountId: null)), <String>['Choose an account.']);
      expect(_msgs(run(accountId: 'old')), <String>['Choose an account.']);
      expect(_msgs(run(type: VaultEntryType.lenderInterestPaid)), <String>[
        'Choose a lender.',
      ]);
      expect(
        _msgs(run(type: VaultEntryType.lenderInterestPaid, lenderId: '')),
        <String>['Choose a lender.'],
      );
      expect(
        _msgs(
          run(
            type: VaultEntryType.lenderPrincipalRepaid,
            lenderId: 'l1',
            lenderName: 'Ramesh',
            amount: 101,
            outstanding: _rs(100),
          ),
        ),
        <String>['More than the ₹100 outstanding to Ramesh.'],
      );
      expect(
        _msgs(
          run(
            type: VaultEntryType.lenderPrincipalRepaid,
            lenderId: 'l1',
            amount: 101,
            outstanding: _rs(100),
          ),
        ),
        <String>['More than the ₹100 outstanding to this lender.'],
      );
      expect(_msgs(run(type: VaultEntryType.expense)), <String>[
        'Choose a category.',
      ]);
      expect(
        _msgs(run(type: VaultEntryType.expense, categoryId: 'zz')),
        <String>['Choose a category.'],
      );
      expect(
        _msgs(
          run(type: VaultEntryType.expense, categoryId: 'other', note: ' '),
        ),
        <String>['Add a note for "Other".'],
      );
      expect(_msgs(run(note: 'x' * 201)).single, contains('200'));
    });
  });

  test('transfer', () {
    List<String> run({
      int amount = 5,
      String? from = 'cash',
      String? to = 'hdfc',
      String? note,
    }) => _msgs(
      validateVaultTransfer(
        amount: _rs(amount),
        on: _today,
        fromAccountId: from,
        toAccountId: to,
        accounts: _accounts,
        startOn: _start,
        today: _today,
        note: note,
      ),
    );
    expect(run(), isEmpty);
    expect(run(amount: 0), <String>['Enter an amount above ₹0.']);
    expect(run(from: 'old'), <String>['Choose an account.']);
    expect(run(to: null), <String>['Choose an account.']);
    expect(run(to: 'cash'), <String>['Choose a different account.']);
    expect(run(note: 'x' * 201), hasLength(1));
  });

  test('reversal', () {
    final fuel = _entry('e1', VaultEntryType.expense);
    final rev = _entry('rev-e1', VaultEntryType.reversal);
    List<String> run(
      VaultEntry original, {
      List<VaultEntry> entries = const <VaultEntry>[],
      String? reason = 'Twice',
      CivilDate on = _today,
    }) => _msgs(
      validateVaultReversal(
        original: original,
        entries: entries,
        on: on,
        reason: reason,
        startOn: _start,
        today: _today,
      ),
    );
    expect(run(fuel), isEmpty);
    expect(run(fuel, entries: <VaultEntry>[rev]), <String>[
      'Already reversed.',
    ]);
    expect(run(rev), <String>['A reversal cannot be reversed.']);
    expect(run(fuel, reason: null), <String>['Add a reason.']);
    expect(run(fuel, reason: 'x' * 201).single, contains('200'));
    // Before the Vault start, and so also before the original (dated on it).
    expect(run(fuel, on: _start.addDays(-1)), hasLength(2));
    // Never before the entry it reverses (C-4); the same day is fine.
    final june = fuel.copyWith(on: const CivilDate(2026, 6, 16));
    expect(run(june, on: const CivilDate(2026, 5, 1)), <String>[
      "A reversal can't be dated before the entry it reverses.",
    ]);
    expect(run(june, on: const CivilDate(2026, 6, 16)), isEmpty);
  });

  test('category name', () {
    final cats = <VaultCategory>[_cat('c1', 'Diesel')];
    expect(validateVaultCategoryName('Tea', cats), isEmpty);
    expect(_msgs(validateVaultCategoryName('', cats)), <String>[
      'Enter a name.',
    ]);
    expect(validateVaultCategoryName('x' * 31, cats), hasLength(1));
    expect(_msgs(validateVaultCategoryName('diesel', cats)), <String>[
      'Name already used.',
    ]);
    expect(_msgs(validateVaultCategoryName('BANK CHARGES', cats)), <String>[
      'Name already used.',
    ]);
  });
}
