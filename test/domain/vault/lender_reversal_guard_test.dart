// Sprint 5 review fix: reversing lender money received that later
// principal repayments rely on is blocked, so a lender's outstanding
// principal never goes below ₹0.
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/lender_interest.dart';
import 'package:nordic_ledger/domain/ledger/vault_validation.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../ledger/ledger_fixtures.dart';
import 'vault_fixtures.dart';

const String _id = 'lender-1';
const CivilDate _start = CivilDate(2026, 4, 1);
const CivilDate _today = CivilDate(2026, 8, 1);

VaultLender _lender({Money openingPrincipal = Money.zero}) => VaultLender(
  id: _id,
  name: 'Ramesh Capital',
  nameLower: 'ramesh capital',
  interestType: LenderInterestType.monthlyOnOutstanding,
  dueDay: 1,
  rates: <LenderRate>[const LenderRate(from: _start, rateBps: 150)],
  openingPrincipal: openingPrincipal,
  openingOriginal: Money.zero,
  activityId: 'act-lender',
  recordedBy: 'uid-owner',
  recordedByName: 'Kani',
  clientRecordedAt: vt0,
  deviceId: 'dev',
);

VaultEntry _lenderEntry(VaultEntryType type, int rupees, CivilDate on) =>
    entry(type, rs(rupees), on, accountId: hdfc, lenderId: _id);

List<ValidationErrorLike> _errs(
  VaultEntry original,
  List<VaultEntry> entries, {
  Iterable<VaultLender>? lenders,
}) => validateVaultReversal(
  original: original,
  entries: entries,
  on: _today,
  reason: 'Entered twice',
  startOn: _start,
  today: _today,
  lenders: lenders ?? <VaultLender>[_lender()],
).map((e) => (field: e.field, message: e.message)).toList();

typedef ValidationErrorLike = ({String field, String message});

void main() {
  final received = _lenderEntry(
    VaultEntryType.lenderReceived,
    100000,
    const CivilDate(2026, 5, 1),
  );
  final repaid = _lenderEntry(
    VaultEntryType.lenderPrincipalRepaid,
    60000,
    const CivilDate(2026, 6, 1),
  );

  group('overRepaid', () {
    test('false while repayments stay within what was borrowed', () {
      final s = replayLender(
        _lender(),
        <VaultEntry>[received, repaid],
        asOf: _today,
        startOn: _start,
      );
      expect(s.overRepaid, isFalse);
    });

    test('true when a repayment exceeds what was borrowed', () {
      final s = replayLender(
        _lender(),
        <VaultEntry>[repaid],
        asOf: _today,
        startOn: _start,
      );
      expect(s.overRepaid, isTrue);
    });

    test('same-day receipt and repayment is judged at the end of the day', () {
      const on = CivilDate(2026, 5, 1);
      final s = replayLender(
        _lender(),
        <VaultEntry>[
          _lenderEntry(VaultEntryType.lenderPrincipalRepaid, 50000, on),
          _lenderEntry(VaultEntryType.lenderReceived, 50000, on),
        ],
        asOf: _today,
        startOn: _start,
      );
      expect(s.overRepaid, isFalse);
    });
  });

  group('validateVaultReversal on lender money received', () {
    test('blocked when a later repayment relies on it', () {
      final errs = _errs(received, <VaultEntry>[received, repaid]);
      expect(
        errs.map((e) => e.message),
        contains(
          'Later principal repayments to Ramesh Capital would be more than '
          'was borrowed. Reverse those repayments first.',
        ),
      );
      expect(errs, hasLength(1));
    });

    test('allowed once the repayment is reversed first', () {
      final errs = _errs(received, <VaultEntry>[
        received,
        repaid,
        reversalOf(repaid, _today),
      ]);
      expect(errs, isEmpty);
    });

    test('allowed when opening principal still covers the repayment', () {
      final errs = _errs(
        received,
        <VaultEntry>[received, repaid],
        lenders: <VaultLender>[_lender(openingPrincipal: rs(60000))],
      );
      expect(errs, isEmpty);
    });

    test('allowed with no repayments', () {
      expect(_errs(received, <VaultEntry>[received]), isEmpty);
    });

    test('lenders not loaded yet: wait, never skip the check', () {
      final errs = _errs(received, <VaultEntry>[
        received,
      ], lenders: const <VaultLender>[]);
      expect(errs.map((e) => e.message), <String>[
        'Lender details are still loading. Try again in a moment.',
      ]);
    });

    test('other entry types are not checked', () {
      expect(_errs(repaid, <VaultEntry>[received, repaid]), isEmpty);
    });
  });
}
