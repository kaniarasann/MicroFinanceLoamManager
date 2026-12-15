import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/export/xlsx_writer.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/features/reports/data/xlsx_report_renderer.dart';
import 'package:xml/xml.dart';

import 'report_sample.dart';

/// A parsed `.xlsx`: sheet name → cell ref → (value, style, type).
class _Book {
  _Book(Uint8List bytes) : archive = ZipDecoder().decodeBytes(bytes) {
    final wb = _xml('xl/workbook.xml');
    final names = wb
        .findAllElements('sheet')
        .map((XmlElement e) => e.getAttribute('name')!)
        .toList();
    for (var i = 0; i < names.length; i++) {
      final doc = _xml('xl/worksheets/sheet${i + 1}.xml');
      sheetXml[names[i]] = doc;
      final cells = <String, XmlElement>{};
      for (final c in doc.findAllElements('c')) {
        cells[c.getAttribute('r')!] = c;
      }
      sheets[names[i]] = cells;
    }
  }

  final Archive archive;
  final Map<String, Map<String, XmlElement>> sheets =
      <String, Map<String, XmlElement>>{};
  final Map<String, XmlDocument> sheetXml = <String, XmlDocument>{};

  XmlDocument _xml(String path) =>
      XmlDocument.parse(utf8.decode(archive.findFile(path)!.readBytes()!));

  String text(String sheet, String ref) =>
      sheets[sheet]![ref]!.findAllElements('t').single.innerText;

  num number(String sheet, String ref) =>
      num.parse(sheets[sheet]![ref]!.findElements('v').single.innerText);

  int style(String sheet, String ref) =>
      int.parse(sheets[sheet]![ref]!.getAttribute('s')!);

  /// The row (1-based) whose column A text is [label].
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
}

num rupees(Money m) => m.paise / 100;

void main() {
  final model = sampleModel();
  final book = _Book(const XlsxReportRenderer().render(model));

  test('is a valid SpreadsheetML zip with every part', () {
    for (final part in <String>[
      '[Content_Types].xml',
      '_rels/.rels',
      'xl/workbook.xml',
      'xl/_rels/workbook.xml.rels',
      'xl/styles.xml',
    ]) {
      expect(book.archive.findFile(part), isNotNull, reason: part);
    }
    final styles = utf8.decode(
      book.archive.findFile('xl/styles.xml')!.readBytes()!,
    );
    expect(styles, contains('₹'));
    expect(XmlDocument.parse(styles).findAllElements('numFmt'), hasLength(2));
  });

  // Sprint 7: Overdue is followed by its Promised sheet (E-3) and the
  // by-mode chart's figures get their own sheet (G-3).
  test('one sheet per section, plus Summary, Waivers and chart data', () {
    expect(book.sheets.keys, <String>[
      'Summary',
      'Loans created',
      'Disbursements',
      'Collections',
      'Waivers',
      'Rollovers',
      'Cancelled',
      'Overdue',
      'Promised',
      XlsxReportRenderer.modeChartSheet,
    ]);
  });

  test('summary totals equal the ReportModel, as numeric rupee cells', () {
    final s = model.summary;
    int row(String label) => book.rowOf('Summary', label);
    expect(book.number('Summary', 'B${row('Loans created')}'), s.loansCreated);
    expect(book.number('Summary', 'B${row('Disbursed')}'), rupees(s.disbursed));
    expect(
      book.number('Summary', 'B${row('Collected (net of reversals)')}'),
      rupees(s.collected),
    );
    expect(
      book.number('Summary', 'B${row('Collected (net of reversals)')}'),
      1864.5 * 100,
    );
    expect(
      book.style('Summary', 'B${row('Disbursed')}'),
      XlsxStyle.rupeesBold.index,
    );
    expect(book.number('Summary', 'B${row('Rolled over')}'), s.rolloverCount);
    expect(book.number('Summary', 'B${row('Cancelled')}'), s.cancelledCount);
    expect(
      book.number('Summary', 'F${row('Total collected')}'),
      rupees(s.collected),
    );
    // Mode rows: Cash, UPI, Bank in that order, net of reversals.
    final cash = row('Cash');
    expect(book.number('Summary', 'F$cash'), 110200);
    expect(book.number('Summary', 'E$cash'), 2000);
    expect(book.text('Summary', 'B2'), 'Sri Lakshmi Finance');
    // Range as real date cells.
    expect(
      book.number('Summary', 'B3'),
      excelSerial(const CivilDate(2026, 11, 1)),
    );
    expect(book.style('Summary', 'B3'), XlsxStyle.date.index);
  });

  test('itemised Collections lists every payment and reversal', () {
    final c = book.sheets['Collections']!;
    // Header + 5 cash entries + total.
    expect(c.keys.where((String k) => k.startsWith('A')), hasLength(7));
    expect(book.text('Collections', 'A1'), 'Date');
    expect(
      book.number('Collections', 'A2'),
      excelSerial(const CivilDate(2026, 11, 5)),
    );
    expect(book.style('Collections', 'A2'), XlsxStyle.date.index);
    expect(book.number('Collections', 'F6'), -2000);
    expect(book.text('Collections', 'D6'), 'Reversal');
    expect(book.number('Collections', 'F7'), rupees(model.summary.collected));
    // Frozen header row.
    final pane = book.sheetXml['Collections']!.findAllElements('pane').single;
    expect(pane.getAttribute('state'), 'frozen');
    expect(pane.getAttribute('ySplit'), '1');
  });

  test('section sheets carry the model rows', () {
    expect(book.text('Loans created', 'B2'), '#24');
    expect(book.text('Loans created', 'D3'), 'Onboarded');
    expect(book.number('Loans created', 'G2'), 45000);
    expect(book.text('Cancelled', 'F2'), 'Duplicate entry, wrong borrower');
    expect(book.text('Cancelled', 'G2'), 'Anita');
    expect(book.text('Rollovers', 'C2'), '#30');
    expect(book.number('Rollovers', 'F2'), 6000);
    expect(book.number('Disbursements', 'E5'), rupees(model.summary.disbursed));
    expect(book.number('Overdue', 'C2'), 5000);
  });

  test('sections that are off get no sheet; offline notice is printed', () {
    final m = sampleModel(
      complete: false,
      sections: const <ReportSection>{ReportSection.summary},
    );
    final b = _Book(const XlsxReportRenderer().render(m));
    expect(b.sheets.keys, <String>['Summary']);
    expect(b.text('Summary', 'A5'), ReportModel.incompleteNotice);
  });

  test('itemised Collections has a numeric Attachments column', () {
    expect(book.text('Collections', 'I1'), 'Attachments');
    // Rows follow model.collectionItems (header is row 1).
    for (var i = 0; i < model.collectionItems.length; i++) {
      final ref = 'I${i + 2}';
      final cell = book.sheets['Collections']![ref]!;
      expect(cell.getAttribute('t'), isNot('s'), reason: '$ref is text');
      expect(cell.getAttribute('t'), isNot('inlineStr'), reason: ref);
      expect(
        book.number('Collections', ref),
        model.collectionItems[i].attachmentCount,
      );
    }
    // p1 has 2 active files, the reversal r1 its own 1.
    expect(
      model.collectionItems.map((CollectionItem i) => i.attachmentCount),
      containsAll(<int>[2, 1]),
    );
    expect(
      model.collectionItems.fold(
        0,
        (int a, CollectionItem i) => a + i.attachmentCount,
      ),
      3,
    );
  });
}
