import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/inr_format.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/vault_ledger.dart';
import 'package:nordic_ledger/domain/ledger/vault_statement.dart';
import 'package:nordic_ledger/domain/ledger/xirr.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/reports/application/report_exporter.dart'
    show loadBundledPdfFonts;
import 'package:nordic_ledger/features/reports/data/pdf_report_renderer.dart'
    show PdfFontBytes;
import 'package:nordic_ledger/features/vault/application/vault_exporter.dart';
import 'package:nordic_ledger/features/vault/data/vault_statement_csv.dart';
import 'package:nordic_ledger/features/vault/data/vault_statement_meta.dart';
import 'package:nordic_ledger/features/vault/data/vault_statement_pdf.dart';

import '../../domain/ledger/ledger_fixtures.dart';
import '../../domain/vault/vault_fixtures.dart';
import '../../domain/vault/vault_statement_fixtures.dart';

int _pageCount(Uint8List pdf) =>
    RegExp(r'/Type\s*/Page(?![s\w])').allMatches(latin1.decode(pdf)).length;

final VaultStatementMeta _meta = VaultStatementMeta(
  generatedAt: DateTime(2027, 1, 10, 14, 30),
  generatedBy: 'Kani',
);

/// A full FY 2026-27 (start 1 Apr 2026, viewed 10 Apr 2027) with [loans]
/// loans: one payout and [payments] collections each, every 10th
/// collection reversed, and a few long-note expenses.
({
  List<VaultFlow> flows,
  List<VaultAccount> accounts,
  List<VaultEntry> entries,
  CivilDate start,
  CivilDate today,
})
_bigBook({int loans = 40, int payments = 12}) {
  const start = CivilDate(2026, 4, 1);
  const today = CivilDate(2027, 4, 10);
  final accounts = <VaultAccount>[
    vaultAccount('cash'),
    vaultAccount(hdfc, name: 'HDFC'),
  ];
  final longNote = List<String>.filled(30, 'reimbursed against bill').join(' ');
  final entries = <VaultEntry>[
    entry(VaultEntryType.openingCapital, rs(5000000), start, id: 'oc'),
    entry(
      VaultEntryType.openingCapital,
      rs(20000000),
      start,
      id: 'oh',
      accountId: hdfc,
    ),
    for (var i = 0; i < 5; i++)
      entry(
        VaultEntryType.expense,
        const Money(123456),
        CivilDate(2026, 5 + i, 3),
        id: 'exp-$i',
        categoryId: 'fuel',
        note: i == 4 ? 'X' * 200 : longNote,
      ),
  ];
  final txs = <LedgerTransaction>[];
  for (var l = 0; l < loans; l++) {
    final c = 'c$l';
    final out = CivilDate(2026, 4 + l % 6, 1 + l % 20);
    txs.add(tx(c, rs(100000), out, type: TxType.disbursement, id: '$c-out'));
    for (var p = 0; p < payments; p++) {
      final on = out.addDays(7 * (p + 1));
      if (on.isAfter(const CivilDate(2027, 3, 31))) break;
      final id = '$c-p$p';
      txs.add(
        tx(
          c,
          rs(9000),
          on,
          id: id,
          mode: PaymentMode.upi,
        ).copyWith(borrowerName: 'Borrower $l', loanNo: l + 1),
      );
      if (p % 10 == 9) {
        txs.add(
          tx(
            c,
            rs(9000),
            on.addDays(1),
            type: TxType.reversal,
            id: '$id-rev',
            reversesTxId: id,
            mode: PaymentMode.upi,
          ),
        );
      }
    }
  }
  final flows = vaultFlows(
    settings: vaultSettings(start),
    accounts: accounts,
    entries: entries,
    loanTxs: txs,
    contractsById: const <String, Contract>{},
    defaultBankId: hdfc,
  );
  return (
    flows: flows,
    accounts: accounts,
    entries: entries,
    start: start,
    today: today,
  );
}

VaultStatementSource _source(
  ({
    List<VaultFlow> flows,
    List<VaultAccount> accounts,
    List<VaultEntry> entries,
    CivilDate start,
    CivilDate today,
  })
  b, {
  VaultStatementMeta? meta,
}) => VaultStatementSource(
  companyName: 'Test Lending Co',
  fy: const FinancialYear(2026),
  startOn: b.start,
  today: b.today,
  flows: b.flows,
  accounts: b.accounts,
  entries: b.entries,
  lenders: const <VaultLender>[],
  categories: const <VaultCategory>[],
  xirrLending: const XirrResult.ok(0.182),
  xirrNet: const XirrResult.ok(-0.05),
  meta: meta ?? _meta,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late PdfFontBytes fonts;
  setUpAll(() async => fonts = await loadBundledPdfFonts());

  group('content (what the PDF prints)', () {
    final book = StatementBook();
    final s = book.build();
    final year = vaultYear(
      book.flows,
      const FinancialYear(2026),
      book.start,
      book.today,
      accountIds: <String>[for (final a in book.accounts) a.id],
    );
    final c = vaultStatementPdfContent(s, _meta);

    test('the totals equal vaultYear (the Vault screen) exactly', () {
      final all = c.balances.rows.last;
      expect(all.kind, VaultPdfRowKind.total);
      expect(all.cells, <String>[
        'All accounts',
        formatInr(year.total.opening),
        formatInr(year.total.totalIn),
        formatInr(year.total.totalOut),
        formatInr(year.total.closing),
      ]);
      // Per account.
      for (final r in c.balances.bodyRows) {
        final b = s.opening.firstWhere(
          (VaultStatementBalance x) => x.accountName == r.cells.first,
        );
        final f = year.byAccount[b.accountId]!;
        expect(r.cells.sublist(1), <String>[
          formatInr(f.opening),
          formatInr(f.totalIn),
          formatInr(f.totalOut),
          formatInr(f.closing),
        ]);
      }
      // By type: every non-zero kind of the screen, then the total.
      final byType = <String, List<String>>{
        for (final r in c.totals.bodyRows) r.cells.first: r.cells,
      };
      for (final MapEntry<VaultFlowKind, Money>(:key, :value)
          in year.total.inByKind.entries) {
        if (value.isZero) continue;
        expect(
          byType[vaultFlowKindLabel(key, inflow: true)]![1],
          formatInr(value),
        );
      }
      for (final MapEntry<VaultFlowKind, Money>(:key, :value)
          in year.total.outByKind.entries) {
        if (value.isZero) continue;
        expect(
          byType[vaultFlowKindLabel(key, inflow: false)]![2],
          formatInr(value),
        );
      }
      expect(c.totals.rows.last.cells, <String>[
        'Total',
        formatInr(year.total.totalIn),
        formatInr(year.total.totalOut),
      ]);
      // The figure boxes.
      expect(
        c.figures.map((VaultPdfFigure f) => f.value).take(4).toList(),
        <String>[
          formatInr(year.total.opening),
          formatInr(year.total.totalIn),
          formatInr(year.total.totalOut),
          formatInr(year.total.closing),
        ],
      );
    });

    test('the entries total is the sum of the rows and the screen total', () {
      Money col(int i) => Money.sum(<Money>[
        for (final r in s.rows) i == 5 ? r.inAmount : r.outAmount,
      ]);
      final total = c.entries.rows.last;
      expect(total.kind, VaultPdfRowKind.total);
      expect(total.cells[5], formatInr(col(5)));
      expect(total.cells[6], formatInr(col(6)));
      expect(total.cells[5], formatInr(year.total.totalIn));
      expect(total.cells[6], formatInr(year.total.totalOut));
      expect(c.entries.bodyRows.length, s.rows.length);
    });

    test('₹ Indian grouping, paise only when non-zero, blanks not ₹0', () {
      final withdrawal = c.entries.bodyRows.firstWhere(
        (VaultPdfRow r) => r.cells[6] == '₹20,000.50',
      );
      expect(withdrawal.cells[5], '');
      expect(c.balances.rows.last.cells[1], startsWith('₹'));
      expect(
        c.entries.bodyRows.any((VaultPdfRow r) => r.cells[5] == '₹2,00,000'),
        isTrue,
      );
    });

    test('reversed and reversal rows are marked on a second line', () {
      final marked = <String>[
        for (final r in c.entries.bodyRows)
          if (r.cells[1].contains('\n')) r.cells[1],
      ];
      expect(marked, contains('Expense\nReversed'));
      expect(marked.where((String m) => m.endsWith('\nReversal')), isNotEmpty);
      expect(marked.where((String m) => m.endsWith('\nReversed')).length, 2);
    });

    test('header: company, FY, mid-year period, generated line', () {
      expect(c.companyName, 'Test Lending Co, Madurai');
      expect(c.title, 'Vault statement · FY 2026-27');
      expect(
        c.period,
        'Period 15 Jun 2026 (Vault start) to 10 Jan 2027 (to date)',
      );
      expect(c.generatedLine, 'Generated 10 Jan 2027, 14:30 IST by Kani');
      expect(c.xirrNote, isNull);
      final past = vaultStatementPdfContent(
        book.build(today: const CivilDate(2027, 6, 1)),
      );
      expect(past.period, 'Period 15 Jun 2026 (Vault start) to 31 Mar 2027');
      expect(past.generatedLine, isNull);
    });

    test('lenders and both XIRR figures', () {
      final l = c.lenders!;
      expect(l.rows.first.cells.first, 'Ramesh Capital');
      expect(l.rows.last.cells, <String>[
        'All lenders',
        formatInr(s.lendersOutstanding),
        formatInr(s.lendersInterestPaidInFy),
        formatInr(s.lendersInterestDue),
      ]);
      expect(c.figures[4].value, '14.1%');
      expect(c.figures[5].value, 'Not enough data');
      expect(vaultPdfXirr(const XirrResult.ok(-0.639)), '−63.9%');
      expect(vaultStatementPdfContent(book.build(lenders: [])).lenders, isNull);
    });

    test('an offline XIRR carries the note in both files', () {
      const offline = 'XIRR worked out offline';
      final meta = VaultStatementMeta(
        generatedAt: DateTime(2027, 1, 10, 9, 5),
        generatedBy: '',
        xirrComplete: false,
      );
      expect(vaultStatementPdfContent(s, meta).xirrNote, startsWith(offline));
      expect(meta.generatedLine, 'Generated 10 Jan 2027, 09:05 IST');
      final rows = vaultStatementCsvRows(s, meta);
      expect(
        rows.where((List<String> r) => r[5].startsWith(offline)),
        hasLength(1),
      );
      expect(
        rows.where((List<String> r) => r[2] == 'Generated').single[5],
        '10 Jan 2027, 09:05 IST',
      );
      // Without meta the CSV is unchanged (Task 15's shape).
      expect(vaultStatementCsvRows(s).length, rows.length - 2);
    });
  });

  group('large books', () {
    test('entries split into 120-row chunks, each with the header', () {
      final b = _bigBook();
      final s = _source(b).build();
      expect(s.rows.length, greaterThan(400));
      final table = vaultStatementPdfContent(s).entries;
      final chunks = table.chunks();
      expect(chunks.length, (table.rows.length / vaultPdfChunkRows).ceil());
      for (final c in chunks) {
        expect(c.rows.length, lessThanOrEqualTo(vaultPdfChunkRows));
        expect(c.headers, table.headers);
      }
      expect(
        chunks.expand((VaultPdfTable c) => c.rows).length,
        table.rows.length,
      );
      expect(chunks.last.rows.last.kind, VaultPdfRowKind.total);
    });

    test('a long note goes on continuation rows; no text is lost', () {
      final s = _source(_bigBook(loans: 1, payments: 1)).build();
      final rows = vaultStatementPdfContent(s).entries.rows;
      final long = s.rows.firstWhere(
        (VaultStatementRow r) => r.sourceId == 'exp-0',
      );
      final i = rows.indexWhere(
        (VaultPdfRow r) =>
            r.kind == VaultPdfRowKind.body &&
            r.cells[4].isNotEmpty &&
            long.note.startsWith(r.cells[4]),
      );
      final pieces = <String>[rows[i].cells[4]];
      for (var j = i + 1; rows[j].kind == VaultPdfRowKind.continuation; j++) {
        expect(rows[j].cells.where((String c) => c.isNotEmpty), hasLength(1));
        pieces.add(rows[j].cells[4]);
      }
      expect(pieces.length, greaterThan(2));
      for (final p in pieces) {
        expect(p.length, lessThanOrEqualTo(vaultPdfNoteChunk));
      }
      expect(pieces.join(' '), long.note);
      expect(vaultPdfNotePieces('X' * 450), <String>[
        'X' * 200,
        'X' * 200,
        'X' * 50,
      ]);
    });

    test(
      'renders a 450+ row book on many pages, nothing cut at 1.3×',
      () async {
        final b = _bigBook();
        final s = _source(b).build();
        final normal = await renderVaultStatementPdf(
          s,
          fonts,
          meta: _meta,
          compress: false,
        );
        expect(latin1.decode(normal.sublist(0, 5)), '%PDF-');
        expect(_pageCount(normal), greaterThan(8));
        final scaled = await renderVaultStatementPdf(
          s,
          fonts,
          meta: _meta,
          textScale: 1.3,
          compress: false,
        );
        expect(_pageCount(scaled), greaterThanOrEqualTo(_pageCount(normal)));
      },
    );

    test('statement build for 500 loans / 20,000 txs is within budget', () {
      final b = _bigBook(loans: 500, payments: 40);
      expect(b.flows.length, greaterThan(20000));
      final watch = Stopwatch()..start();
      final s = _source(b).build();
      final content = vaultStatementPdfContent(s, _meta);
      final csv = encodeVaultStatementCsv(s, _meta);
      watch.stop();
      expect(content.entries.chunks().length, greaterThan(160));
      expect(csv, isNotEmpty);
      // NFR: < 3 s (the build runs in `compute`).
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    });
  });

  group('VaultExporter', () {
    test('PDF and CSV: file names, MIME types, bytes', () async {
      final shared = <String>[];
      final exporter = VaultExporter(
        share: (Uint8List bytes, String name, String mime) async {
          shared.add('$name|$mime|${bytes.length > 4}');
        },
        loadFonts: () async => fonts,
        run: runVaultExportJob,
      );
      final src = _source(_bigBook(loans: 3, payments: 3));
      expect(
        await exporter.export(src, VaultExportFormat.pdf),
        'NordicLedger_Vault_Test_Lending_Co_FY2026-27.pdf',
      );
      await exporter.export(src, VaultExportFormat.csv);
      expect(shared, <String>[
        'NordicLedger_Vault_Test_Lending_Co_FY2026-27.pdf|application/pdf|true',
        'NordicLedger_Vault_Test_Lending_Co_FY2026-27.csv|text/csv|true',
      ]);
      final pdf = await exporter.render(src, VaultExportFormat.pdf);
      expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-');
      final csv = utf8.decode(
        await exporter.render(src, VaultExportFormat.csv),
      );
      expect(csv, contains('Generated'));
    });

    test('the CSV does not load the fonts', () async {
      var loads = 0;
      final exporter = VaultExporter(
        share: (Uint8List b, String n, String m) async {},
        loadFonts: () async {
          loads++;
          return fonts;
        },
        run: runVaultExportJob,
      );
      await exporter.render(
        _source(_bigBook(loans: 1, payments: 1)),
        VaultExportFormat.csv,
      );
      expect(loads, 0);
    });
  });
}
