import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/export/pdf_theme.dart';
import '../../../core/money/inr_format.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/widgets/charts/chart_scale.dart';
import '../../../domain/models/promise.dart' show PromiseOutcome;
import '../../../domain/reports/report_charts.dart';
import '../../../domain/reports/report_model.dart';
import '../../contracts/application/loan_label.dart';
import 'report_format.dart';
import 'report_tables.dart';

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
/// Collections appear by mode and by day; Collections · itemised (Sprint 7)
/// lists every entry with day subtotals, up to [pdfItemisedRowLimit] rows.
///
/// Charts (G-3) are `pw.Chart`s at the top of their section, each with its
/// one-line text summary under it: collections by mode, daily due vs
/// collected (itemised) and promise outcomes (Promises). Tables wrap long
/// text and amounts, so nothing is cut at 1.3×.
class PdfReportRenderer {
  const PdfReportRenderer();

  /// Pages a 3,000-row report needs, with room to spare.
  static const int maxPages = 1000;

  /// [textScale] multiplies every font size (tests render at 1.3×);
  /// [compress] false keeps the page streams readable (tests).
  Future<Uint8List> render(
    ReportModel m,
    PdfFontBytes fonts, {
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
    final doc = pw.Document(
      compress: compress,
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
          if (m.includes(ReportSection.collectionsItemised)) ..._itemised(t, m),
          if (m.includes(ReportSection.loansCreated)) ..._loansCreated(t, m),
          if (m.includes(ReportSection.disbursements)) ..._disbursements(t, m),
          if (m.includes(ReportSection.rollovers)) ..._rollovers(t, m),
          if (m.includes(ReportSection.cancelled)) ..._cancelled(t, m),
          if (m.includes(ReportSection.promises)) ..._promises(t, m),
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
      ..._modeChart(t, collectionsByMode(m.collectionsByMode)),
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
        ..._chunked(t, loansCreatedTable(m)),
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
          ..._chunked(t, disbursementsTable(m)),
      ];

  List<pw.Widget> _rollovers(PdfReportTheme t, ReportModel m) => <pw.Widget>[
    ..._sectionTitle(t, 'Rollovers'),
    if (m.rollovers.isEmpty) _empty(t) else ..._chunked(t, rolloversTable(m)),
  ];

  // ------------------------------------------------------------ Sprint 7

  /// Collections · itemised (E-1): the daily due-vs-collected chart, then
  /// every entry with day subtotals, or the "use Excel" note above
  /// [pdfItemisedRowLimit] rows.
  List<pw.Widget> _itemised(PdfReportTheme t, ReportModel m) {
    final table = itemisedCollectionsTable(m);
    return <pw.Widget>[
      ..._sectionTitle(
        t,
        'Collections · itemised',
        'By date and time · subtotal per day',
      ),
      ..._dailyChart(t, m),
      pw.SizedBox(height: PdfReportTheme.gapSm),
      if (m.collectionLines.isEmpty)
        _empty(t)
      else if (table == null)
        _note(t, itemisedTooManyRowsNote(m.collectionLines.length))
      else
        ..._chunked(t, table, dense: true),
    ];
  }

  /// Promises (E-4): the outcome chart, then one row per promise.
  List<pw.Widget> _promises(PdfReportTheme t, ReportModel m) => <pw.Widget>[
    ..._sectionTitle(t, 'Promises', 'Recorded in this range'),
    ..._promiseChart(t, promiseOutcomeCounts(m.promises)),
    pw.SizedBox(height: PdfReportTheme.gapSm),
    if (m.promises.isEmpty)
      _empty(t, 'No promises recorded in this range.')
    else
      ..._chunked(t, promisesTable(m), dense: true),
  ];

  pw.Widget _note(PdfReportTheme t, String text) => pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.all(PdfReportTheme.gapSm),
    decoration: pw.BoxDecoration(
      color: PdfReportTheme.upcomingTint,
      borderRadius: const pw.BorderRadius.all(
        pw.Radius.circular(PdfReportTheme.radius),
      ),
    ),
    child: pw.Text(text, style: t.bodyStrong),
  );

  // ------------------------------------------------------------ charts

  /// Plot height of every report chart (points).
  static const double chartHeight = 120;

  /// The plot's approximate width: A4 minus margins and the y-axis labels.
  static const double _plotWidth = 460;

  /// `[−0.5, labelled…, n − 0.5]`: bars sit on 0..n−1 with half a slot of
  /// room at each end. Only whole indices in [labelled] get a label.
  static List<double> _slots(int n, Iterable<int> labelled) => <double>[
    -0.5,
    for (final i in labelled) i.toDouble(),
    n - 0.5,
  ];

  static double _rupees(Money m) => m.isNegative ? 0 : m.paise / 100;

  pw.Widget _chartCaption(PdfReportTheme t, String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: PdfReportTheme.gapXs),
    child: pw.Text(text, style: t.muted),
  );

  pw.Widget _swatch(PdfReportTheme t, PdfColor color, String label) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    children: <pw.Widget>[
      pw.Container(
        width: PdfReportTheme.gapSm,
        height: PdfReportTheme.gapSm,
        decoration: pw.BoxDecoration(
          color: color,
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(1)),
        ),
      ),
      pw.SizedBox(width: PdfReportTheme.gapXs),
      pw.Text(label, style: t.muted),
      pw.SizedBox(width: PdfReportTheme.gapMd),
    ],
  );

  /// One y-axis from ₹0 in short ₹ form, 1pt `track` gridlines.
  pw.FixedAxis<num> _moneyAxis(PdfReportTheme t, double peakRupees) {
    final step = niceAxisStep(peakRupees);
    final steps = (peakRupees / step).ceil().clamp(1, 1000);
    return pw.FixedAxis<num>(
      <num>[for (var i = 0; i <= steps; i++) i * step],
      format: (num v) => formatInrShort(Money((v * 100).round())),
      textStyle: t.axis,
      divisions: true,
      divisionsColor: PdfReportTheme.track,
      divisionsWidth: 1,
      color: PdfReportTheme.border,
      width: 1,
    );
  }

  /// Daily due vs collected (G-3): the neutral due bar with the sage
  /// collected bar inside it. Due is drawn only from the day it is reliable
  /// from, with a caption saying so.
  List<pw.Widget> _dailyChart(PdfReportTheme t, ReportModel m) {
    final days = dailyDueVsCollectedOf(m);
    final summary = dailyDueVsCollectedSummary(days);
    final caption = dueReliabilityCaption(m.range, m.dueReliableFrom);
    final drawn = days.any(
      (DailyDueCollected d) => d.due.isPositive || d.collected.isPositive,
    );
    if (!drawn) {
      return <pw.Widget>[
        _chartCaption(t, summary),
        if (caption != null) _chartCaption(t, caption),
      ];
    }
    final n = days.length;
    var peak = 0.0;
    for (final d in days) {
      final v = math.max(_rupees(d.due), _rupees(d.collected));
      if (v > peak) peak = v;
    }
    final every = math.max(1, (n / 6).ceil());
    final labelled = <int>[for (var i = 0; i < n; i += every) i];
    final slot = _plotWidth / n;
    final dueWidth = (slot * 0.7).clamp(0.6, 18.0);
    final due = <pw.PointChartValue>[
      for (var i = 0; i < n; i++)
        if (days[i].dueShown && days[i].due.isPositive)
          pw.PointChartValue(i.toDouble(), _rupees(days[i].due)),
    ];
    final collected = <pw.PointChartValue>[
      for (var i = 0; i < n; i++)
        if (days[i].collected.isPositive)
          pw.PointChartValue(i.toDouble(), _rupees(days[i].collected)),
    ];
    return <pw.Widget>[
      pw.Row(
        children: <pw.Widget>[
          if (days.any((DailyDueCollected d) => d.dueShown))
            _swatch(t, PdfReportTheme.chartDue, 'Due'),
          _swatch(t, PdfReportTheme.collected, 'Collected'),
        ],
      ),
      pw.SizedBox(height: PdfReportTheme.gapXs),
      pw.SizedBox(
        height: chartHeight,
        child: pw.Chart(
          grid: pw.CartesianGrid(
            xAxis: pw.FixedAxis<num>(
              _slots(n, labelled),
              buildLabel: (num v) {
                final i = v.round();
                final whole = v == i && i >= 0 && i < n;
                return pw.Text(
                  whole ? formatCivilDateDayMonth(days[i].date) : '',
                  style: t.axis,
                );
              },
              color: PdfReportTheme.border,
              width: 1,
            ),
            yAxis: _moneyAxis(t, peak),
          ),
          datasets: <pw.Dataset>[
            if (due.isNotEmpty)
              pw.BarDataSet<pw.PointChartValue>(
                data: due,
                color: PdfReportTheme.chartDue,
                width: dueWidth,
              ),
            if (collected.isNotEmpty)
              pw.BarDataSet<pw.PointChartValue>(
                data: collected,
                color: PdfReportTheme.collected,
                width: dueWidth * 0.5,
              ),
          ],
        ),
      ),
      _chartCaption(t, summary),
      if (caption != null) _chartCaption(t, caption),
    ];
  }

  /// Collections by mode (G-3): one sage bar per mode, each labelled with
  /// its name and amount (one series, so no legend).
  List<pw.Widget> _modeChart(PdfReportTheme t, List<ModeBar> bars) {
    final summary = collectionsByModeSummary(bars);
    final drawn = bars.any((ModeBar b) => b.amount.isPositive);
    if (!drawn) return <pw.Widget>[_chartCaption(t, summary)];
    final n = bars.length;
    final peak = bars.map((ModeBar b) => _rupees(b.amount)).fold(0.0, math.max);
    return <pw.Widget>[
      pw.SizedBox(
        height: chartHeight,
        child: pw.Chart(
          grid: pw.CartesianGrid(
            xAxis: pw.FixedAxis<num>(
              _slots(n, List<int>.generate(n, (int i) => i)),
              buildLabel: (num v) {
                final i = v.round();
                if (v != i || i < 0 || i >= n) return pw.SizedBox();
                return pw.Column(
                  children: <pw.Widget>[
                    pw.Text(bars[i].label, style: t.axis),
                    t.tabular(
                      formatInr(bars[i].amount),
                      t.axis,
                      t.regularDigitEm,
                    ),
                  ],
                );
              },
              color: PdfReportTheme.border,
              width: 1,
            ),
            yAxis: _moneyAxis(t, peak),
          ),
          datasets: <pw.Dataset>[
            pw.BarDataSet<pw.PointChartValue>(
              data: <pw.PointChartValue>[
                for (var i = 0; i < n; i++)
                  pw.PointChartValue(i.toDouble(), _rupees(bars[i].amount)),
              ],
              color: PdfReportTheme.collected,
              width: math.min(28, _plotWidth / n * 0.4),
            ),
          ],
        ),
      ),
      _chartCaption(t, summary),
    ];
  }

  /// Promise outcomes (G-3): kept, broken, open and withdrawn as separate
  /// bars, each with its own label and count under it, never stacked, so
  /// amber and terracotta are never adjacent unlabelled segments.
  List<pw.Widget> _promiseChart(PdfReportTheme t, PromiseOutcomeCounts c) {
    final summary = promiseOutcomeSummary(c);
    if (c.total == 0) return <pw.Widget>[_chartCaption(t, summary)];
    final outcomes = PromiseOutcome.values.toList()
      ..sort(
        (PromiseOutcome a, PromiseOutcome b) =>
            _outcomeOrder(a).compareTo(_outcomeOrder(b)),
      );
    final n = outcomes.length;
    final peak = outcomes.map(c.of).fold(0, math.max);
    final step = math.max(1, (peak / 4).ceil());
    final steps = math.max(1, (peak / step).ceil());
    return <pw.Widget>[
      pw.SizedBox(
        height: chartHeight,
        child: pw.Chart(
          grid: pw.CartesianGrid(
            xAxis: pw.FixedAxis<num>(
              _slots(n, List<int>.generate(n, (int i) => i)),
              buildLabel: (num v) {
                final i = v.round();
                if (v != i || i < 0 || i >= n) return pw.SizedBox();
                return pw.Text(
                  '${promiseOutcomeLabel(outcomes[i])} ${c.of(outcomes[i])}',
                  style: t.axis,
                );
              },
              color: PdfReportTheme.border,
              width: 1,
            ),
            yAxis: pw.FixedAxis<num>(
              <num>[for (var i = 0; i <= steps; i++) i * step],
              format: (num v) => '${v.round()}',
              textStyle: t.axis,
              divisions: true,
              divisionsColor: PdfReportTheme.track,
              divisionsWidth: 1,
              color: PdfReportTheme.border,
              width: 1,
            ),
          ),
          datasets: <pw.Dataset>[
            for (var i = 0; i < n; i++)
              if (c.of(outcomes[i]) > 0)
                pw.BarDataSet<pw.PointChartValue>(
                  data: <pw.PointChartValue>[
                    pw.PointChartValue(
                      i.toDouble(),
                      c.of(outcomes[i]).toDouble(),
                    ),
                  ],
                  color: outcomeColor(outcomes[i]),
                  width: math.min(28, _plotWidth / n * 0.4),
                ),
          ],
        ),
      ),
      _chartCaption(t, summary),
    ];
  }

  /// Bar order: kept, broken, open, withdrawn (as the summary reads).
  static int _outcomeOrder(PromiseOutcome o) => switch (o) {
    PromiseOutcome.kept => 0,
    PromiseOutcome.broken => 1,
    PromiseOutcome.open => 2,
    PromiseOutcome.withdrawn => 3,
  };

  /// Kept sage, broken terracotta, open amber, withdrawn neutral.
  static PdfColor outcomeColor(PromiseOutcome o) => switch (o) {
    PromiseOutcome.kept => PdfReportTheme.collected,
    PromiseOutcome.broken => PdfReportTheme.overdue,
    PromiseOutcome.open => PdfReportTheme.upcoming,
    PromiseOutcome.withdrawn => PdfReportTheme.neutral,
  };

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

  /// Overdue (E-3) and, apart from it, the Promised table: money an open
  /// promise holds is not counted as overdue.
  List<pw.Widget> _overdue(PdfReportTheme t, OverdueSnapshot o) => <pw.Widget>[
    ..._sectionTitle(
      t,
      'Overdue snapshot',
      'As of ${formatCivilDate(o.asOf)} (not a range figure)',
    ),
    if (o.loans.isEmpty)
      _empty(t, 'No overdue loans.')
    else
      ..._chunked(t, overdueTable(o)),
    ..._sectionTitle(t, 'Promised', 'Not counted as overdue while open'),
    if (o.promised.isEmpty)
      _empty(t, 'No loans with an open promise.')
    else
      ..._chunked(t, promisedTable(o)),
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
  }) => _specTable(
    t,
    ReportTable(
      headers: headers,
      numeric: numeric,
      flex: flex,
      rows: <ReportTableRow>[
        for (final r in rows) ReportTableRow(r),
        if (total != null) ReportTableRow(total, kind: ReportRowKind.total),
      ],
    ),
  );

  /// Rows per drawn table. One `pw.Table` re-lays out all its rows on every
  /// page it spans (quadratic), so long tables are drawn as consecutive
  /// tables of this many rows; each repeats the header, so every page still
  /// has one.
  static const int tableChunkRows = 120;

  /// [table] as consecutive tables of at most [tableChunkRows] rows.
  List<pw.Widget> _chunked(
    PdfReportTheme t,
    ReportTable table, {
    bool dense = false,
  }) {
    if (table.rows.length <= tableChunkRows) {
      return <pw.Widget>[_specTable(t, table, dense: dense)];
    }
    return <pw.Widget>[
      for (var i = 0; i < table.rows.length; i += tableChunkRows)
        _specTable(
          t,
          ReportTable(
            headers: table.headers,
            numeric: table.numeric,
            flex: table.flex,
            rows: table.rows.sublist(
              i,
              math.min(i + tableChunkRows, table.rows.length),
            ),
          ),
          dense: dense,
        ),
    ];
  }

  /// Draws [table]: the header repeats on every page; subtotal and total
  /// rows are shaded and semibold. Text and amounts wrap inside their
  /// column, so nothing is cut at any text scale. [dense] narrows the cell
  /// padding for the wide itemised tables.
  pw.Widget _specTable(
    PdfReportTheme t,
    ReportTable table, {
    bool dense = false,
  }) {
    final numeric = table.numeric;
    pw.Widget cell(String text, int col, pw.TextStyle style) => pw.Padding(
      padding: pw.EdgeInsets.symmetric(
        horizontal: dense ? PdfReportTheme.gapXs : PdfReportTheme.gapSm,
        vertical: PdfReportTheme.gapXs + 1,
      ),
      child: numeric.contains(col) && style != t.tableHeader
          ? t.tabular(
              text,
              style,
              style.font == t.semiBold ? t.semiBoldDigitEm : t.regularDigitEm,
              alignEnd: true,
              wrap: true,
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
        for (var i = 0; i < table.flex.length; i++)
          i: pw.FlexColumnWidth(table.flex[i]),
      },
      children: <pw.TableRow>[
        row(
          table.headers,
          t.tableHeader,
          repeat: true,
          fill: PdfReportTheme.pressed,
        ),
        for (final r in table.rows)
          switch (r.kind) {
            ReportRowKind.body => row(r.cells, t.tableCell),
            ReportRowKind.subtotal || ReportRowKind.total => row(
              r.cells,
              t.tableTotal,
              fill: PdfReportTheme.pressed,
            ),
          },
      ],
    );
  }
}
