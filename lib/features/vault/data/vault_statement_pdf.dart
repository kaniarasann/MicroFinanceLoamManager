import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/export/pdf_theme.dart';
import '../../../core/money/inr_format.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/ledger/vault_statement.dart';
import '../../../domain/ledger/xirr.dart';
import '../../reports/data/pdf_report_renderer.dart' show PdfFontBytes;
import 'vault_statement_meta.dart';

// The Vault year statement as an A4 PDF (2026-12-17 run, Task 16; H-2 /
// H-3), on `PdfReportTheme` (the Reports PDF's print tokens).
//
// What the PDF prints is built first as plain text
// ([vaultStatementPdfContent]); the renderer only draws it, so tests read
// exactly what the file says. Amounts are `formatInr` (₹, Indian grouping)
// drawn with tabular figures; dates are tabular too. Long tables are drawn
// as consecutive tables of [vaultPdfChunkRows] rows (one `pw.Table`
// re-lays out every row on each page it spans), each repeating its header.
// Every cell wraps inside its column, so nothing is cut at any text scale.
// Pure Dart (no Flutter): runs in `compute`.

/// Rows per drawn table (H-3).
const int vaultPdfChunkRows = 120;

/// How a [VaultPdfRow] is drawn.
enum VaultPdfRowKind {
  /// A data row.
  body,

  /// The rest of the previous row's long note ([vaultPdfNoteChunk]), drawn
  /// like a data row.
  continuation,

  /// A total (shaded, semibold).
  total,
}

/// The most note characters one entry row holds. A `pw.Table` row cannot
/// break across pages, so a longer note goes on continuation rows below
/// it: every row fits on a page at 1.3×, and nothing is cut (H-3).
const int vaultPdfNoteChunk = 200;

/// [text] in pieces of at most [size] characters, broken after a space
/// where there is one.
List<String> vaultPdfNotePieces(String note, [int size = vaultPdfNoteChunk]) {
  // Line breaks (allowed by the rules, never typed in the app) become
  // spaces: splitting by length alone then bounds a row's height, so a row
  // always fits a page.
  final text = note.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.length <= size) return <String>[text];
  final pieces = <String>[];
  var rest = text;
  while (rest.length > size) {
    final space = rest.lastIndexOf(' ', size);
    final cut = space > size ~/ 2 ? space + 1 : size;
    pieces.add(rest.substring(0, cut).trimRight());
    rest = rest.substring(cut);
  }
  if (rest.isNotEmpty) pieces.add(rest);
  return pieces;
}

/// One table row as text. A cell may hold several lines ("\n").
final class VaultPdfRow {
  const VaultPdfRow(this.cells, {this.kind = VaultPdfRowKind.body});

  final List<String> cells;
  final VaultPdfRowKind kind;
}

/// A table as the PDF prints it.
final class VaultPdfTable {
  const VaultPdfTable({
    required this.headers,
    required this.flex,
    required this.rows,
    this.numeric = const <int>{},
    this.tabularStart = const <int>{},
  });

  final List<String> headers;
  final List<double> flex;
  final List<VaultPdfRow> rows;

  /// Amount columns: right-aligned, tabular figures.
  final Set<int> numeric;

  /// Left-aligned columns drawn with tabular figures (dates).
  final Set<int> tabularStart;

  /// The data rows only (no totals).
  Iterable<VaultPdfRow> get bodyRows =>
      rows.where((VaultPdfRow r) => r.kind == VaultPdfRowKind.body);

  /// The rows split into tables of at most [size] rows, each with the same
  /// headers (H-3).
  List<VaultPdfTable> chunks([int size = vaultPdfChunkRows]) {
    if (rows.length <= size) return <VaultPdfTable>[this];
    return <VaultPdfTable>[
      for (var i = 0; i < rows.length; i += size)
        VaultPdfTable(
          headers: headers,
          flex: flex,
          numeric: numeric,
          tabularStart: tabularStart,
          rows: rows.sublist(i, math.min(i + size, rows.length)),
        ),
    ];
  }
}

/// One summary figure box.
final class VaultPdfFigure {
  const VaultPdfFigure(this.label, this.value, this.caption);

  final String label;
  final String value;
  final String caption;
}

/// Everything the PDF prints, as text.
final class VaultStatementPdfContent {
  const VaultStatementPdfContent({
    required this.companyName,
    required this.title,
    required this.period,
    required this.generatedLine,
    required this.xirrNote,
    required this.figures,
    required this.balances,
    required this.totals,
    required this.entries,
    required this.lenders,
    required this.lendersAsOf,
  });

  final String companyName;

  /// "Vault statement · FY 2026-27".
  final String title;

  /// "Period 15 Jun 2026 (Vault start) to 10 Jan 2027 (to date)".
  final String period;

  /// "Generated … IST by …", or null without the exporter's meta.
  final String? generatedLine;

  /// [vaultXirrOfflineNote] when the XIRR came from the cache, else null.
  final String? xirrNote;

  /// Opening, money in, money out, closing, lending XIRR, net XIRR.
  final List<VaultPdfFigure> figures;

  /// Opening / in / out / closing per account, then all accounts.
  final VaultPdfTable balances;

  /// Money in and out by type, then the total. No body rows when nothing
  /// moved.
  final VaultPdfTable totals;

  /// Every entry and loan-money row, then the total.
  final VaultPdfTable entries;

  /// Per lender, then all lenders; null when there are no lenders.
  final VaultPdfTable? lenders;

  /// "As of 31 Mar 2027".
  final String lendersAsOf;
}

/// The column labels shared by the balances and entries tables.
const String vaultPdfMoneyIn = 'Money in';
const String vaultPdfMoneyOut = 'Money out';

/// A rate as "14.1%" / "−63.9%" (one decimal, U+2212), or "Not enough
/// data" (G-5): the screen's wording, Indian digit grouping included
/// ("1,23,456.7%").
String vaultPdfXirr(XirrResult r) {
  final rate = r.rate;
  if (!r.isOk || rate == null || !rate.isFinite) return 'Not enough data';
  final text = (rate * 100).abs().toStringAsFixed(1);
  final negative = rate < 0 && text != '0.0';
  return '${negative ? minusSign : ''}${groupIndianDecimal(text)}%';
}

/// The Type cell of an entry row: the type, and "Reversed" / "Reversal" on
/// a second line when the row is marked (H-2).
String vaultPdfTypeCell(VaultStatementRow r) =>
    r.marker == VaultStatementMarker.none
    ? r.typeLabel
    : '${r.typeLabel}\n${r.marker.label}';

String _amountOrBlank(Money m) => m.isZero ? '' : formatInr(m);

/// One entry row, plus continuation rows for a note over
/// [vaultPdfNoteChunk] characters.
List<VaultPdfRow> _entryRows(VaultStatementRow r) {
  final notes = vaultPdfNotePieces(r.note);
  return <VaultPdfRow>[
    VaultPdfRow(<String>[
      formatCivilDate(r.date),
      vaultPdfTypeCell(r),
      r.accountName,
      r.counterparty,
      notes.first,
      _amountOrBlank(r.inAmount),
      _amountOrBlank(r.outAmount),
      r.recordedByName,
    ]),
    for (final more in notes.skip(1))
      VaultPdfRow(<String>[
        '',
        '',
        '',
        '',
        more,
        '',
        '',
        '',
      ], kind: VaultPdfRowKind.continuation),
  ];
}

/// The PDF's text for [s] (with the exporter's [meta], when given).
VaultStatementPdfContent vaultStatementPdfContent(
  VaultStatement s, [
  VaultStatementMeta? meta,
]) {
  final h = s.header;
  final from = formatCivilDate(h.periodFrom);
  final to = formatCivilDate(h.periodTo);
  final period =
      'Period $from${h.startsMidYear ? ' (Vault start)' : ''} to '
      '$to${h.endsBeforeFyEnd ? ' (to date)' : ''}';
  final entryCount = s.rows.length;

  final balances = VaultPdfTable(
    headers: const <String>[
      'Account',
      'Opening',
      vaultPdfMoneyIn,
      vaultPdfMoneyOut,
      'Closing',
    ],
    flex: const <double>[4, 3, 3, 3, 3],
    numeric: const <int>{1, 2, 3, 4},
    rows: <VaultPdfRow>[
      for (var i = 0; i < s.opening.length; i++)
        VaultPdfRow(<String>[
          s.opening[i].accountName,
          formatInr(s.opening[i].amount),
          formatInr(
            s.summary.byAccount[s.opening[i].accountId]?.totalIn ?? Money.zero,
          ),
          formatInr(
            s.summary.byAccount[s.opening[i].accountId]?.totalOut ?? Money.zero,
          ),
          formatInr(s.closing[i].amount),
        ]),
      VaultPdfRow(<String>[
        'All accounts',
        formatInr(s.openingTotal),
        formatInr(s.totalIn),
        formatInr(s.totalOut),
        formatInr(s.closingTotal),
      ], kind: VaultPdfRowKind.total),
    ],
  );

  final totals = VaultPdfTable(
    headers: const <String>['Type', vaultPdfMoneyIn, vaultPdfMoneyOut],
    flex: const <double>[5, 3, 3],
    numeric: const <int>{1, 2},
    rows: <VaultPdfRow>[
      for (final t in s.totals)
        VaultPdfRow(<String>[
          t.label,
          if (t.isInflow) formatInr(t.amount) else '',
          if (t.isInflow) '' else formatInr(t.amount),
        ]),
      VaultPdfRow(<String>[
        'Total',
        formatInr(s.totalIn),
        formatInr(s.totalOut),
      ], kind: VaultPdfRowKind.total),
    ],
  );

  final entries = VaultPdfTable(
    headers: const <String>[
      'Date',
      'Type',
      'Account',
      'Counterparty',
      'Note',
      'In',
      'Out',
      'Recorded by',
    ],
    // Date wide enough for "20 Dec 2026" on one line, also at 1.3×.
    flex: const <double>[3.4, 2.6, 2.2, 2.8, 2.6, 3.2, 3.3, 3],
    numeric: const <int>{5, 6},
    tabularStart: const <int>{0},
    rows: <VaultPdfRow>[
      for (final r in s.rows) ..._entryRows(r),
      if (s.rows.isNotEmpty)
        VaultPdfRow(<String>[
          'Total',
          '$entryCount ${entryCount == 1 ? 'row' : 'rows'}',
          '',
          '',
          '',
          formatInr(s.totalIn),
          formatInr(s.totalOut),
          '',
        ], kind: VaultPdfRowKind.total),
    ],
  );

  final lenders = s.lenders.isEmpty
      ? null
      : VaultPdfTable(
          headers: const <String>[
            'Lender',
            'Outstanding',
            'Interest paid this FY',
            'Interest due',
          ],
          flex: const <double>[4, 3, 3, 3],
          numeric: const <int>{1, 2, 3},
          rows: <VaultPdfRow>[
            for (final l in s.lenders)
              VaultPdfRow(<String>[
                l.name,
                formatInr(l.outstanding),
                formatInr(l.interestPaidInFy),
                formatInr(l.interestDue),
              ]),
            VaultPdfRow(<String>[
              'All lenders',
              formatInr(s.lendersOutstanding),
              formatInr(s.lendersInterestPaidInFy),
              formatInr(s.lendersInterestDue),
            ], kind: VaultPdfRowKind.total),
          ],
        );

  return VaultStatementPdfContent(
    companyName: h.companyName,
    title: 'Vault statement · ${h.fyLabel}',
    period: period,
    generatedLine: meta?.generatedLine,
    xirrNote: meta == null || meta.xirrComplete ? null : vaultXirrOfflineNote,
    figures: <VaultPdfFigure>[
      VaultPdfFigure(
        'Opening balance',
        formatInr(s.openingTotal),
        'All accounts on $from',
      ),
      VaultPdfFigure(
        vaultPdfMoneyIn,
        formatInr(s.totalIn),
        '$entryCount ${entryCount == 1 ? 'row' : 'rows'} in the period',
      ),
      VaultPdfFigure(
        vaultPdfMoneyOut,
        formatInr(s.totalOut),
        'Reversals shown as rows',
      ),
      VaultPdfFigure(
        'Closing balance',
        formatInr(s.closingTotal),
        'All accounts on $to',
      ),
      VaultPdfFigure(
        'Lending XIRR',
        vaultPdfXirr(s.xirrLending),
        'Loans paid out and collected',
      ),
      VaultPdfFigure(
        'Net of funding XIRR',
        vaultPdfXirr(s.xirrNet),
        'After lender money and interest',
      ),
    ],
    balances: balances,
    totals: totals,
    entries: entries,
    lenders: lenders,
    lendersAsOf: 'As of $to',
  );
}

/// One render job (sendable to `compute`).
final class VaultPdfJob {
  const VaultPdfJob(this.statement, this.fonts, [this.meta]);

  final VaultStatement statement;
  final PdfFontBytes fonts;
  final VaultStatementMeta? meta;
}

/// Top-level entry point for `compute()`.
Future<Uint8List> renderVaultStatementPdfJob(VaultPdfJob job) =>
    renderVaultStatementPdf(job.statement, job.fonts, meta: job.meta);

/// Pages a 20,000-row statement needs, with room to spare: nothing is
/// ever cut (H-3).
const int vaultPdfMaxPages = 5000;

/// [s] as A4 PDF bytes. [textScale] multiplies every font size (tests
/// render at 1.3×); [compress] false keeps the page streams readable.
Future<Uint8List> renderVaultStatementPdf(
  VaultStatement s,
  PdfFontBytes fonts, {
  VaultStatementMeta? meta,
  double textScale = 1,
  bool compress = true,
}) {
  final t = PdfReportTheme(
    regular: pw.Font.ttf(ByteData.sublistView(fonts.regular)),
    semiBold: pw.Font.ttf(ByteData.sublistView(fonts.semiBold)),
    headline: pw.Font.ttf(ByteData.sublistView(fonts.headline)),
    regularDigitEm: widestDigitEm(fonts.regular),
    semiBoldDigitEm: widestDigitEm(fonts.semiBold),
    textScale: textScale,
  );
  final c = vaultStatementPdfContent(s, meta);
  final doc = pw.Document(
    compress: compress,
    title: 'Nordic Ledger ${c.title}',
    author: meta?.generatedBy,
    creator: 'Nordic Ledger',
    theme: pw.ThemeData.withFont(base: t.regular, bold: t.semiBold),
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(PdfReportTheme.margin),
      maxPages: vaultPdfMaxPages,
      footer: (pw.Context ctx) => _footer(t, ctx),
      build: (pw.Context ctx) => <pw.Widget>[
        _header(t, c),
        if (c.xirrNote != null) _note(t, c.xirrNote!),
        ..._figures(t, c.figures),
        ..._title(t, 'Balances by account', 'Opening to closing'),
        ..._tables(t, c.balances),
        ..._title(t, 'Totals by type'),
        if (c.totals.bodyRows.isEmpty)
          pw.Text('No money moved in this period.', style: t.muted)
        else
          ..._tables(t, c.totals),
        ..._title(t, 'Entries', 'Oldest first · transfers as two rows'),
        if (c.entries.rows.isEmpty)
          pw.Text('No entries in this period.', style: t.muted)
        else
          ..._tables(t, c.entries, dense: true),
        ..._title(t, 'Lenders', c.lendersAsOf),
        if (c.lenders == null)
          pw.Text('No capital lenders.', style: t.muted)
        else
          ..._tables(t, c.lenders!),
      ],
    ),
  );
  return doc.save();
}

pw.Widget _header(PdfReportTheme t, VaultStatementPdfContent c) => pw.Container(
  padding: const pw.EdgeInsets.only(bottom: PdfReportTheme.gapMd),
  margin: const pw.EdgeInsets.only(bottom: PdfReportTheme.gapLg),
  decoration: pw.BoxDecoration(
    border: pw.Border(
      bottom: pw.BorderSide(
        color: PdfReportTheme.primary,
        width: PdfReportTheme.rule,
      ),
    ),
  ),
  child: pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: <pw.Widget>[
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            pw.Text('Nordic Ledger', style: t.brand),
            pw.Text('Lending book & ledger management', style: t.muted),
            pw.SizedBox(height: PdfReportTheme.gapSm),
            pw.Text('Vault statement · Internal record', style: t.muted),
          ],
        ),
      ),
      pw.SizedBox(width: PdfReportTheme.gapMd),
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: <pw.Widget>[
            pw.Text(
              c.companyName,
              style: t.company,
              textAlign: pw.TextAlign.right,
            ),
            pw.Text(
              c.title,
              style: t.bodyStrong,
              textAlign: pw.TextAlign.right,
            ),
            pw.SizedBox(height: PdfReportTheme.gapXs),
            t.tabular(
              c.period,
              t.muted,
              t.regularDigitEm,
              alignEnd: true,
              wrap: true,
            ),
            if (c.generatedLine != null) ...<pw.Widget>[
              pw.SizedBox(height: PdfReportTheme.gapXs),
              t.tabular(
                c.generatedLine!,
                t.muted,
                t.regularDigitEm,
                alignEnd: true,
                wrap: true,
              ),
            ],
          ],
        ),
      ),
    ],
  ),
);

pw.Widget _note(PdfReportTheme t, String text) => pw.Container(
  width: double.infinity,
  margin: const pw.EdgeInsets.only(bottom: PdfReportTheme.gapMd),
  padding: const pw.EdgeInsets.all(PdfReportTheme.gapSm),
  decoration: pw.BoxDecoration(
    color: PdfReportTheme.upcomingTint,
    borderRadius: const pw.BorderRadius.all(
      pw.Radius.circular(PdfReportTheme.radius),
    ),
  ),
  child: pw.Text(text, style: t.bodyStrong),
);

pw.Widget _footer(PdfReportTheme t, pw.Context c) => pw.Container(
  margin: const pw.EdgeInsets.only(top: PdfReportTheme.gapMd),
  padding: const pw.EdgeInsets.only(top: PdfReportTheme.gapSm),
  decoration: pw.BoxDecoration(
    border: pw.Border(top: pw.BorderSide(color: PdfReportTheme.border)),
  ),
  child: pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: <pw.Widget>[
      pw.Text('Amounts in Indian rupees. Dates in IST.', style: t.muted),
      t.tabular(
        'Page ${c.pageNumber} of ${c.pagesCount}',
        t.bodyStrong,
        t.semiBoldDigitEm,
      ),
    ],
  ),
);

List<pw.Widget> _title(PdfReportTheme t, String title, [String? note]) =>
    <pw.Widget>[
      pw.SizedBox(height: PdfReportTheme.gapLg),
      pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: <pw.Widget>[
          pw.Text(title, style: t.sectionTitle),
          if (note != null)
            pw.Flexible(
              child: t.tabular(
                note,
                t.muted,
                t.regularDigitEm,
                alignEnd: true,
                wrap: true,
              ),
            ),
        ],
      ),
      pw.SizedBox(height: PdfReportTheme.gapSm),
    ];

List<pw.Widget> _figures(PdfReportTheme t, List<VaultPdfFigure> figures) {
  pw.Widget box(VaultPdfFigure f) => pw.Container(
    margin: const pw.EdgeInsets.all(PdfReportTheme.gapXs),
    padding: const pw.EdgeInsets.all(PdfReportTheme.gapMd),
    decoration: pw.BoxDecoration(
      color: PdfReportTheme.surface,
      border: pw.Border.fromBorderSide(
        pw.BorderSide(color: PdfReportTheme.border),
      ),
      borderRadius: const pw.BorderRadius.all(
        pw.Radius.circular(PdfReportTheme.radius),
      ),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.Text(f.label, style: t.muted),
        pw.SizedBox(height: PdfReportTheme.gapXs),
        _oneLine(
          t.tabular(
            f.value,
            t.figure.copyWith(color: PdfReportTheme.primary),
            t.semiBoldDigitEm,
          ),
          pw.Alignment.centerLeft,
        ),
        pw.SizedBox(height: PdfReportTheme.gapXs),
        t.tabular(f.caption, t.muted, t.regularDigitEm, wrap: true),
      ],
    ),
  );
  final boxes = <pw.Widget>[for (final f in figures) box(f)];
  return <pw.Widget>[
    pw.Table(
      columnWidths: const <int, pw.TableColumnWidth>{
        0: pw.FlexColumnWidth(),
        1: pw.FlexColumnWidth(),
        2: pw.FlexColumnWidth(),
      },
      children: <pw.TableRow>[
        for (var i = 0; i < boxes.length; i += 3)
          pw.TableRow(
            children: boxes.sublist(i, math.min(i + 3, boxes.length)),
          ),
      ],
    ),
  ];
}

/// [child] on one line: an amount is never split across lines. When it is
/// wider than its column (a big figure, or 1.3× text) it is scaled down to
/// fit instead.
pw.Widget _oneLine(pw.Widget child, pw.Alignment alignment) => pw.Align(
  alignment: alignment,
  child: pw.FittedBox(fit: pw.BoxFit.scaleDown, child: child),
);

/// [table] in chunks of [vaultPdfChunkRows].
List<pw.Widget> _tables(
  PdfReportTheme t,
  VaultPdfTable table, {
  bool dense = false,
}) => <pw.Widget>[
  for (final chunk in table.chunks()) _table(t, chunk, dense: dense),
];

/// One bordered table: the header repeats on every page; totals are shaded
/// and semibold; every cell wraps in its column (nothing is cut).
pw.Widget _table(PdfReportTheme t, VaultPdfTable table, {bool dense = false}) {
  pw.Widget cell(String text, int col, pw.TextStyle style, bool header) {
    final digits = style.font == t.semiBold
        ? t.semiBoldDigitEm
        : t.regularDigitEm;
    final isNumeric = table.numeric.contains(col);
    final content = text.isEmpty
        ? pw.SizedBox()
        : header
        ? _oneLine(
            pw.Text(text, style: style),
            isNumeric ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
          )
        : isNumeric
        ? _oneLine(t.tabular(text, style, digits), pw.Alignment.centerRight)
        : table.tabularStart.contains(col)
        ? t.tabular(text, style, digits, wrap: true)
        : pw.Text(text, style: style);
    return pw.Padding(
      padding: pw.EdgeInsets.symmetric(
        horizontal: dense ? PdfReportTheme.gapXs : PdfReportTheme.gapSm,
        vertical: PdfReportTheme.gapXs + 1,
      ),
      child: content,
    );
  }

  pw.TableRow row(
    List<String> cells,
    pw.TextStyle style, {
    bool header = false,
    PdfColor? fill,
  }) => pw.TableRow(
    repeat: header,
    decoration: fill == null ? null : pw.BoxDecoration(color: fill),
    children: <pw.Widget>[
      for (var i = 0; i < cells.length; i++) cell(cells[i], i, style, header),
    ],
  );

  return pw.Table(
    border: pw.TableBorder(
      top: pw.BorderSide(color: PdfReportTheme.border),
      bottom: pw.BorderSide(color: PdfReportTheme.border),
      left: pw.BorderSide(color: PdfReportTheme.border),
      right: pw.BorderSide(color: PdfReportTheme.border),
      horizontalInside: pw.BorderSide(color: PdfReportTheme.border),
    ),
    columnWidths: <int, pw.TableColumnWidth>{
      for (var i = 0; i < table.flex.length; i++)
        i: pw.FlexColumnWidth(table.flex[i]),
    },
    children: <pw.TableRow>[
      row(
        table.headers,
        t.tableHeader,
        header: true,
        fill: PdfReportTheme.pressed,
      ),
      for (final r in table.rows)
        switch (r.kind) {
          VaultPdfRowKind.body ||
          VaultPdfRowKind.continuation => row(r.cells, t.tableCell),
          VaultPdfRowKind.total => row(
            r.cells,
            t.tableTotal,
            fill: PdfReportTheme.pressed,
          ),
        },
    ],
  );
}
