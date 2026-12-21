import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/vault_accounts.dart';
import 'package:nordic_ledger/domain/models/models.dart';

LedgerTransaction _tx(TxType type, {PaymentMode? mode, String? accountId}) =>
    LedgerTransaction(
      id: 't',
      contractId: 'c',
      borrowerId: 'b',
      borrowerName: 'B',
      loanNo: 1,
      type: type,
      amount: const Money.fromRupees(100),
      paidOn: const CivilDate(2026, 5, 1),
      mode: mode,
      accountId: accountId,
      recordedBy: 'u',
      recordedByName: 'U',
      clientRecordedAt: DateTime.utc(2026, 5, 1),
      deviceId: 'dev',
    );

void main() {
  test('cash id and presets (C-2)', () {
    expect(cashAccountId, 'cash');
    expect(
      presetExpenseCategories.map((ExpenseCategoryPreset p) => p.id),
      <String>[
        'fuel',
        'salary',
        'rent',
        'phone',
        'travel',
        'bankCharges',
        'stationery',
        'other',
      ],
    );
    expect(
      presetExpenseCategories.map((ExpenseCategoryPreset p) => p.name),
      <String>[
        'Fuel',
        'Salary',
        'Rent',
        'Phone & internet',
        'Travel',
        'Bank charges',
        'Stationery',
        'Other',
      ],
    );
    expect(presetExpenseCategory('rent')!.name, 'Rent');
    expect(presetExpenseCategory(otherCategoryId)!.name, 'Other');
    expect(presetExpenseCategory('custom-uuid'), isNull);
  });

  group('defaultAccountFor (E-1, E-2, Gate 1)', () {
    test('null before the Vault exists', () {
      for (final t in TxType.values) {
        expect(
          defaultAccountFor(
            vaultEnabled: false,
            defaultBankId: 'hdfc',
            type: t,
            mode: PaymentMode.upi,
          ),
          isNull,
        );
      }
    });

    test('null for types that never carry an account', () {
      for (final t in <TxType>[
        TxType.reversal,
        TxType.waiver,
        TxType.reschedule,
        TxType.rolloverSettlement,
      ]) {
        expect(
          defaultAccountFor(
            vaultEnabled: true,
            defaultBankId: 'hdfc',
            type: t,
            mode: PaymentMode.cash,
          ),
          isNull,
          reason: t.name,
        );
      }
    });

    final table = <(TxType, PaymentMode?, String?, String)>[
      (TxType.disbursement, null, 'hdfc', 'cash'),
      (TxType.disbursement, PaymentMode.upi, 'hdfc', 'cash'),
      (TxType.payment, PaymentMode.cash, 'hdfc', 'cash'),
      (TxType.payment, null, 'hdfc', 'cash'),
      (TxType.payment, PaymentMode.upi, 'hdfc', 'hdfc'),
      (TxType.payment, PaymentMode.bank, 'hdfc', 'hdfc'),
      (TxType.payment, PaymentMode.upi, null, 'cash'),
      (TxType.payment, PaymentMode.bank, null, 'cash'),
    ];
    for (final (type, mode, bank, want) in table) {
      test(
        '${type.name} / ${mode?.name ?? 'no mode'} / bank $bank → $want',
        () {
          expect(
            defaultAccountFor(
              vaultEnabled: true,
              defaultBankId: bank,
              type: type,
              mode: mode,
            ),
            want,
          );
        },
      );
    }
  });

  group('resolveTxAccount: the E-3 fallback table', () {
    const known = <String>{'cash', 'hdfc', 'sbi'};
    // (type, mode, stamped accountId, current default, expected)
    final table = <(TxType, PaymentMode?, String?, String?, String)>[
      // Stamped and known: the stamp wins.
      (TxType.payment, PaymentMode.upi, 'sbi', 'hdfc', 'sbi'),
      (TxType.payment, PaymentMode.cash, 'hdfc', 'hdfc', 'hdfc'),
      (TxType.disbursement, null, 'hdfc', 'hdfc', 'hdfc'),
      (TxType.payment, PaymentMode.upi, 'cash', 'hdfc', 'cash'),
      // No stamp.
      (TxType.payment, PaymentMode.cash, null, 'hdfc', 'cash'),
      (TxType.payment, PaymentMode.upi, null, 'hdfc', 'hdfc'),
      (TxType.payment, PaymentMode.bank, null, 'hdfc', 'hdfc'),
      (TxType.payment, PaymentMode.upi, null, null, 'cash'),
      (TxType.payment, PaymentMode.bank, null, null, 'cash'),
      (TxType.payment, null, null, 'hdfc', 'cash'),
      (TxType.disbursement, null, null, 'hdfc', 'cash'),
      // The default bank re-attributes unstamped UPI (Gate 1).
      (TxType.payment, PaymentMode.upi, null, 'sbi', 'sbi'),
      // Unknown stamped id falls back the same way.
      (TxType.payment, PaymentMode.upi, 'gone', 'hdfc', 'hdfc'),
      (TxType.payment, PaymentMode.cash, 'gone', 'hdfc', 'cash'),
      (TxType.disbursement, null, 'gone', 'hdfc', 'cash'),
      // Unknown default bank → Cash.
      (TxType.payment, PaymentMode.upi, null, 'gone', 'cash'),
    ];
    for (final (type, mode, stamped, bank, want) in table) {
      test('${type.name} / ${mode?.name ?? 'no mode'} / stamped $stamped / '
          'default $bank → $want', () {
        expect(
          resolveTxAccount(
            _tx(type, mode: mode, accountId: stamped),
            defaultBankId: bank,
            accountIds: known,
          ),
          want,
        );
      });
    }

    test('Cash is known even before the account list loads', () {
      expect(
        resolveTxAccount(
          _tx(TxType.payment, mode: PaymentMode.upi, accountId: 'cash'),
          defaultBankId: null,
          accountIds: const <String>{},
        ),
        'cash',
      );
    });
  });
}
