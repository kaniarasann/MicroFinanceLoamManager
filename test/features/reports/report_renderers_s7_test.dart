import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/export/pdf_theme.dart';
import 'package:nordic_ledger/core/export/xlsx_writer.dart';
import 'package:nordic_ledger/core/money/inr_format.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_charts.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/features/reports/data/pdf_report_renderer.dart';
import 'package:nordic_ledger/features/reports/data/report_format.dart';
import 'package:nordic_ledger/features/reports/data/report_tables.dart';
import 'package:nordic_ledger/features/reports/data/xlsx_report_renderer.dart';
import 'package:pdf/pdf.dart';
import 'package:xml/xml.dart';

import 'report_s7_sample.dart';

// Sprint 7 Task 16: PDF tables + charts, the 5,000-row guard, 1.3× text,
// and the Excel sheets (numeric cells, frozen header, totals, chart data).

Uint8List _asset(String path) => File(path).readAsBytesSync();

PdfFontBytes _fonts() => PdfFontBytes(
  regular: _asset(PdfFontAssets.interRegular),
  semiBold: _asset(PdfFontAssets.interSemiBold),
  headline: _asset(PdfFontAssets.jakartaBold),
);

int _pageCount(Uint8List pdf) =>
    RegExp(r'/Type\s*/Page(?![s\w])').allMatches(latin1.decode(pdf)).length;

/// True when an uncompressed [pdf] fills a shape with [color] ("r g b rg").
bool _fills(Uint8List pdf, PdfColor color) {
  final text = latin1.decode(pdf);
  final ops = RegExp(r'([\d.]+) ([\d.]+) ([\d.]+) rg');
  for (final m in ops.allMatches(text)) {
    final r = double.parse(m.group(1)!);
    final g = double.parse(m.group(2)!);
    final b = double.parse(m.group(3)!);
    if ((r - color.red).abs() < 0.003 &&
        (g - color.green).abs() < 0.003 &&
        (b - color.blue).abs() < 0.003) {
      return true;
    }
  }
  return false;
}

Future<Uint8List> _pdf(ReportModel m, {double scale = 1}) =>
    const PdfReportRenderer().render(
      m,
      _fonts(),
      textScale: scale,
      compress: false,
    );

/// A parsed `.xlsx`: sheet name → cell ref → element.
class _Book {
  _Book(Uint8List bytes) : archive = ZipDecoder().decodeBytes(bytes) {
    final wb = _xml('xl/workbook.xml');
    final names = wb
        .findAllElements('sheet')
        .map((XmlElement e) => e.getAttribute('name')!)
        .toList();
    for (var i = 0; i < names.length; i++) {
      final doc = _xml('xl/worksheets/sheet${i + 1}.xml');
      xml[names[i]] = doc;
      sheets[names[i]] = <String, XmlElement>{
        for (final c in doc.findAllElements('c')) c.getAttribute('r')!: c,
      };
    }
  }

  final Archive archive;
  final Map<String, Map<String, XmlElement>> sheets =
      <String, Map<String, XmlElement>>{};
  final Map<String, XmlDocument> xml = <String, XmlDocument>{};

  XmlDocument _xml(String path) =>
      XmlDocument.parse(utf8.decode(archive.findFile(path)!.readBytes()!));

  XmlElement cell(String sheet, String ref) => sheets[sheet]![ref]!;

  String text(String sheet, String ref) =>
      cell(sheet, ref).findAllElements('t').single.innerText;

  num number(String sheet, String ref) {
    final c = cell(sheet, ref);
    expect(c.getAttribute('t'), isNot('inlineStr'), reason: '$sheet!$ref');
    return num.parse(c.findElements('v').single.innerText);
  }

  int style(String sheet, String ref) =>
      int.parse(cell(sheet, ref).getAttribute('s')!);

  /// Rows (1-based) whose column A has text.
  int rowOf(String sheet, String label) {
    for (final e in sheets[sheet]!.entries) {
      if (!e.key.startsWith('A') || e.value.getAttribute('t') != 'inlineStr') {
        continue;
      }
      if (e.value.findAllElements('t').single.innerText == label) {
        return int.parse(e.key.substring(1));
      }
    }
    throw StateError('No row "$label" in $sheet');
  }

  int rowCount(String sheet) => xml[sheet]!.findAllElements('row').length;
}

num _rupees(Money m) => m.paise / 100;

void main() {
  group('PDF tables (pure specs, exactly what the PDF prints)', () {
    test('itemised: one row per entry, day subtotals, then the total', () {
      final m = s7Model();
      final t = itemisedCollectionsTable(m)!;
      expect(t.headers, <String>[
        'Date · time',
        'Ref',
        'Borrower',
        'Phone',
        'Loan',
        'Mode · reference',
        'Amount',
        'Recorded by',
      ]);
      expect(t.numeric, <int>{6});
      expect(t.rows.map((ReportTableRow r) => r.kind).toList(), <ReportRowKind>[
        ReportRowKind.body,
        ReportRowKind.body,
        ReportRowKind.subtotal,
        ReportRowKind.body,
        ReportRowKind.body,
        ReportRowKind.subtotal,
        ReportRowKind.total,
      ]);
      final first = t.rows.first.cells;
      expect(first[0], '5 Nov 2026\n10:05');
      expect(first[1], 'AAAA1111');
      expect(first[3], '+91 98450 12890');
      expect(first[4], '#24 · Upfront');
      expect(first[5], 'UPI\nUPI4123456789012345');
      expect(first[6], '₹1,000');
      expect(t.rows[1].cells[5], 'Cash');
      // The reversal: labelled and negative, never colour only.
      final reversal = t.rows[4].cells;
      expect(reversal[5], startsWith('Reversal · UPI'));
      expect(reversal[6], '$minusSign₹2,000');
      // Subtotals equal each day's net; the total equals the model's.
      expect(t.rows[2].cells[0], 'Subtotal 5 Nov 2026');
      expect(t.rows[2].cells[2], '2 payments');
      expect(t.rows[2].cells[6], '₹2,000');
      expect(t.rows[5].cells[2], '1 payment · 1 reversal');
      expect(t.rows[5].cells[6], '₹0');
      expect(t.rows.last.cells[6], formatInr(m.collectionLinesTotal));
      expect(t.rows.last.cells[2], '4 entries');
    });

    test('itemised: interest loans add Interest and Principal columns', () {
      final line = CollectionLineRow(
        txId: 'i1',
        date: s7Nov5,
        dateTime: DateTime(2026, 11, 5, 9),
        ref: 'I1',
        borrowerName: 'Ravi',
        phoneE164: '',
        loanNo: 3,
        kind: ContractKind.interest,
        mode: PaymentMode.cash,
        reference: null,
        amount: const Money(150000),
        interest: const Money(50000),
        principal: const Money(100000),
        recordedBy: 'Kani',
        isReversal: false,
        onboarding: true,
      );
      final base = s7Model(lines: <CollectionLineRow>[line]);
      final m = ReportModel(
        range: base.range,
        sections: base.sections,
        meta: base.meta,
        complete: true,
        summary: const ReportSummary(
          loansCreated: 0,
          newLoans: 0,
          onboardedLoans: 0,
          rolloverLoans: 0,
          cancelledCreated: 0,
          disbursed: Money.zero,
          disbursementCount: 0,
          collected: Money(150000),
          paymentCount: 1,
          reversed: Money.zero,
          reversalCount: 0,
          onboardingCash: Money(150000),
          waived: Money.zero,
          rolloverCount: 0,
          rolloverSettled: Money.zero,
          rolloverNetCash: Money.zero,
          cancelledCount: 0,
          hasInterestLoans: true,
          interestCollected: Money(50000),
          principalCollected: Money(100000),
          interestWaived: Money.zero,
          interestCapitalised: Money.zero,
        ),
        loansCreated: const <CreatedLoanRow>[],
        disbursements: const <DisbursementRow>[],
        collectionsByMode: const <ModeTotal>[],
        collectionsByDay: const <DayTotal>[],
        collectionItems: const <CollectionItem>[],
        waivers: const <WaiverRow>[],
        rollovers: const <RolloverRow>[],
        cancelled: const <CancelledRow>[],
        overdue: null,
        collectionLines: <CollectionLineRow>[line],
      );
      final t = itemisedCollectionsTable(m)!;
      expect(t.headers, containsAllInOrder(<String>['Interest', 'Principal']));
      expect(t.numeric, <int>{6, 7, 8});
      final row = t.rows.first.cells;
      expect(row[3], '—');
      expect(row[4], '#03 · Interest');
      expect(row[5], 'Cash · Onboarding');
      expect(row.sublist(6, 9), <String>['₹1,500', '₹500', '₹1,000']);
      expect(t.rows[1].cells.sublist(6, 9), <String>[
        '₹1,500',
        '₹500',
        '₹1,000',
      ]);
      expect(t.rows.last.cells.sublist(6, 9), <String>[
        '₹1,500',
        '₹500',
        '₹1,000',
      ]);
    });

    test('the 5,000-row guard: 5,000 rows print, 5,001 print the note', () {
      expect(
        itemisedCollectionsTable(
          s7Model(lines: s7ManyLines(pdfItemisedRowLimit)),
        ),
        isNotNull,
      );
      expect(
        itemisedCollectionsTable(
          s7Model(lines: s7ManyLines(pdfItemisedRowLimit + 1)),
        ),
        isNull,
      );
      expect(
        itemisedTooManyRowsNote(5001),
        allOf(contains('Too many rows for PDF'), contains('Use Excel')),
      );
      expect(itemisedTooManyRowsNote(5001), contains('5,001'));
    });

    test('promises: phone under the name, outcome label, totals', () {
      final t = promisesTable(s7Model());
      expect(t.headers, <String>[
        'Recorded on',
        'Borrower',
        'Loan',
        'Promised for',
        'Amount',
        'Reason',
        'Recorded by',
        'Outcome',
        'Collected',
      ]);
      expect(
        t.bodyRows.map((ReportTableRow r) => r.cells[7]).toList(),
        <String>['Kept', 'Broken', 'Open', 'Withdrawn'],
      );
      final first = t.rows.first.cells;
      expect(first[1], 'Meena S.\n+91 98450 12890');
      expect(first[3], '9 Nov 2026');
      expect(first[4], '₹5,000');
      expect(first[5], 'Not at home');
      expect(first[6], 'Suresh');
      expect(first[8], '₹5,000');
      expect(t.rows.last.kind, ReportRowKind.total);
      expect(t.rows.last.cells[4], '₹20,000');
      expect(t.rows.last.cells[8], '₹5,000');
    });

    test('loans created / disbursements carry phone and terms (E-2)', () {
      final m = s7Model();
      final t = loansCreatedTable(m);
      final row = t.rows.first.cells;
      expect(row[1], '#24\nNew · Upfront');
      expect(row[2], 'Meena S.\n+91 98450 12890');
      expect(
        row[3],
        'Weekly · 10 installments\nUpfront interest ₹5,000\n'
        'First due 10 Nov 2026',
      );
      expect(t.rows.last.kind, ReportRowKind.total);
      final d = disbursementsTable(m);
      expect(d.rows.first.cells[2], contains('+91 98450 12890'));
      expect(d.rows.last.cells[4], formatInr(m.summary.disbursed));
    });

    test('terms text: interest rate per period, open-ended, guarantor', () {
      const t = LoanTerms(
        contractKind: ContractKind.interest,
        frequency: Frequency.monthly,
        periodCount: 0,
        firstDueDate: CivilDate(2026, 12, 1),
        guarantor: 'Raju',
        interestRateBps: 250,
      );
      expect(termsLines(t), <String>[
        'Monthly · Open-ended',
        '2.50% per month',
        'First due 1 Dec 2026',
        'Guarantor Raju',
      ]);
      const fixed = LoanTerms(
        contractKind: ContractKind.interest,
        frequency: Frequency.custom,
        periodCount: 12,
        firstDueDate: CivilDate(2026, 12, 1),
        interestRateBps: 100,
      );
      expect(termsPeriodsText(fixed), '12 periods');
      expect(termsRateText(fixed), '1.00% per period');
      expect(reportPhone(''), '—');
      expect(reportTime(DateTime(2026, 11, 5, 7, 3)), '07:03');
    });

    test('rollovers: old → new loan and the amount carried', () {
      final t = rolloversTable(s7Model());
      expect(t.headers[1], 'Old → new loan');
      expect(t.headers[3], 'Amount carried');
      expect(t.rows.first.cells[1], '#07 → #30');
      expect(t.rows.first.cells[3], '₹48,000');
    });

    test('overdue and Promised are separate tables (E-3)', () {
      final o = s7Model().overdue!;
      final overdue = overdueTable(o);
      expect(overdue.rows.first.cells[0], '#24 · Upfront');
      expect(overdue.rows.first.cells[1], 'Meena S.\n+91 98450 12890');
      expect(overdue.rows.first.cells[5], '—');
      expect(overdue.rows.last.cells[4], '₹5,000');
      final promised = promisedTable(o);
      expect(promised.bodyRows, hasLength(1));
      final p = promised.rows.first.cells;
      expect(p[1], 'Kavitha Rani\n+91 99000 11122');
      expect(p[4], '₹3,000');
      expect(p[5], '2 Dec 2026');
      expect(p[6], 'Not at home');
      expect(promised.rows.last.cells[4], formatInr(o.promisedTotal));
    });
  });

  group('PDF render', () {
    test('every Sprint 7 section renders, with the charts drawn', () async {
      final bytes = await _pdf(s7Model());
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
      // The neutral due bar (#E5E7EB fill; the table borders are strokes)
      // and the open-promise amber bar.
      expect(_fills(bytes, PdfReportTheme.chartDue), isTrue);
      expect(_fills(bytes, PdfReportTheme.upcoming), isTrue);
      expect(_fills(bytes, PdfReportTheme.neutral), isTrue);
    });

    test('no due bar is drawn for days before due is reliable', () async {
      // Due reliable only from 1 Dec: no November day shows due.
      final bytes = await _pdf(s7Model(dueFrom: const CivilDate(2026, 12, 1)));
      expect(_fills(bytes, PdfReportTheme.chartDue), isFalse);
      // Collected is still drawn for the whole range.
      expect(_fills(bytes, PdfReportTheme.collected), isTrue);
    });

    test('empty charts print their summary only', () async {
      final bytes = await _pdf(
        s7Model(
          lines: const <CollectionLineRow>[],
          promises: const <PromiseRow>[],
          sections: <ReportSection>{
            ReportSection.summary,
            ReportSection.promises,
          },
        ),
      );
      expect(_fills(bytes, PdfReportTheme.upcoming), isFalse);
      expect(_fills(bytes, PdfReportTheme.neutral), isFalse);
    });

    test('at 1.3× text with long names and refs, everything wraps', () async {
      final long = <CollectionLineRow>[
        for (var i = 0; i < 40; i++)
          s7Line(
            'long-$i',
            minute: i,
            amount: 1234567890,
            borrower: 'Venkatalakshmi Ramasubramanian Subrahmanyam $i',
            reference: 'UPIREF${'9' * 40}',
          ),
      ];
      final normal = await _pdf(s7Model(lines: long));
      final scaled = await _pdf(s7Model(lines: long), scale: 1.3);
      // Taller rows → at least as many pages; no exception, nothing cut.
      expect(_pageCount(scaled), greaterThanOrEqualTo(_pageCount(normal)));
    });

    test(
      'over 5,000 rows the PDF stays short (the note, not the table)',
      () async {
        final many = await _pdf(
          s7Model(
            lines: s7ManyLines(pdfItemisedRowLimit + 1),
            sections: <ReportSection>{
              ReportSection.summary,
              ReportSection.collectionsItemised,
            },
          ),
        );
        expect(_pageCount(many), lessThanOrEqualTo(2));
      },
    );

    test(
      'a 1,000-row itemised table spans pages with day subtotals',
      () async {
        final bytes = await _pdf(
          s7Model(
            lines: s7ManyLines(1000),
            sections: <ReportSection>{
              ReportSection.summary,
              ReportSection.collectionsItemised,
            },
          ),
        );
        expect(_pageCount(bytes), greaterThan(10));
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  });

  group('chart summaries and the due caption', () {
    test('summaries under each chart come from the domain', () {
      final m = s7Model();
      expect(
        promiseOutcomeSummary(promiseOutcomeCounts(m.promises)),
        '4 promises: 1 kept, 1 broken, 1 open, 1 withdrawn (50% kept).',
      );
      expect(
        dueReliabilityCaption(m.range, const CivilDate(2026, 11, 10)),
        'Due shown from 10 Nov; collected shown for the full range.',
      );
      expect(dueReliabilityCaption(m.range, null), isNull);
    });
  });

  group('XLSX', () {
    final m = s7Model();
    final book = _Book(const XlsxReportRenderer().render(m));

    test('one sheet per section, plus the chart data sheets', () {
      expect(book.sheets.keys, <String>[
        'Summary',
        'Loans created',
        'Disbursements',
        'Collections',
        'Collections itemised',
        'Waivers',
        'Rollovers',
        'Cancelled',
        'Promises',
        'Overdue',
        'Promised',
        XlsxReportRenderer.dailyChartSheet,
        XlsxReportRenderer.modeChartSheet,
        XlsxReportRenderer.promiseChartSheet,
      ]);
    });

    test('every section sheet has a frozen header row', () {
      for (final name in book.sheets.keys.skip(1)) {
        final pane = book.xml[name]!.findAllElements('pane').single;
        expect(pane.getAttribute('ySplit'), '1', reason: name);
        expect(pane.getAttribute('topLeftCell'), 'A2', reason: name);
        expect(pane.getAttribute('activePane'), 'bottomLeft', reason: name);
        expect(pane.getAttribute('state'), 'frozen', reason: name);
        expect(pane.parentElement!.name.local, 'sheetView', reason: name);
      }
    });

    test('itemised: numeric rupee amounts, reversal negative, totals', () {
      const s = 'Collections itemised';
      expect(book.text(s, 'A1'), 'Date');
      expect(book.text(s, 'K1'), 'Amount');
      expect(book.number(s, 'A2'), excelSerial(s7Nov5));
      expect(book.text(s, 'B2'), '10:05');
      expect(book.text(s, 'C2'), 'AAAA1111');
      expect(book.text(s, 'E2'), '+91 98450 12890');
      expect(book.text(s, 'G2'), 'Upfront');
      expect(book.text(s, 'J2'), 'UPI4123456789012345');
      expect(book.number(s, 'K2'), 1000);
      expect(book.style(s, 'K2'), XlsxStyle.rupees.index);
      expect(book.text(s, 'H5'), 'Reversal');
      expect(book.number(s, 'K5'), -2000);
      final total = book.rowOf(s, 'Total (net of reversals)');
      expect(total, 6);
      expect(book.number(s, 'K$total'), _rupees(m.collectionLinesTotal));
      expect(book.style(s, 'K$total'), XlsxStyle.rupeesBold.index);
    });

    test('promises: outcome text, numeric amounts, totals', () {
      expect(book.text('Promises', 'I2'), 'Kept');
      expect(book.number('Promises', 'F2'), 5000);
      expect(
        book.number('Promises', 'E2'),
        excelSerial(const CivilDate(2026, 11, 9)),
      );
      final total = book.rowOf('Promises', 'Total');
      expect(book.number('Promises', 'F$total'), 20000);
      expect(book.number('Promises', 'J$total'), 5000);
    });

    test('richer loan rows and the Promised sheet', () {
      expect(book.text('Loans created', 'K1'), 'Phone');
      expect(book.text('Loans created', 'K2'), '+91 98450 12890');
      expect(book.text('Loans created', 'L2'), 'Upfront');
      expect(book.text('Loans created', 'M2'), 'Weekly');
      expect(book.number('Loans created', 'N2'), 10);
      expect(book.number('Loans created', 'P2'), 5000);
      expect(book.style('Loans created', 'P2'), XlsxStyle.rupees.index);
      expect(
        book.number('Loans created', 'Q2'),
        excelSerial(const CivilDate(2026, 11, 10)),
      );
      final lt = book.rowOf('Loans created', 'Total (excluding cancelled)');
      expect(book.style('Loans created', 'E$lt'), XlsxStyle.rupeesBold.index);
      expect(book.text('Disbursements', 'G2'), '+91 98450 12890');
      expect(book.text('Rollovers', 'E1'), 'Amount carried');
      expect(book.number('Overdue', 'C2'), 5000);
      expect(book.text('Overdue', 'G2'), '+91 98450 12890');
      expect(book.number('Promised', 'E2'), 3000);
      expect(
        book.number('Promised', 'H2'),
        excelSerial(const CivilDate(2026, 12, 2)),
      );
      expect(book.text('Promised', 'I2'), 'Not at home');
      expect(
        book.number('Promised', 'E${book.rowOf('Promised', 'Total')}'),
        3000,
      );
      expect(book.rowOf('Cancelled', 'Total'), 3);
    });

    test('chart data equals the PDF chart figures', () {
      const daily = XlsxReportRenderer.dailyChartSheet;
      final days = dailyDueVsCollectedOf(m);
      expect(book.rowCount(daily), greaterThanOrEqualTo(days.length + 2));
      const nov5 = 1 + 5; // header + 5th day
      expect(book.number(daily, 'A$nov5'), excelSerial(s7Nov5));
      expect(book.number(daily, 'B$nov5'), 200000);
      expect(book.number(daily, 'C$nov5'), _rupees(days[4].collected));
      final total = book.rowOf(daily, 'Total');
      expect(book.number(daily, 'C$total'), _rupees(m.summary.collected));
      expect(
        book.text(daily, 'A${total + 2}'),
        dailyDueVsCollectedSummary(days),
      );

      const modes = XlsxReportRenderer.modeChartSheet;
      expect(book.text(modes, 'A2'), 'Cash');
      expect(book.number(modes, 'C2'), 110200);
      expect(
        book.number(modes, 'C${book.rowOf(modes, 'Total')}'),
        _rupees(m.summary.collected),
      );

      const promises = XlsxReportRenderer.promiseChartSheet;
      expect(book.text(promises, 'A2'), 'Kept');
      expect(book.number(promises, 'B2'), 1);
      expect(book.number(promises, 'B${book.rowOf(promises, 'Total')}'), 4);
      expect(
        book.number(promises, 'B${book.rowOf(promises, 'Kept % of decided')}'),
        50,
      );
    });

    test('days before due is reliable: blank due cells and the caption', () {
      final late = s7Model(dueFrom: const CivilDate(2026, 11, 6));
      final b = _Book(const XlsxReportRenderer().render(late));
      const s = XlsxReportRenderer.dailyChartSheet;
      expect(b.sheets[s]!['B6'], isNull, reason: '5 Nov due is not shown');
      expect(b.text(s, 'D6'), 'No');
      expect(b.number(s, 'B7'), 50000);
      expect(b.text(s, 'D7'), 'Yes');
      final total = b.rowOf(s, 'Total');
      expect(
        b.text(s, 'A${total + 3}'),
        'Due shown from 6 Nov; collected shown for the full range.',
      );
    });

    test('over 5,000 itemised rows Excel still lists every row', () {
      final big = s7Model(
        lines: s7ManyLines(pdfItemisedRowLimit + 1),
        sections: <ReportSection>{
          ReportSection.summary,
          ReportSection.collectionsItemised,
        },
      );
      final b = _Book(const XlsxReportRenderer().render(big));
      expect(b.rowCount('Collections itemised'), pdfItemisedRowLimit + 3);
    });
  });
}
