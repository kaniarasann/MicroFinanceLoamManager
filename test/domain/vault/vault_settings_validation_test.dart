import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'vault_fixtures.dart';

const CivilDate _start = CivilDate(2026, 4, 1);
const CivilDate _today = CivilDate(2026, 12, 17);

List<String> _msgs(List<ValidationError> e) => <String>[
  for (final x in e) x.message,
];

void main() {
  group('validateVaultStartChange (A-3)', () {
    final opening = entry(
      VaultEntryType.openingCapital,
      const Money.fromRupees(500000),
      _start,
      id: 'open',
    );

    List<String> run(CivilDate newStart, List<VaultEntry> entries) => _msgs(
      validateVaultStartChange(
        current: _start,
        newStart: newStart,
        today: _today,
        entries: entries,
      ),
    );

    test('allowed: earlier, or later with only opening capital', () {
      expect(run(const CivilDate(2026, 1, 1), <VaultEntry>[opening]), isEmpty);
      expect(run(const CivilDate(2026, 9, 15), <VaultEntry>[opening]), isEmpty);
    });

    test('future and same date are refused', () {
      expect(run(_today.addDays(1), <VaultEntry>[]), <String>[
        'The start date cannot be in the future.',
      ]);
      expect(run(_start, <VaultEntry>[]), <String>['Pick a different date.']);
    });

    test('an entry before the new start names the earliest', () {
      final june = entry(
        VaultEntryType.capitalAdded,
        const Money.fromRupees(1000),
        const CivilDate(2026, 6, 1),
        id: 'june',
      );
      expect(
        run(const CivilDate(2026, 9, 15), <VaultEntry>[opening, june]),
        <String>[
          'Entries exist before 15 Sep 2026: reverse them first. The earliest '
              'is Capital added on 1 Jun 2026.',
        ],
      );
    });

    test('an opening correction (reversal of opening capital) never blocks: '
        'the start can move later or earlier', () {
      final rev = reversalOf(opening, _start);
      expect(
        run(const CivilDate(2026, 9, 15), <VaultEntry>[opening, rev]),
        isEmpty,
      );
      expect(
        run(const CivilDate(2026, 1, 1), <VaultEntry>[opening, rev]),
        isEmpty,
      );
    });

    test('openingCorrectionOn: the start, or the original date once the '
        'start has moved earlier', () {
      expect(openingCorrectionOn(opening, _start), _start);
      expect(
        openingCorrectionOn(opening, const CivilDate(2026, 1, 1)),
        opening.on,
      );
      expect(
        openingCorrectionOn(opening, const CivilDate(2026, 9, 1)),
        const CivilDate(2026, 9, 1),
      );
    });
  });

  group('validateVaultOpeningCorrection (A-3)', () {
    final opening = entry(
      VaultEntryType.openingCapital,
      const Money.fromRupees(500000),
      _start,
      id: 'open',
    );

    List<String> run(
      VaultEntry original, {
      Money? amount,
      String? reason = 'Typo',
      List<VaultEntry>? entries,
    }) => _msgs(
      validateVaultOpeningCorrection(
        original: original,
        entries: entries ?? <VaultEntry>[original],
        newAmount: amount,
        reason: reason,
        startOn: _start,
        today: _today,
      ),
    );

    test('valid', () {
      expect(run(opening, amount: const Money.fromRupees(450000)), isEmpty);
    });

    test('amount: missing, zero, unchanged', () {
      const zero = 'Enter an amount above ₹0. To remove it, reverse the entry.';
      expect(run(opening), <String>[zero]);
      expect(run(opening, amount: Money.zero), <String>[zero]);
      expect(run(opening, amount: const Money.fromRupees(500000)), <String>[
        'Enter a different amount.',
      ]);
    });

    test('reason required; already reversed; not an opening', () {
      expect(
        run(opening, amount: const Money.fromRupees(1), reason: ' '),
        <String>['Add a reason.'],
      );
      expect(
        run(
          opening,
          amount: const Money.fromRupees(1),
          entries: <VaultEntry>[opening, reversalOf(opening, _start)],
        ),
        <String>['Already reversed.'],
      );
      final capital = entry(
        VaultEntryType.capitalAdded,
        const Money.fromRupees(10),
        _start,
      );
      expect(run(capital, amount: const Money.fromRupees(1)), <String>[
        'Only an opening capital entry can be corrected here.',
      ]);
    });
  });
}
