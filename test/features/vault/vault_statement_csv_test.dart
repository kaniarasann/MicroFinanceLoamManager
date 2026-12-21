import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/export/csv_writer.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/vault_statement.dart';
import 'package:nordic_ledger/domain/ledger/xirr.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/vault/data/vault_statement_csv.dart';

import '../../domain/ledger/ledger_fixtures.dart';
import '../../domain/vault/vault_statement_fixtures.dart';

/// A small RFC 4180 reader for the assertions (CRLF records, quoted
/// fields with doubled quotes).
List<List<String>> _parse(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      row.add(field.toString());
      field.clear();
    } else if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') {
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = <String>[];
      i++;
    } else {
      field.write(c);
    }
  }
  return rows;
}

const int _section = 0;
const int _date = 1;
const int _type = 2;
const int _account = 3;
const int _party = 4;
const int _note = 5;
const int _in = 6;
const int _out = 7;
const int _amount = 8;
const int _by = 9;
const int _marker = 10;

final RegExp _rupees = RegExp(r'^-?\d+\.\d{2}$');
final RegExp _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

Money _m(String s) {
  final neg = s.startsWith('-');
  final parts = (neg ? s.substring(1) : s).split('.');
  final p = int.parse(parts[0]) * 100 + int.parse(parts[1]);
  return Money(neg ? -p : p);
}

void main() {
  final book = StatementBook();
  final statement = book.build(
    lending: const XirrResult.ok(0.141),
    net: const XirrResult.ok(-0.05),
  );
  final bytes = encodeVaultStatementCsv(statement);
  final text = utf8.decode(bytes.sublist(3));
  final rows = _parse(text);
  final body = rows.skip(1).toList();
  List<List<String>> section(String s) =>
      body.where((List<String> r) => r[_section] == s).toList();

  test('H-3 UTF-8 with a BOM, CRLF, exactly one header row', () {
    expect(bytes.sublist(0, 3), utf8Bom);
    expect(text.endsWith('\r\n'), isTrue);
    expect(rows.first, vaultStatementCsvHeader);
    expect(rows.where((List<String> r) => r.first == 'Section'), hasLength(1));
    for (final r in rows) {
      expect(r, hasLength(vaultStatementCsvHeader.length));
    }
  });

  test('H-3 amounts are plain rupees with 2 decimals; dates yyyy-MM-dd', () {
    for (final r in body) {
      for (final i in <int>[_in, _out, _amount]) {
        if (r[i].isNotEmpty) expect(r[i], matches(_rupees), reason: '$r');
      }
      if (r[_date].isNotEmpty) expect(r[_date], matches(_isoDate));
      expect(r.join(), isNot(contains('₹')));
    }
    final wd = section(
      VaultCsvSection.entry,
    ).singleWhere((List<String> r) => r[_type] == 'Owner withdrawal');
    expect(wd[_out], '20000.50');
    expect(wd[_in], '0.00');
  });

  test('H-2 header: company (quoted comma), FY, mid-year period', () {
    final h = section(VaultCsvSection.statement);
    expect(h[0][_type], 'Company');
    expect(h[0][_note], 'Test Lending Co, Madurai');
    expect(text, contains('"Test Lending Co, Madurai"'));
    expect(h[1][_note], 'FY 2026-27');
    expect(h[2][_type], 'Period from');
    expect(h[2][_date], '2026-06-15');
    expect(h[2][_note], 'Vault start (mid-year)');
    expect(h[3][_date], '2027-01-10');
    expect(h[3][_note], 'To date');

    final full = vaultStatementCsvRows(
      StatementBook(start: d(2026, 4, 1), today: d(2027, 5, 1)).build(),
    );
    final period = full.where(
      (List<String> r) => r[_type].startsWith('Period'),
    );
    expect(
      period.map((List<String> r) => (r[_date], r[_note])),
      <(String, String)>[('2026-04-01', ''), ('2027-03-31', '')],
    );
  });

  test('H-2 opening and closing per account, with the all-accounts line', () {
    final opening = section(VaultCsvSection.opening);
    expect(
      opening.map((List<String> r) => (r[_account], r[_amount])),
      <(String, String)>[
        ('Cash', '500000.00'),
        ('HDFC', '2000000.00'),
        (vaultCsvAllAccounts, '2500000.00'),
      ],
    );
    final closing = section(VaultCsvSection.closing);
    expect(closing.last[_account], vaultCsvAllAccounts);
    expect(_m(closing.last[_amount]), statement.closingTotal);
    for (final b in statement.closing) {
      final r = closing.singleWhere(
        (List<String> r) => r[_account] == b.accountName,
      );
      expect(_m(r[_amount]), b.amount);
      expect(r[_date], '2027-01-10');
    }
  });

  test('H-2 entry rows: every row with counterparty, note, recorder and '
      'marker; free text is defused', () {
    final entries = section(VaultCsvSection.entry);
    expect(entries, hasLength(statement.rows.length));
    final fuel = entries.singleWhere((List<String> r) => r[_party] == 'Fuel');
    expect(fuel[_note], "'=SUM(A1)");
    expect(fuel[_by], 'Kani');
    expect(fuel[_account], 'Cash');
    final rev = entries.singleWhere(
      (List<String> r) => r[_type] == 'Reversal · Collection',
    );
    expect(rev[_marker], 'Reversal');
    expect(rev[_party], 'Borrower · Loan #01');
    expect(rev[_by], 'Suresh');
    expect(
      entries.where((List<String> r) => r[_marker] == 'Reversed'),
      hasLength(2),
    );
    expect(
      entries.where((List<String> r) => r[_type].startsWith('Transfer')),
      hasLength(2),
    );
    // The CSV rows reconcile with the totals exactly.
    expect(
      Money.sum(entries.map((List<String> r) => _m(r[_in]))),
      statement.totalIn,
    );
    expect(
      Money.sum(entries.map((List<String> r) => _m(r[_out]))),
      statement.totalOut,
    );
  });

  test('H-2 totals by type equal the statement (= vaultYear)', () {
    final totals = section(VaultCsvSection.total);
    expect(totals, hasLength(statement.totals.length + 2));
    for (final t in statement.totals) {
      final r = totals.singleWhere(
        (List<String> r) =>
            r[_type] == t.label && (t.isInflow ? r[_in] : r[_out]).isNotEmpty,
      );
      expect(_m(t.isInflow ? r[_in] : r[_out]), t.amount);
    }
    expect(
      _m(
        totals.singleWhere(
          (List<String> r) => r[_type] == 'Total money in',
        )[_in],
      ),
      statement.summary.total.totalIn,
    );
    expect(
      _m(
        totals.singleWhere(
          (List<String> r) => r[_type] == 'Total money out',
        )[_out],
      ),
      statement.summary.total.totalOut,
    );
  });

  test('H-2 lender summary and both XIRR figures', () {
    final lenders = section(VaultCsvSection.lender);
    expect(
      lenders.map((List<String> r) => (r[_party], r[_type])),
      <(String, String)>[
        ('Ramesh Capital', 'Outstanding'),
        ('Ramesh Capital', 'Interest paid this FY'),
        ('Ramesh Capital', 'Interest due'),
        (vaultCsvAllLenders, 'Outstanding'),
        (vaultCsvAllLenders, 'Interest paid this FY'),
        (vaultCsvAllLenders, 'Interest due'),
      ],
    );
    expect(lenders[0][_amount], '200000.00');
    expect(lenders[1][_amount], '3000.00');
    expect(_m(lenders[2][_amount]), statement.lenders.single.interestDue);

    final x = section(VaultCsvSection.xirr);
    expect(x.map((List<String> r) => (r[_type], r[_note])), <(String, String)>[
      ('Lending XIRR', '14.1%'),
      ('Net of funding XIRR', '-5.0%'),
    ]);
  });

  test('no lenders: no lender lines; no rate: "Not enough data"', () {
    final csv = vaultStatementCsvRows(
      book.build(
        lenders: const <VaultLender>[],
        lending: const XirrResult.notEnoughData(),
        net: const XirrResult.noConvergence(),
      ),
    );
    expect(
      csv.where((List<String> r) => r[_section] == VaultCsvSection.lender),
      isEmpty,
    );
    expect(
      csv
          .where((List<String> r) => r[_section] == VaultCsvSection.xirr)
          .map((List<String> r) => r[_note]),
      <String>['Not enough data', 'Not enough data'],
    );
  });

  test('csvXirr: tiny negatives show no minus, non-finite has no rate', () {
    expect(csvXirr(const XirrResult.ok(-0.0001)), '0.0%');
    expect(csvXirr(const XirrResult.ok(double.infinity)), 'Not enough data');
    expect(csvXirr(const XirrResult.ok(1.2346)), '123.5%');
  });

  test('file name', () {
    expect(
      vaultStatementFileName(
        'Test Lending Co, Madurai',
        const FinancialYear(2026),
        'csv',
      ),
      'NordicLedger_Vault_Test_Lending_Co_Madurai_FY2026-27.csv',
    );
    expect(
      vaultStatementFileName(' ** ', const FinancialYear(2026), 'pdf'),
      'NordicLedger_Vault_Company_FY2026-27.pdf',
    );
  });

  test('the statement model is what the CSV prints (row order kept)', () {
    final entries = section(VaultCsvSection.entry);
    for (var i = 0; i < statement.rows.length; i++) {
      final VaultStatementRow r = statement.rows[i];
      expect(entries[i][_date], r.date.toString());
      expect(entries[i][_type], r.typeLabel);
    }
  });
}
