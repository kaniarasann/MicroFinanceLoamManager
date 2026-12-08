import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/money/inr_format.dart';
import '../../../core/money/money.dart';
import '../../../core/export/pdf_theme.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/reports/report_model.dart';
import '../../contracts/application/loan_label.dart';
import 'report_format.dart';

/// The static font files the PDF embeds (the `pdf` package cannot select
/// weights from the app's variable fonts). All contain U+20B9 `₹`.
abstract final class PdfFontAssets {
  static const String interRegular = 'assets/fonts/pdf/Inter-Regular.ttf';
  static const String interSemiBold = 'assets/fonts/pdf/Inter-SemiBold.ttf';
  static const String jakartaBold = 'assets/fonts/pdf/PlusJakartaSans-Bold.ttf';

  static const List<String> all = <String>[
    interRegular,
    interSemiBold,
    jakartaBold,
  ];
}

/// Raw font bytes for one render (sendable to an isolate).
final class PdfFontBytes {
  const PdfFontBytes({
    required this.regular,
    required this.semiBold,
    required this.headline,
  });

  /// Inter Regular: body text and amounts.
  final Uint8List regular;

  /// Inter SemiBold: labels, headers and totals.
  final Uint8List semiBold;

  /// Plus Jakarta Sans Bold: headlines and large figures.
  final Uint8List headline;
}

/// One render job: the model and the fonts (for `compute`).
final class PdfRenderJob {
  const PdfRenderJob(this.model, this.fonts);

  final ReportModel model;
  final PdfFontBytes fonts;
}

/// Top-level entry point for `compute()`.
Future<Uint8List> renderReportPdf(PdfRenderJob job) =>
    const PdfReportRenderer().render(job.model, job.fonts);

/// Renders a [ReportModel] as an A4 PDF (Sprint 9d, Stitch "Monthly
/// Ledger Activity Report (A4 Printable)").
///
/// Header (brand, company, range, generated at / by), the summary boxes,
/// then one table per included section, and "Page x of y" in the footer.
/// Collections appear by mode and by day; the itemised entries are in the
/// Excel file only, which keeps the PDF short.
class PdfReportRenderer {
  const PdfReportRenderer();

  /// Pages a 3,000-row report needs, with room to spare.
  static const int maxPages = 1000;

  Future<Uint8List> render(ReportModel m, PdfFontBytes fonts) {
    final t = PdfReportTheme(
      regular: pw.Font.ttf(ByteData.sublistView(fonts.regular)),
      semiBold: pw.Font.ttf(ByteData.sublistView(fonts.semiBold)),
      headline: pw.Font.ttf(ByteData.sublistView(fonts.headline)),
      regularDigitEm: widestDigitEm(fonts.regular),
      semiBoldDigitEm: widestDigitEm(fonts.semiBold),
    );
    final doc = pw.Document(
      title: 'Nordic Ledger report ${m.range.from} to ${m.range.to}',
      author: m.meta.generatedBy,
      creator: 'Nordic Ledger',
      theme: pw.ThemeData.withFont(base: t.regular, bold: t.semiBold),
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(PdfReportTheme.margin),
        maxPages: maxPages,
        footer: (pw.Context c) => _footer(t, c),
        build: (pw.Context c) => <pw.Widget>[
          _header(t, m),
          if (!m.complete) _incompleteBanner(t),
          ..._summary(t, m),
          if (m.includes(ReportSection.collections)) ..._collections(t, m),
          if (m.includes(ReportSection.loansCreated)) ..._loansCreated(t, m),
          if (m.includes(ReportSection.disbursements)) ..._disbursements(t, m),
          if (m.includes(ReportSection.rollovers)) ..._rollovers(t, m),
          if (m.includes(ReportSection.cancelled)) ..._cancelled(t, m),
          if (m.overdue != null) ..._overdue(t, m.overdue!),
        ],
      ),
    );
    return doc.save();
  }

  // ------------------------------------------------------------ chrome

  pw.Widget _header(PdfReportTheme t, ReportModel m) => pw.Container(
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
        _brandMark(),
        pw.SizedBox(width: PdfReportTheme.gapSm),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Text('Nordic Ledger', style: t.brand),
              pw.Text('Lending book & ledger management', style: t.muted),
              pw.SizedBox(height: PdfReportTheme.gapSm),
              pw.Text('Ledger export · Internal record', style: t.muted),
            ],
          ),
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: <pw.Widget>[
            pw.Text(m.meta.companyName, style: t.company),
            pw.Text('Activity report · ${m.range.label}', style: t.bodyStrong),
            pw.SizedBox(height: PdfReportTheme.gapSm),
            pw.Text(generatedLine(m.meta), style: t.muted),
          ],
        ),
      ],
    ),
  );

  pw.Widget _brandMark() => pw.Container(
    width: PdfReportTheme.brandSize,
    height: PdfReportTheme.brandSize,
    padding: const pw.EdgeInsets.symmetric(
      horizontal: PdfReportTheme.brandSize * 0.24,
      vertical: PdfReportTheme.brandSize * 0.26,
    ),
    decoration: pw.BoxDecoration(
      color: PdfReportTheme.primary,
      borderRadius: const pw.BorderRadius.all(
        pw.Radius.circular(PdfReportTheme.radius),
      ),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: <pw.Widget>[
        for (final w in <double>[0.52, 0.40, 0.28])
          pw.Container(
            width: PdfReportTheme.brandSize * w,
            height: PdfReportTheme.brandSize * 0.08,
            decoration: pw.BoxDecoration(
              color: PdfReportTheme.surface,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(1)),
            ),
          ),
      ],
    ),
  );

  pw.Widget _incompleteBanner(PdfReportTheme t) => pw.Container(
    width: double.infinity,
    margin: const pw.EdgeInsets.only(bottom: PdfReportTheme.gapMd),
    padding: const pw.EdgeInsets.all(PdfReportTheme.gapSm),
    decoration: pw.BoxDecoration(
      color: PdfReportTheme.upcomingTint,
      borderRadius: const pw.BorderRadius.all(
        pw.Radius.circular(PdfReportTheme.radius),
      ),
    ),
    child: pw.Text(ReportModel.incompleteNotice, style: t.bodyStrong),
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
        pw.Text('Page ${c.pageNumber} of ${c.pagesCount}', style: t.bodyStrong),
      ],
    ),
  );

  List<pw.Widget> _sectionTitle(
    PdfReportTheme t,
    String title, [
    String? note,
  ]) => <pw.Widget>[
    pw.SizedBox(height: PdfReportTheme.gapLg),
    pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        pw.Text(title, style: t.sectionTitle),
        if (note != null) pw.Text(note, style: t.muted),
      ],
    ),
    pw.SizedBox(height: PdfReportTheme.gapSm),
  ];

  // ------------------------------------------------------------ summary

  List<pw.Widget> _summary(PdfReportTheme t, ReportModel m) {
    final s = m.summary;
    final boxes = <pw.Widget>[
      for (final h in reportHeadlines(m))
        _box(
          t,
          h.label,
          h.value,
          h.caption,
          valueColor: switch (h.tone) {
            HeadlineTone.neutral => null,
            HeadlineTone.collected => PdfReportTheme.collected,
            HeadlineTone.cancelled => PdfReportTheme.overdue,
          },
        ),
    ];
    return <pw.Widget>[
      ..._sectionTitle(t, 'Summary', 'All amounts net of reversals'),
      pw.Table(
        columnWidths: const <int, pw.TableColumnWidth>{
          0: pw.FlexColumnWidth(),
          1: pw.FlexColumnWidth(),
          2: pw.FlexColumnWidth(),
        },
        children: <pw.TableRow>[
          pw.TableRow(children: boxes.sublist(0, 3)),
          pw.TableRow(children: boxes.sublist(3)),
        ],
      ),
      if (s.onboardingCash.isPositive || !s.waived.isZero)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: PdfReportTheme.gapSm),
          child: pw.Text(
            <String>[
              if (s.onboardingCash.isPositive)
                'Collected includes ${formatInr(s.onboardingCash)} of past '
                    'payments entered with onboarded loans.',
              if (!s.waived.isZero)
                'Early-closure waivers of ${formatInr(s.waived)} are not '
                    'cash and are not in Collected.',
            ].join(' '),
            style: t.muted,
          ),
        ),
      ..._interestSplit(t, m),
    ];
  }

  /// Interest loans only (Sprint 11d): how their cash split, from the
  /// replay. Nothing is added for an upfront-only report.
  List<pw.Widget> _interestSplit(PdfReportTheme t, ReportModel m) {
    final lines = interestSplitLines(m);
    if (lines.isEmpty) return const <pw.Widget>[];
    return <pw.Widget>[
      ..._sectionTitle(t, 'Interest loans', 'Split of payments and waivers'),
      _table(
        t,
        headers: const <String>['Figure', 'Amount'],
        numeric: const <int>{1},
        flex: const <double>[5, 3],
        rows: <List<String>>[
          for (final l in lines) <String>[l.label, formatInr(l.amount)],
        ],
      ),
    ];
  }

  pw.Widget _box(
    PdfReportTheme t,
    String label,
    String value,
    String caption, {
    PdfColor? valueColor,
  }) => pw.Container(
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
        pw.Text(label, style: t.muted),
        pw.SizedBox(height: PdfReportTheme.gapXs),
        t.tabular(
          value,
          t.figure.copyWith(color: valueColor ?? PdfReportTheme.primary),
          t.semiBoldDigitEm,
        ),
        pw.SizedBox(height: PdfReportTheme.gapXs),
        pw.Text(caption, style: t.muted, maxLines: 2),
      ],
    ),
  );

  // ------------------------------------------------------------ sections

  List<pw.Widget> _collections(PdfReportTheme t, ReportModel m) {
    final s = m.summary;
    return <pw.Widget>[
      ..._sectionTitle(
        t,
        'Collections by mode',
        s.reversed.isZero
            ? null
            : 'Excludes ${formatInr(s.reversed)} reversed payments',
      ),
      _table(
        t,
        headers: const <String>[
          'Mode',
          'Payments',
          'Reversals',
          'Amount',
          'Share',
        ],
        numeric: const <int>{1, 2, 3, 4},
        flex: const <double>[3, 2, 2, 3, 2],
        rows: <List<String>>[
          for (final mt in m.collectionsByMode)
            <String>[
              mt.label,
              '${mt.paymentCount}',
              '${mt.reversalCount}',
              formatInr(mt.net),
              shareText(mt.net, s.collected),
            ],
        ],
        total: <String>[
          'Total collected',
          '${s.paymentCount}',
          '${s.reversalCount}',
          formatInr(s.collected),
          s.collected.isZero ? '0.0%' : '100.0%',
        ],
      ),
      ..._sectionTitle(t, 'Collections by day'),
      if (m.collectionsByDay.isEmpty)
        _empty(t)
      else
        _table(
          t,
          headers: const <String>[
            'Date',
            'Payments',
            'Received',
            'Reversed',
            'Net',
            // Plain text: the bundled Inter / PJS subsets have no paperclip
            // glyph, so a symbol would print as a tofu box.
            'Files',
          ],
          numeric: const <int>{1, 2, 3, 4, 5},
          flex: const <double>[3, 2, 3, 3, 3, 1.5],
          rows: <List<String>>[
            for (final d in m.collectionsByDay)
              <String>[
                formatCivilDate(d.date),
                '${d.paymentCount}',
                formatInr(d.gross),
                formatInr(d.reversed),
                formatInr(d.net),
                '${d.attachmentCount}',
              ],
          ],
          total: <String>[
            'Total',
            '${s.paymentCount}',
            formatInr(s.collected + s.reversed),
            formatInr(s.reversed),
            formatInr(s.collected),
            '${m.collectionItems.fold(0, (int a, CollectionItem i) => a + i.attachmentCount)}',
          ],
        ),
      if (m.waivers.isNotEmpty && m.hasInterestLoans) ...<pw.Widget>[
        ..._sectionTitle(t, 'Early-closure waivers', 'Not cash'),
        _table(
          t,
          headers: const <String>[
            'Date',
            'Loan #',
            'Borrower',
            'Amount',
            'Interest',
            'Principal',
            'Recorded by',
          ],
          numeric: const <int>{3, 4, 5},
          flex: const <double>[3, 2, 4, 3, 3, 3, 3],
          rows: <List<String>>[
            for (final w in m.waivers)
              <String>[
                formatCivilDate(w.date),
                loanNumber(w.loanNo),
                w.borrowerName,
                formatInr(w.amount),
                w.interest == null ? '—' : formatInr(w.interest!),
                w.principal == null ? '—' : formatInr(w.principal!),
                w.recordedBy,
              ],
          ],
          total: <String>[
            'Total',
            '',
            '',
            formatInr(s.waived),
            formatInr(_sumOr(m.waivers.map((WaiverRow w) => w.interest))),
            formatInr(_sumOr(m.waivers.map((WaiverRow w) => w.principal))),
            '',
          ],
        ),
      ] else if (m.waivers.isNotEmpty) ...<pw.Widget>[
        ..._sectionTitle(t, 'Early-closure waivers', 'Not cash'),
        _table(
          t,
          headers: const <String>[
            'Date',
            'Loan #',
            'Borrower',
            'Amount',
            'Recorded by',
          ],
          numeric: const <int>{3},
          flex: const <double>[3, 2, 4, 3, 3],
          rows: <List<String>>[
            for (final w in m.waivers)
              <String>[
                formatCivilDate(w.date),
                loanNumber(w.loanNo),
                w.borrowerName,
                formatInr(w.amount),
                w.recordedBy,
              ],
          ],
          total: <String>['Total', '', '', formatInr(s.waived), ''],
        ),
      ],
      if (m.interestActions.isNotEmpty) ...<pw.Widget>[
        ..._sectionTitle(
          t,
          'Interest waived or added to principal',
          'Interest loans · not cash',
        ),
        _table(
          t,
          headers: const <String>[
            'Date',
            'Loan #',
            'Borrower',
            'Period due',
            'Action',
            'Amount',
            'Recorded by',
          ],
          numeric: const <int>{5},
          flex: const <double>[3, 2, 4, 3, 4, 3, 3],
          rows: <List<String>>[
            for (final a in m.interestActions)
              <String>[
                formatCivilDate(a.date),
                loanNumber(a.loanNo),
                a.borrowerName,
                formatCivilDate(a.periodDueDate),
                a.kind.label,
                formatInr(a.amount),
                a.recordedBy,
              ],
          ],
          total: <String>[
            'Total',
            '',
            '',
            '',
            '',
            formatInr(
              Money.sum(
                m.interestActions.map((InterestActionRow a) => a.amount),
              ),
            ),
            '',
          ],
        ),
      ],
    ];
  }

  static Money _sumOr(Iterable<Money?> values) =>
      Money.sum(values.map((Money? v) => v ?? Money.zero));

  List<pw.Widget> _loansCreated(PdfReportTheme t, ReportModel m) {
    final s = m.summary;
    return <pw.Widget>[
      ..._sectionTitle(
        t,
        'Loans created',
        s.cancelledCreated == 0
            ? null
            : '${plural(s.cancelledCreated, 'cancelled loan')} listed, not '
                  'counted',
      ),
      if (m.loansCreated.isEmpty)
        _empty(t)
      else
        _table(
          t,
          headers: const <String>[
            'Date',
            'Loan #',
            'Borrower',
            'Type',
            'Sanctioned',
            'Upfront',
            'Net disbursed',
            'Created by',
          ],
          numeric: const <int>{4, 5, 6},
          flex: const <double>[3, 2, 4, 3, 3, 3, 3, 3],
          rows: <List<String>>[
            for (final r in m.loansCreated)
              <String>[
                formatCivilDate(r.date),
                loanNumber(r.loanNo),
                r.borrowerName,
                r.cancelled ? '${r.kind.label} · Cancelled' : r.kind.label,
                formatInr(r.sanctioned),
                formatInr(r.upfront),
                formatInr(r.netDisbursed),
                r.createdBy,
              ],
          ],
        ),
    ];
  }

  List<pw.Widget> _disbursements(PdfReportTheme t, ReportModel m) =>
      <pw.Widget>[
        ..._sectionTitle(
          t,
          'Disbursements',
          'Onboarded loans count on their original date',
        ),
        if (m.disbursements.isEmpty)
          _empty(t)
        else
          _table(
            t,
            headers: const <String>[
              'Date',
              'Loan #',
              'Borrower',
              'Type',
              'Amount',
              'Recorded by',
            ],
            numeric: const <int>{4},
            flex: const <double>[3, 2, 4, 3, 3, 3],
            rows: <List<String>>[
              for (final d in m.disbursements)
                <String>[
                  formatCivilDate(d.date),
                  loanNumber(d.loanNo),
                  d.borrowerName,
                  d.kind.label,
                  formatInr(d.amount),
                  d.recordedBy,
                ],
            ],
            total: <String>[
              'Total',
              '',
              '',
              '',
              formatInr(m.summary.disbursed),
              '',
            ],
          ),
      ];

  List<pw.Widget> _rollovers(PdfReportTheme t, ReportModel m) => <pw.Widget>[
    ..._sectionTitle(t, 'Rollovers'),
    if (m.rollovers.isEmpty)
      _empty(t)
    else
      _table(
        t,
        headers: const <String>[
          'Date',
          'Old loan #',
          'New loan #',
          'Borrower',
          'Settled',
          'Net cash',
          'Recorded by',
        ],
        numeric: const <int>{4, 5},
        flex: const <double>[3, 2.5, 2.5, 4, 3, 3, 3],
        rows: <List<String>>[
          for (final r in m.rollovers)
            <String>[
              formatCivilDate(r.date),
              loanNumber(r.oldLoanNo),
              r.newLoanNo == null ? '—' : loanNumber(r.newLoanNo!),
              r.borrowerName,
              formatInr(r.settled),
              formatInr(r.netCash),
              r.recordedBy,
            ],
        ],
        total: <String>[
          'Total',
          '',
          '',
          '',
          formatInr(m.summary.rolloverSettled),
          formatInr(m.summary.rolloverNetCash),
          '',
        ],
      ),
  ];

  List<pw.Widget> _cancelled(PdfReportTheme t, ReportModel m) => <pw.Widget>[
    ..._sectionTitle(
      t,
      'Cancelled loans',
      'Listed here only; not in the totals above',
    ),
    if (m.cancelled.isEmpty)
      _empty(t)
    else
      _table(
        t,
        headers: const <String>[
          'Date',
          'Loan #',
          'Borrower',
          'Sanctioned',
          'Reason',
          'Cancelled by',
        ],
        numeric: const <int>{3},
        flex: const <double>[3, 2, 4, 3, 5, 3],
        rows: <List<String>>[
          for (final r in m.cancelled)
            <String>[
              formatCivilDate(r.date),
              loanNumber(r.loanNo),
              r.onboarded ? '${r.borrowerName} (onboarded)' : r.borrowerName,
              formatInr(r.sanctioned),
              r.reason,
              r.cancelledBy,
            ],
        ],
      ),
  ];

  List<pw.Widget> _overdue(PdfReportTheme t, OverdueSnapshot o) => <pw.Widget>[
    ..._sectionTitle(
      t,
      'Overdue snapshot',
      'As of ${formatCivilDate(o.asOf)} (not a range figure)',
    ),
    if (o.loans.isEmpty)
      _empty(t, 'No overdue loans.')
    else
      _table(
        t,
        headers: const <String>[
          'Loan #',
          'Borrower',
          'Overdue',
          'Days late',
          'Oldest due',
        ],
        numeric: const <int>{2, 3},
        flex: const <double>[2, 5, 3, 2, 3],
        rows: <List<String>>[
          for (final l in o.loans)
            <String>[
              loanNumber(l.loanNo),
              l.borrowerName,
              formatInr(l.amount),
              '${l.daysOverdue}',
              formatCivilDate(l.oldestDueDate),
            ],
        ],
        total: <String>['Total', '', formatInr(o.total), '', ''],
      ),
  ];

  pw.Widget _empty(
    PdfReportTheme t, [
    String text = 'Nothing in this period.',
  ]) => pw.Text(text, style: t.muted);

  /// A bordered table; [numeric] columns are right-aligned; the header row
  /// repeats on every page; [total] is a bold last row.
  pw.Widget _table(
    PdfReportTheme t, {
    required List<String> headers,
    required List<List<String>> rows,
    required Set<int> numeric,
    required List<double> flex,
    List<String>? total,
  }) {
    pw.Widget cell(String text, int col, pw.TextStyle style) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(
        horizontal: PdfReportTheme.gapSm,
        vertical: PdfReportTheme.gapXs + 1,
      ),
      child: numeric.contains(col) && style != t.tableHeader
          ? t.tabular(
              text,
              style,
              style.font == t.semiBold ? t.semiBoldDigitEm : t.regularDigitEm,
              alignEnd: true,
            )
          : pw.Text(
              text,
              style: style,
              textAlign: numeric.contains(col)
                  ? pw.TextAlign.right
                  : pw.TextAlign.left,
            ),
    );
    pw.TableRow row(
      List<String> cells,
      pw.TextStyle style, {
      bool repeat = false,
      PdfColor? fill,
    }) => pw.TableRow(
      repeat: repeat,
      decoration: fill == null ? null : pw.BoxDecoration(color: fill),
      children: <pw.Widget>[
        for (var i = 0; i < cells.length; i++) cell(cells[i], i, style),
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
        for (var i = 0; i < flex.length; i++) i: pw.FlexColumnWidth(flex[i]),
      },
      children: <pw.TableRow>[
        row(headers, t.tableHeader, repeat: true, fill: PdfReportTheme.pressed),
        for (final r in rows) row(r, t.tableCell),
        if (total != null)
          row(total, t.tableTotal, fill: PdfReportTheme.pressed),
      ],
    );
  }
}
