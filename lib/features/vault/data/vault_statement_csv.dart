import 'dart:typed_data';

import '../../../core/export/csv_writer.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/ledger/financial_year.dart';
import '../../../domain/ledger/vault_statement.dart';
import '../../../domain/ledger/xirr.dart';
import 'vault_statement_meta.dart';

// The Vault year statement as CSV (2026-12-17 run, Task 15; H-2 / H-3).
// One table with one header row: the first column names the section, so
// the header facts, balances, entries, totals, lenders and XIRR all fit the
// same columns and an accountant can filter on "Entry". Amounts are plain
// rupees with 2 decimals, dates `yyyy-MM-dd`, UTF-8 with a BOM. Pure Dart:
// runs in an isolate.

/// The one header row.
const List<String> vaultStatementCsvHeader = <String>[
  'Section',
  'Date',
  'Type',
  'Account',
  'Counterparty',
  'Note',
  'In',
  'Out',
  'Amount',
  'Recorded by',
  'Marker',
];

/// The section names (first column).
abstract final class VaultCsvSection {
  static const String statement = 'Statement';
  static const String opening = 'Opening balance';
  static const String entry = 'Entry';
  static const String total = 'Total';
  static const String closing = 'Closing balance';
  static const String lender = 'Lender';
  static const String xirr = 'XIRR';
}

/// The label of the all-accounts / all-lenders lines.
const String vaultCsvAllAccounts = 'All accounts';
const String vaultCsvAllLenders = 'All lenders';

/// `NordicLedger_Vault_<company>_FY2026-27.<extension>`; the company name
/// keeps letters and digits only (runs of anything else become one `_`).
String vaultStatementFileName(
  String company,
  FinancialYear fy,
  String extension,
) {
  final safe = company
      .trim()
      .replaceAll(RegExp('[^A-Za-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final name = safe.isEmpty ? 'Company' : safe;
  return 'NordicLedger_Vault_${name}_${fy.compactLabel}.$extension';
}

/// The CSV rows of [s], header row first. With [meta] (the exporter's), a
/// "Generated" statement line follows the period, and an incomplete
/// (offline) XIRR adds a note line after the two rates.
List<List<String>> vaultStatementCsvRows(
  VaultStatement s, [
  VaultStatementMeta? meta,
]) {
  final h = s.header;
  List<String> line({
    required String section,
    CivilDate? date,
    String type = '',
    String account = '',
    String counterparty = '',
    String note = '',
    // A computed figure (XIRR), written as is: not user text.
    String? figure,
    Money? inAmount,
    Money? outAmount,
    Money? amount,
    String recordedBy = '',
    String marker = '',
  }) => <String>[
    section,
    date == null ? '' : csvDate(date),
    type,
    csvText(account),
    csvText(counterparty),
    figure ?? csvText(note),
    inAmount == null ? '' : csvRupees(inAmount),
    outAmount == null ? '' : csvRupees(outAmount),
    amount == null ? '' : csvRupees(amount),
    csvText(recordedBy),
    marker,
  ];

  return <List<String>>[
    vaultStatementCsvHeader,
    // ---- Header facts ----
    line(
      section: VaultCsvSection.statement,
      type: 'Company',
      note: h.companyName,
    ),
    line(
      section: VaultCsvSection.statement,
      type: 'Financial year',
      note: h.fyLabel,
    ),
    line(
      section: VaultCsvSection.statement,
      type: 'Period from',
      date: h.periodFrom,
      note: h.startsMidYear ? 'Vault start (mid-year)' : '',
    ),
    line(
      section: VaultCsvSection.statement,
      type: 'Period to',
      date: h.periodTo,
      note: h.endsBeforeFyEnd ? 'To date' : '',
    ),
    if (meta != null)
      line(
        section: VaultCsvSection.statement,
        type: 'Generated',
        note: meta.generatedText,
      ),
    // ---- Opening ----
    for (final b in s.opening)
      line(
        section: VaultCsvSection.opening,
        date: h.periodFrom,
        account: b.accountName,
        amount: b.amount,
      ),
    line(
      section: VaultCsvSection.opening,
      date: h.periodFrom,
      account: vaultCsvAllAccounts,
      amount: s.openingTotal,
    ),
    // ---- Entries ----
    for (final r in s.rows)
      line(
        section: VaultCsvSection.entry,
        date: r.date,
        type: r.typeLabel,
        account: r.accountName,
        counterparty: r.counterparty,
        note: r.note,
        inAmount: r.inAmount,
        outAmount: r.outAmount,
        recordedBy: r.recordedByName,
        marker: r.marker.label,
      ),
    // ---- Totals by type ----
    for (final t in s.totals)
      line(
        section: VaultCsvSection.total,
        type: t.label,
        inAmount: t.isInflow ? t.amount : null,
        outAmount: t.isInflow ? null : t.amount,
      ),
    line(
      section: VaultCsvSection.total,
      type: 'Total money in',
      inAmount: s.totalIn,
    ),
    line(
      section: VaultCsvSection.total,
      type: 'Total money out',
      outAmount: s.totalOut,
    ),
    // ---- Closing ----
    for (final b in s.closing)
      line(
        section: VaultCsvSection.closing,
        date: h.periodTo,
        account: b.accountName,
        amount: b.amount,
      ),
    line(
      section: VaultCsvSection.closing,
      date: h.periodTo,
      account: vaultCsvAllAccounts,
      amount: s.closingTotal,
    ),
    // ---- Lenders ----
    for (final l in s.lenders) ...<List<String>>[
      line(
        section: VaultCsvSection.lender,
        date: h.periodTo,
        type: 'Outstanding',
        counterparty: l.name,
        amount: l.outstanding,
      ),
      line(
        section: VaultCsvSection.lender,
        type: 'Interest paid this FY',
        counterparty: l.name,
        amount: l.interestPaidInFy,
      ),
      line(
        section: VaultCsvSection.lender,
        date: h.periodTo,
        type: 'Interest due',
        counterparty: l.name,
        amount: l.interestDue,
      ),
    ],
    if (s.lenders.isNotEmpty) ...<List<String>>[
      line(
        section: VaultCsvSection.lender,
        date: h.periodTo,
        type: 'Outstanding',
        counterparty: vaultCsvAllLenders,
        amount: s.lendersOutstanding,
      ),
      line(
        section: VaultCsvSection.lender,
        type: 'Interest paid this FY',
        counterparty: vaultCsvAllLenders,
        amount: s.lendersInterestPaidInFy,
      ),
      line(
        section: VaultCsvSection.lender,
        date: h.periodTo,
        type: 'Interest due',
        counterparty: vaultCsvAllLenders,
        amount: s.lendersInterestDue,
      ),
    ],
    // ---- XIRR ----
    line(
      section: VaultCsvSection.xirr,
      type: 'Lending XIRR',
      figure: csvXirr(s.xirrLending),
    ),
    line(
      section: VaultCsvSection.xirr,
      type: 'Net of funding XIRR',
      figure: csvXirr(s.xirrNet),
    ),
    if (meta != null && !meta.xirrComplete)
      line(
        section: VaultCsvSection.xirr,
        type: 'Note',
        figure: vaultXirrOfflineNote,
      ),
  ];
}

/// [s] as CSV bytes (UTF-8 with a BOM, CRLF, one header row).
Uint8List encodeVaultStatementCsv(
  VaultStatement s, [
  VaultStatementMeta? meta,
]) => encodeCsvBytes(vaultStatementCsvRows(s, meta));

/// "14.1%" / "-63.9%" (ASCII minus), as on the screen to one decimal, or
/// "Not enough data" when there is no rate (G-5).
String csvXirr(XirrResult r) {
  final rate = r.rate;
  if (!r.isOk || rate == null || !rate.isFinite) return 'Not enough data';
  final text = (rate * 100).abs().toStringAsFixed(1);
  final negative = rate < 0 && text != '0.0';
  return '${negative ? '-' : ''}$text%';
}
