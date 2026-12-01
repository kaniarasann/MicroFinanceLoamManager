import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/export/xlsx_writer.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:xml/xml.dart';

void main() {
  test('excelSerial uses the 1900 date system', () {
    expect(excelSerial(const CivilDate(1900, 3, 1)), 61);
    expect(excelSerial(const CivilDate(2026, 11, 1)), 46327);
  });

  test('columnName', () {
    expect(columnName(0), 'A');
    expect(columnName(25), 'Z');
    expect(columnName(26), 'AA');
    expect(columnName(701), 'ZZ');
    expect(columnName(702), 'AAA');
  });

  test('safeSheetName strips forbidden characters and caps the length', () {
    expect(safeSheetName('a/b:c'), 'a-b-c');
    expect(safeSheetName('  '), 'Sheet');
    expect(safeSheetName('x' * 40), hasLength(31));
  });

  test('xmlEscape escapes markup and drops control characters', () {
    expect(
      xmlEscape('A & B <c> "d" \'e\''),
      'A &amp; B &lt;c&gt; &quot;d&quot; &apos;e&apos;',
    );
    expect(xmlEscape('a\u0001b\tc\nd'), 'ab\tc\nd');
    expect(xmlEscape('₹ नमस्ते'), '₹ नमस्ते');
  });

  test('encodes cells, styles, widths, frozen rows and unique names', () {
    final bytes = const ArchiveXlsxWriter().encode(
      XlsxWorkbook(<XlsxSheet>[
        XlsxSheet(
          name: 'Data',
          frozenRows: 1,
          columnWidths: const <double>[12, 20],
          rows: <List<XlsxCell?>>[
            <XlsxCell?>[
              const XlsxCell.header('Name'),
              null,
              const XlsxCell.header('Amount'),
            ],
            <XlsxCell?>[
              const XlsxCell.text('Tom & <Jerry>'),
              null,
              XlsxCell.rupees(const Money(12345)),
            ],
            <XlsxCell?>[
              XlsxCell.date(const CivilDate(2026, 11, 1)),
              const XlsxCell.number(7),
            ],
          ],
        ),
        const XlsxSheet(name: 'data', rows: <List<XlsxCell?>>[]),
      ]),
    );
    final zip = ZipDecoder().decodeBytes(bytes);
    XmlDocument part(String p) =>
        XmlDocument.parse(utf8.decode(zip.findFile(p)!.readBytes()!));
    final names = part('xl/workbook.xml')
        .findAllElements('sheet')
        .map((XmlElement e) => e.getAttribute('name'))
        .toList();
    expect(names, <String>['Data', 'data (2)']);
    final s1 = part('xl/worksheets/sheet1.xml');
    final cells = <String, XmlElement>{
      for (final c in s1.findAllElements('c')) c.getAttribute('r')!: c,
    };
    expect(cells.keys, <String>['A1', 'C1', 'A2', 'C2', 'A3', 'B3']);
    expect(cells['A2']!.innerText, 'Tom & <Jerry>');
    expect(cells['C2']!.findElements('v').single.innerText, '123.45');
    expect(cells['C2']!.getAttribute('s'), '${XlsxStyle.rupees.index}');
    expect(cells['A3']!.findElements('v').single.innerText, '46327');
    expect(cells['B3']!.findElements('v').single.innerText, '7');
    expect(s1.findAllElements('col'), hasLength(2));
    expect(s1.findAllElements('pane').single.getAttribute('topLeftCell'), 'A2');
    final s2 = part('xl/worksheets/sheet2.xml');
    expect(s2.findAllElements('pane'), isEmpty);
    expect(s2.findAllElements('cols'), isEmpty);
    final types = utf8.decode(
      zip.findFile('[Content_Types].xml')!.readBytes()!,
    );
    expect(types, contains('/xl/worksheets/sheet2.xml'));
  });

  test('a long duplicate name is shortened to fit its suffix', () {
    final long = 'L' * 31;
    final bytes = const ArchiveXlsxWriter().encode(
      XlsxWorkbook(<XlsxSheet>[
        XlsxSheet(name: long, rows: const <List<XlsxCell?>>[]),
        XlsxSheet(name: long, rows: const <List<XlsxCell?>>[]),
      ]),
    );
    final wb = utf8.decode(
      ZipDecoder().decodeBytes(bytes).findFile('xl/workbook.xml')!.readBytes()!,
    );
    expect(wb, contains('${'L' * 27} (2)'));
  });

  test('an empty workbook is rejected', () {
    expect(
      () => const ArchiveXlsxWriter().encode(const XlsxWorkbook(<XlsxSheet>[])),
      throwsArgumentError,
    );
  });
}
