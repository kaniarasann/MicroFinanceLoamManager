import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/lender_interest.dart';
import 'package:nordic_ledger/domain/ledger/vault_ledger.dart';
import 'package:nordic_ledger/domain/ledger/vault_statement.dart';
import 'package:nordic_ledger/domain/ledger/xirr.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../ledger/ledger_fixtures.dart';
import 'vault_fixtures.dart';
import 'vault_statement_fixtures.dart';

const FinancialYear _fy = FinancialYear(2026);

Money _sum(Iterable<Money> m) => Money.sum(m);

/// Asserts that [s]'s figures are exactly `vaultYear`'s and that the rows
/// reconcile with them, per account and in total.
void _expectMatchesVaultYear(VaultStatement s, VaultYearSummary y) {
  expect(s.openingTotal, y.total.opening);
  expect(s.closingTotal, y.total.closing);
  expect(s.totalIn, y.total.totalIn);
  expect(s.totalOut, y.total.totalOut);
  for (final b in s.opening) {
    expect(b.amount, y.byAccount[b.accountId]!.opening, reason: b.accountId);
  }
  for (final b in s.closing) {
    expect(b.amount, y.byAccount[b.accountId]!.closing, reason: b.accountId);
  }
  expect(
    _sum(s.opening.map((VaultStatementBalance b) => b.amount)),
    y.total.opening,
  );
  expect(
    _sum(s.closing.map((VaultStatementBalance b) => b.amount)),
    y.total.closing,
  );
  for (final t in s.totals) {
    final byKind = t.isInflow ? y.total.inByKind : y.total.outByKind;
    expect(t.amount, byKind[t.kind], reason: t.label);
  }
  expect(
    _sum(<Money>[
      for (final t in s.totals)
        if (t.isInflow) t.amount,
    ]),
    y.total.totalIn,
  );
  expect(
    _sum(<Money>[
      for (final t in s.totals)
        if (!t.isInflow) t.amount,
    ]),
    y.total.totalOut,
  );
  // The rows are the in / out of the year: Σ in = total in, Σ out = total
  // out, and opening + in − out = closing for every account.
  expect(
    _sum(s.rows.map((VaultStatementRow r) => r.inAmount)),
    y.total.totalIn,
  );
  expect(
    _sum(s.rows.map((VaultStatementRow r) => r.outAmount)),
    y.total.totalOut,
  );
  for (final b in s.opening) {
    final rows = s.rows.where(
      (VaultStatementRow r) => r.accountId == b.accountId,
    );
    final close =
        b.amount +
        _sum(rows.map((VaultStatementRow r) => r.inAmount)) -
        _sum(rows.map((VaultStatementRow r) => r.outAmount));
    expect(close, y.byAccount[b.accountId]!.closing, reason: b.accountId);
  }
}

VaultStatementRow _row(VaultStatement s, String sourceId, String accountId) =>
    s.rows.singleWhere(
      (VaultStatementRow r) =>
          r.sourceId == sourceId && r.accountId == accountId,
    );

void main() {
  group('H-2 header', () {
    test('a mid-year start shows the start date as the period start', () {
      final s = StatementBook().build();
      final h = s.header;
      expect(h.companyName, 'Test Lending Co, Madurai');
      expect(h.fy, _fy);
      expect(h.fyLabel, 'FY 2026-27');
      expect(h.vaultStartOn, d(2026, 6, 15));
      expect(h.periodFrom, d(2026, 6, 15));
      expect(h.periodTo, d(2027, 1, 10));
      expect(h.startsMidYear, isTrue);
      expect(h.endsBeforeFyEnd, isTrue);
    });

    test('a full past year covers 1 Apr to 31 Mar', () {
      final s = StatementBook(
        start: d(2026, 4, 1),
        today: d(2027, 5, 20),
      ).build();
      expect(s.header.periodFrom, d(2026, 4, 1));
      expect(s.header.periodTo, d(2027, 3, 31));
      expect(s.header.startsMidYear, isFalse);
      expect(s.header.endsBeforeFyEnd, isFalse);
    });
  });

  group('H-2 totals equal vaultYear exactly', () {
    test('the start FY (opening = set-up capital)', () {
      final book = StatementBook();
      final s = book.build();
      final y = vaultYear(
        book.flows,
        _fy,
        book.start,
        book.today,
        accountIds: <String>[for (final a in book.accounts) a.id],
      );
      _expectMatchesVaultYear(s, y);
      expect(s.openingTotal, rs(2500000));
      expect(
        s.opening.map((VaultStatementBalance b) => (b.accountName, b.amount)),
        <(String, Money)>[('Cash', rs(500000)), ('HDFC', rs(2000000))],
      );
      // Opening capital is the opening balance, never a row.
      expect(
        s.rows.where(
          (VaultStatementRow r) => r.kind == VaultFlowKind.openingCapital,
        ),
        isEmpty,
      );
    });

    test('the next FY carries the closing forward and lists reversals of '
        'last year', () {
      final book = StatementBook(today: d(2027, 6, 30));
      final y26 = book.build();
      final s = book.build(fy: const FinancialYear(2027));
      final y = vaultYear(
        book.flows,
        const FinancialYear(2027),
        book.start,
        book.today,
        accountIds: <String>[for (final a in book.accounts) a.id],
      );
      _expectMatchesVaultYear(s, y);
      expect(s.openingTotal, y26.closingTotal);
      expect(s.rows, isEmpty);
      expect(s.totals, isEmpty);
      expect(s.header.startsMidYear, isFalse);
    });

    test('totals by type use the screen labels, ins then outs', () {
      final s = StatementBook().build();
      expect(
        s.totals.map(
          (VaultStatementTotal t) => (t.label, t.isInflow, t.amount),
        ),
        <(String, bool, Money)>[
          ('Capital added', true, rs(100000)),
          ('Lender money received', true, rs(200000)),
          ('Transfers in', true, rs(10000)),
          ('Vault reversals', true, rs(250)),
          ('Collections', true, rs(22000)),
          ('Lender interest paid', false, rs(3000)),
          ('Owner withdrawals', false, const Money(2000050)),
          ('Expenses', false, rs(750)),
          ('Transfers out', false, rs(10000)),
          ('Loans paid out', false, rs(100000)),
          ('Loan reversals', false, rs(11000)),
        ],
      );
    });
  });

  group('H-2 rows', () {
    final book = StatementBook();
    final s = book.build(
      namesByUid: const <String, String>{'uid-col': 'Suresh K.'},
    );

    test('oldest first, every counting entry and loan row', () {
      expect(s.rows.first.date, d(2026, 7, 1));
      for (var i = 1; i < s.rows.length; i++) {
        expect(s.rows[i].date.isBefore(s.rows[i - 1].date), isFalse);
      }
      // 9 Vault rows (the transfer as two legs, no opening) + 4 loan rows.
      expect(s.rows, hasLength(13));
    });

    test('a transfer is two legs naming the other account', () {
      final out = _row(s, 'e-xfer', 'cash');
      expect(out.typeLabel, 'Transfer out');
      expect(out.counterparty, 'To HDFC');
      expect(out.outAmount, rs(10000));
      expect(out.inAmount, Money.zero);
      final inLeg = _row(s, 'e-xfer', hdfc);
      expect(inLeg.typeLabel, 'Transfer in');
      expect(inLeg.counterparty, 'From Cash');
      expect(inLeg.inAmount, rs(10000));
      expect(inLeg.outAmount, Money.zero);
    });

    test('counterparties: lender, borrower + loan no, category, owner', () {
      expect(_row(s, 'e-lend', hdfc).counterparty, 'Ramesh Capital');
      expect(_row(s, 'e-int', hdfc).typeLabel, 'Lender interest paid');
      expect(_row(s, 'e-fuel', 'cash').counterparty, 'Fuel');
      expect(_row(s, 'e-tea', 'cash').counterparty, 'Office tea');
      expect(_row(s, 'e-cap', hdfc).counterparty, 'Owner');
      expect(_row(s, 'e-wd', 'cash').counterparty, 'Owner');
      final payout = _row(s, 'disb', 'cash');
      expect(payout.typeLabel, 'Loan paid out');
      expect(payout.counterparty, 'Borrower · Loan #01');
      expect(payout.outAmount, rs(100000));
      final upi = _row(s, 'p2', hdfc);
      expect(upi.typeLabel, 'Collection');
      expect(upi.accountName, 'HDFC');
    });

    test('notes are trimmed; recorded by uses the override, else the doc', () {
      final cap = _row(s, 'e-cap', hdfc);
      expect(cap.note, 'Top-up');
      expect(cap.recordedByName, 'Kani');
      expect(_row(s, 'e-wd', 'cash').note, '');
      expect(_row(s, 'p2', hdfc).recordedByName, 'Suresh K.');
      expect(book.build().rows.last.recordedByName, 'Suresh');
    });

    test('reversed and reversal rows are marked', () {
      final tea = _row(s, 'e-tea', 'cash');
      expect(tea.marker, VaultStatementMarker.reversed);
      final teaRev = _row(s, 'rev-e-tea', 'cash');
      expect(teaRev.marker, VaultStatementMarker.reversal);
      expect(teaRev.typeLabel, 'Reversal · Expense');
      expect(teaRev.counterparty, 'Office tea');
      expect(teaRev.note, 'Entered twice');
      expect(teaRev.inAmount, rs(250));

      expect(_row(s, 'p1', 'cash').marker, VaultStatementMarker.reversed);
      final loanRev = _row(s, 'rev-p1', 'cash');
      expect(loanRev.marker, VaultStatementMarker.reversal);
      expect(loanRev.typeLabel, 'Reversal · Collection');
      expect(loanRev.counterparty, 'Borrower · Loan #01');
      expect(loanRev.outAmount, rs(11000));

      expect(_row(s, 'e-fuel', 'cash').marker, VaultStatementMarker.none);
      expect(
        VaultStatementMarker.values.map((VaultStatementMarker m) => m.label),
        <String>['', 'Reversed', 'Reversal'],
      );
    });

    test('a reversed transfer: both reversal legs face the other way', () {
      final xfer = entry(
        VaultEntryType.transfer,
        rs(500),
        d(2026, 7, 1),
        id: 'x2',
        toAccountId: hdfc,
      );
      final flows = vaultFlows(
        settings: vaultSettings(d(2026, 4, 1)),
        accounts: book.accounts,
        entries: <VaultEntry>[xfer, reversalOf(xfer, d(2026, 7, 2))],
        loanTxs: const <LedgerTransaction>[],
        contractsById: const <String, Contract>{},
        defaultBankId: null,
      );
      final st = _statement(flows, start: d(2026, 4, 1));
      final back = _row(st, 'rev-x2', 'cash');
      expect(back.typeLabel, 'Reversal · Transfer in');
      expect(back.counterparty, 'From HDFC');
      expect(back.inAmount, rs(500));
      final away = _row(st, 'rev-x2', hdfc);
      expect(away.typeLabel, 'Reversal · Transfer out');
      expect(away.counterparty, 'To Cash');
    });
  });

  group('H-2 accounts', () {
    test('Cash first, banks by name; an idle archived bank is left out', () {
      final s = StatementBook().build();
      expect(s.closing.map((VaultStatementBalance b) => b.accountId), <String>[
        'cash',
        hdfc,
      ]);
    });

    test('an archived bank that moved money, and an id only the flows know, '
        'are listed', () {
      final flows = <VaultFlow>[
        _flow(VaultFlowKind.capitalAdded, 'old', rs(10), d(2026, 7, 1)),
        _flow(VaultFlowKind.capitalAdded, 'ghost', rs(20), d(2026, 7, 1)),
      ];
      final s = _statement(flows);
      expect(
        s.opening.map(
          (VaultStatementBalance b) => (b.accountId, b.accountName),
        ),
        <(String, String)>[
          ('cash', 'Cash'),
          (hdfc, 'HDFC'),
          ('old', 'Old bank'),
          ('ghost', 'Unknown account'),
        ],
      );
    });

    test('vaultAccountName: Cash without an account doc, unknown ids', () {
      expect(vaultAccountName('cash', const <VaultAccount>[]), 'Cash');
      expect(vaultAccountName('x', const <VaultAccount>[]), 'Unknown account');
    });

    test('vaultFlowKindLabel names every kind', () {
      for (final k in VaultFlowKind.values) {
        expect(vaultFlowKindLabel(k, inflow: true), isNotEmpty);
      }
      expect(
        vaultFlowKindLabel(VaultFlowKind.openingCapital, inflow: true),
        'Opening capital',
      );
    });
  });

  group('H-2 lender summary', () {
    test('outstanding, interest paid this FY and interest due at the period '
        'end', () {
      final book = StatementBook();
      final s = book.build();
      final state = replayLender(
        book.lender,
        book.entries,
        asOf: book.today,
        startOn: book.start,
      );
      final l = s.lenders.single;
      expect(l.lenderId, StatementBook.lenderId);
      expect(l.name, 'Ramesh Capital');
      expect(l.outstanding, rs(200000));
      expect(l.interestPaidInFy, rs(3000));
      expect(l.interestDue, state.interestDue);
      expect(l.interestDue.isPositive, isTrue);
      expect(s.lendersOutstanding, rs(200000));
      expect(s.lendersInterestPaidInFy, rs(3000));
      expect(s.lendersInterestDue, state.interestDue);
    });

    test('a past year replays to 31 Mar; lenders sorted by name', () {
      final book = StatementBook(today: d(2027, 6, 30));
      final other = book.lender.copyWith(
        id: 'l0',
        name: 'Anand',
        nameLower: 'anand',
      );
      final s = book.build(lenders: <VaultLender>[book.lender, other]);
      expect(s.lenders.map((VaultStatementLender l) => l.name), <String>[
        'Anand',
        'Ramesh Capital',
      ]);
      final atYearEnd = replayLender(
        book.lender,
        book.entries,
        asOf: d(2027, 3, 31),
        startOn: book.start,
      );
      expect(s.lenders.last.interestDue, atYearEnd.interestDue);
      expect(s.lenders.first.outstanding, Money.zero);
    });
  });

  test('H-2 both XIRR figures are carried as given', () {
    final s = StatementBook().build(
      lending: const XirrResult.ok(0.141),
      net: const XirrResult.noConvergence(),
    );
    expect(s.xirrLending, const XirrResult.ok(0.141));
    expect(s.xirrNet, const XirrResult.noConvergence());
  });

  group('defensive rows', () {
    test('a reversal whose original is unknown, and a reversal of a '
        'reversal, name nothing', () {
      final orphan = _flow(
        VaultFlowKind.vaultReversal,
        'cash',
        rs(5),
        d(2026, 7, 1),
        sourceId: 'r1',
        reverses: 'missing',
      );
      final rr = _flow(
        VaultFlowKind.vaultReversal,
        'cash',
        -rs(5),
        d(2026, 7, 2),
        sourceId: 'r2',
        reverses: 'r1',
      );
      final loanRev = _flow(
        VaultFlowKind.loanReversal,
        'cash',
        rs(5),
        d(2026, 7, 3),
        sourceId: 'r3',
      );
      final loanRr = _flow(
        VaultFlowKind.loanReversal,
        'cash',
        -rs(5),
        d(2026, 7, 4),
        sourceId: 'r4',
        reverses: 'r3',
      );
      final s = _statement(<VaultFlow>[orphan, rr, loanRev, loanRr]);
      expect(s.rows[0].typeLabel, 'Reversal');
      expect(s.rows[0].counterparty, '');
      expect(s.rows[0].recordedByName, '');
      expect(s.rows[1].typeLabel, 'Reversal · Entry');
      expect(s.rows[1].counterparty, '');
      expect(s.rows[3].typeLabel, 'Reversal · Entry');
      expect(s.rows[3].counterparty, '');
    });

    test('flows with no source doc, unknown lender or category', () {
      final s = _statement(<VaultFlow>[
        _flow(VaultFlowKind.capitalAdded, 'cash', rs(1), d(2026, 7, 1)),
        _flow(VaultFlowKind.transfer, 'cash', -rs(1), d(2026, 7, 1)),
        _flow(VaultFlowKind.loanCollection, 'cash', rs(1), d(2026, 7, 1)),
        _flow(VaultFlowKind.lenderReceived, 'cash', rs(1), d(2026, 7, 1)),
        _flow(VaultFlowKind.expense, 'cash', -rs(1), d(2026, 7, 1)),
        _flow(
          VaultFlowKind.expense,
          'cash',
          -rs(1),
          d(2026, 7, 1),
          entry: entry(
            VaultEntryType.expense,
            rs(1),
            d(2026, 7, 1),
            categoryId: 'gone',
          ),
        ),
      ]);
      expect(
        s.rows.map((VaultStatementRow r) => (r.typeLabel, r.counterparty)),
        <(String, String)>[
          ('Entry', 'Owner'),
          ('Transfer out', ''),
          ('Collection', ''),
          ('Entry', ''),
          ('Entry', ''),
          ('Expense', ''),
        ],
      );
    });

    test('a reversal of opening capital on the start stays in the opening', () {
      final open = entry(
        VaultEntryType.openingCapital,
        rs(100),
        d(2026, 4, 1),
        id: 'o1',
      );
      final flows = vaultFlows(
        settings: vaultSettings(d(2026, 6, 15)),
        accounts: const <VaultAccount>[],
        entries: <VaultEntry>[open, reversalOf(open, d(2026, 7, 1))],
        loanTxs: const <LedgerTransaction>[],
        contractsById: const <String, Contract>{},
        defaultBankId: null,
      );
      final s = _statement(flows);
      expect(s.rows, isEmpty);
      expect(s.openingTotal, Money.zero);
    });
  });
}

VaultStatement _statement(
  List<VaultFlow> flows, {
  CivilDate start = const CivilDate(2026, 6, 15),
}) {
  final book = StatementBook();
  return buildVaultStatement(
    companyName: 'Co',
    fy: _fy,
    startOn: start,
    today: book.today,
    flows: flows,
    accounts: book.accounts,
    entries: const <VaultEntry>[],
    lenders: const <VaultLender>[],
    categories: const <VaultCategory>[],
    xirrLending: const XirrResult.notEnoughData(),
    xirrNet: const XirrResult.notEnoughData(),
  );
}

VaultFlow _flow(
  VaultFlowKind kind,
  String accountId,
  Money signed,
  CivilDate date, {
  String sourceId = 's',
  String? reverses,
  VaultEntry? entry,
}) => VaultFlow(
  date: date,
  accountId: accountId,
  signed: signed,
  kind: kind,
  sourceId: sourceId,
  reverses: reverses,
  entry: entry,
);
