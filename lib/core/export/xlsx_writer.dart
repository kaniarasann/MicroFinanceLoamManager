import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../money/money.dart';
import '../time/civil_date.dart';

/// A minimal spreadsheet model, enough for report exports (Sprint 9d).
///
/// No maintained xlsx package resolves with this Flutter / Dart pin (see
/// the living doc, Section 2), so [ArchiveXlsxWriter] writes SpreadsheetML
/// by hand on `package:archive`. Callers depend on [SpreadsheetWriter], so
/// a package can replace it in one file.
abstract interface class SpreadsheetWriter {
  /// Encodes [workbook] as `.xlsx` bytes.
  Uint8List encode(XlsxWorkbook workbook);
}

/// MIME type of an `.xlsx` file.
const String xlsxMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// The cell styles the writer knows. Their order is the `cellXfs` index.
enum XlsxStyle {
  /// General.
  plain,

  /// Bold on a light fill: column headers.
  header,

  /// Bold: totals labels and section titles.
  bold,

  /// Rupees with Indian grouping (`₹1,00,000.00`).
  rupees,

  /// Bold rupees: totals.
  rupeesBold,

  /// `dd mmm yyyy`.
  date,
}

/// One cell. Build with the named constructors.
final class XlsxCell {
  const XlsxCell._(this.style, {this.text, this.number});

  /// Inline text.
  const XlsxCell.text(String value, {XlsxStyle style = XlsxStyle.plain})
    : this._(style, text: value);

  /// A column header (bold, filled).
  const XlsxCell.header(String value) : this._(XlsxStyle.header, text: value);

  /// A plain number (counts).
  const XlsxCell.number(num value, {XlsxStyle style = XlsxStyle.plain})
    : this._(style, number: value);

  /// [money] as a numeric rupee cell (paise / 100) in the Indian format.
  XlsxCell.rupees(Money money, {bool bold = false})
    : this._(
        bold ? XlsxStyle.rupeesBold : XlsxStyle.rupees,
        number: money.paise / 100,
      );

  /// [date] as a real date cell (Excel serial number, date format).
  XlsxCell.date(CivilDate date)
    : this._(XlsxStyle.date, number: excelSerial(date));

  final XlsxStyle style;

  /// Set for text cells.
  final String? text;

  /// Set for numeric and date cells.
  final num? number;
}

/// One worksheet.
final class XlsxSheet {
  const XlsxSheet({
    required this.name,
    required this.rows,
    this.columnWidths = const <double>[],
    this.frozenRows = 0,
  });

  /// At most 31 characters, none of `[]:*?/\` (see [safeSheetName]).
  final String name;

  /// Rows top to bottom; a null cell is left empty.
  final List<List<XlsxCell?>> rows;

  /// Widths in characters, from column A.
  final List<double> columnWidths;

  /// Rows kept visible while scrolling (1 = a header row).
  final int frozenRows;
}

final class XlsxWorkbook {
  const XlsxWorkbook(this.sheets);

  final List<XlsxSheet> sheets;
}

/// Days since 1899-12-30, the Excel (1900 system) date serial of [date].
int excelSerial(CivilDate date) => DateTime.utc(
  date.year,
  date.month,
  date.day,
).difference(DateTime.utc(1899, 12, 30)).inDays;

/// `A`, `B`, … `Z`, `AA` … for the zero-based column [index].
String columnName(int index) {
  var n = index + 1;
  final chars = <int>[];
  while (n > 0) {
    chars.insert(0, 65 + (n - 1) % 26);
    n = (n - 1) ~/ 26;
  }
  return String.fromCharCodes(chars);
}

/// [name] made valid for a worksheet: forbidden characters replaced, at
/// most 31 characters, never empty.
String safeSheetName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[\[\]:*?/\\]'), '-').trim();
  if (cleaned.isEmpty) return 'Sheet';
  return cleaned.length > 31 ? cleaned.substring(0, 31) : cleaned;
}

/// Escapes [value] for XML text and attributes, dropping the control
/// characters XML 1.0 does not allow.
String xmlEscape(String value) {
  final out = StringBuffer();
  for (final rune in value.runes) {
    switch (rune) {
      case 0x26:
        out.write('&amp;');
      case 0x3C:
        out.write('&lt;');
      case 0x3E:
        out.write('&gt;');
      case 0x22:
        out.write('&quot;');
      case 0x27:
        out.write('&apos;');
      case 0x09 || 0x0A || 0x0D:
        out.writeCharCode(rune);
      default:
        if (rune >= 0x20) out.writeCharCode(rune);
    }
  }
  return out.toString();
}

/// Indian-grouped rupee format: crores, then lakhs, then thousands.
const String indianRupeeFormat =
    r'[>=10000000]"₹"##\,##\,##\,##0.00;'
    r'[>=100000]"₹"##\,##\,##0.00;'
    r'"₹"##,##0.00';

/// Writes SpreadsheetML parts into a zip with `package:archive`:
/// inline strings (no shared-strings part), a fixed style sheet
/// ([XlsxStyle]), frozen header rows and column widths.
final class ArchiveXlsxWriter implements SpreadsheetWriter {
  const ArchiveXlsxWriter();

  static const String _main =
      'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  static const String _rel =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const String _pkgRel =
      'http://schemas.openxmlformats.org/package/2006/relationships';
  static const String _xmlHead =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';

  @override
  Uint8List encode(XlsxWorkbook workbook) {
    if (workbook.sheets.isEmpty) {
      throw ArgumentError('A workbook needs at least one sheet.');
    }
    final archive = Archive()
      ..addFile(
        ArchiveFile.string('[Content_Types].xml', _contentTypes(workbook)),
      )
      ..addFile(ArchiveFile.string('_rels/.rels', _rootRels))
      ..addFile(ArchiveFile.string('xl/workbook.xml', _workbookXml(workbook)))
      ..addFile(
        ArchiveFile.string(
          'xl/_rels/workbook.xml.rels',
          _workbookRels(workbook),
        ),
      )
      ..addFile(ArchiveFile.string('xl/styles.xml', _styles));
    for (var i = 0; i < workbook.sheets.length; i++) {
      archive.addFile(
        ArchiveFile.string(
          'xl/worksheets/sheet${i + 1}.xml',
          _sheetXml(workbook.sheets[i]),
        ),
      );
    }
    return ZipEncoder().encodeBytes(archive);
  }

  String _contentTypes(XlsxWorkbook wb) {
    final b = StringBuffer(_xmlHead)
      ..write(
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/'
        'content-types">'
        '<Default Extension="rels" ContentType="application/'
        'vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/'
        'vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/'
        'vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>',
      );
    for (var i = 1; i <= wb.sheets.length; i++) {
      b.write(
        '<Override PartName="/xl/worksheets/sheet$i.xml" '
        'ContentType="application/'
        'vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
      );
    }
    b.write('</Types>');
    return b.toString();
  }

  static const String _rootRels =
      '$_xmlHead<Relationships xmlns="$_pkgRel">'
      '<Relationship Id="rId1" Type="$_rel/officeDocument" '
      'Target="xl/workbook.xml"/></Relationships>';

  String _workbookXml(XlsxWorkbook wb) {
    final b = StringBuffer(_xmlHead)
      ..write('<workbook xmlns="$_main" xmlns:r="$_rel"><sheets>');
    final used = <String>{};
    for (var i = 0; i < wb.sheets.length; i++) {
      var name = safeSheetName(wb.sheets[i].name);
      // Sheet names must be unique (case-insensitive).
      final base = name;
      var n = 2;
      while (!used.add(name.toLowerCase())) {
        final suffix = ' ($n)';
        final room = 31 - suffix.length;
        name = (base.length > room ? base.substring(0, room) : base) + suffix;
        n++;
      }
      b.write(
        '<sheet name="${xmlEscape(name)}" sheetId="${i + 1}" '
        'r:id="rId${i + 1}"/>',
      );
    }
    b.write('</sheets></workbook>');
    return b.toString();
  }

  String _workbookRels(XlsxWorkbook wb) {
    final b = StringBuffer(_xmlHead)..write('<Relationships xmlns="$_pkgRel">');
    for (var i = 1; i <= wb.sheets.length; i++) {
      b.write(
        '<Relationship Id="rId$i" Type="$_rel/worksheet" '
        'Target="worksheets/sheet$i.xml"/>',
      );
    }
    final styles = wb.sheets.length + 1;
    b.write(
      '<Relationship Id="rId$styles" Type="$_rel/styles" '
      'Target="styles.xml"/></Relationships>',
    );
    return b.toString();
  }

  /// cellXfs follow [XlsxStyle]'s order.
  static final String _styles =
      '$_xmlHead<styleSheet xmlns="$_main">'
      '<numFmts count="2">'
      '<numFmt numFmtId="164" formatCode="${xmlEscape(indianRupeeFormat)}"/>'
      '<numFmt numFmtId="165" formatCode="dd mmm yyyy"/>'
      '</numFmts>'
      '<fonts count="2">'
      '<font><sz val="11"/><name val="Calibri"/></font>'
      '<font><b/><sz val="11"/><name val="Calibri"/></font>'
      '</fonts>'
      '<fills count="3">'
      '<fill><patternFill patternType="none"/></fill>'
      '<fill><patternFill patternType="gray125"/></fill>'
      '<fill><patternFill patternType="solid"><fgColor rgb="FFEDF2F7"/>'
      '<bgColor indexed="64"/></patternFill></fill>'
      '</fills>'
      '<borders count="1"><border><left/><right/><top/><bottom/>'
      '<diagonal/></border></borders>'
      '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" '
      'borderId="0"/></cellStyleXfs>'
      '<cellXfs count="6">'
      '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" '
      'applyFont="1" applyFill="1"/>'
      '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" '
      'applyFont="1"/>'
      '<xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" '
      'applyNumberFormat="1"/>'
      '<xf numFmtId="164" fontId="1" fillId="0" borderId="0" xfId="0" '
      'applyNumberFormat="1" applyFont="1"/>'
      '<xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" '
      'applyNumberFormat="1"/>'
      '</cellXfs>'
      '<cellStyles count="1"><cellStyle name="Normal" xfId="0" '
      'builtinId="0"/></cellStyles>'
      '</styleSheet>';

  String _sheetXml(XlsxSheet sheet) {
    final b = StringBuffer(_xmlHead)
      ..write('<worksheet xmlns="$_main" xmlns:r="$_rel">');
    if (sheet.frozenRows > 0) {
      final top = 'A${sheet.frozenRows + 1}';
      b.write(
        '<sheetViews><sheetView workbookViewId="0">'
        '<pane ySplit="${sheet.frozenRows}" topLeftCell="$top" '
        'activePane="bottomLeft" state="frozen"/>'
        '<selection pane="bottomLeft" activeCell="$top" sqref="$top"/>'
        '</sheetView></sheetViews>',
      );
    }
    if (sheet.columnWidths.isNotEmpty) {
      b.write('<cols>');
      for (var i = 0; i < sheet.columnWidths.length; i++) {
        b.write(
          '<col min="${i + 1}" max="${i + 1}" '
          'width="${sheet.columnWidths[i]}" customWidth="1"/>',
        );
      }
      b.write('</cols>');
    }
    b.write('<sheetData>');
    for (var r = 0; r < sheet.rows.length; r++) {
      final row = sheet.rows[r];
      b.write('<row r="${r + 1}">');
      for (var c = 0; c < row.length; c++) {
        final cell = row[c];
        if (cell == null) continue;
        final ref = '${columnName(c)}${r + 1}';
        final s = cell.style.index;
        final text = cell.text;
        if (text != null) {
          b.write(
            '<c r="$ref" s="$s" t="inlineStr"><is>'
            '<t xml:space="preserve">${xmlEscape(text)}</t></is></c>',
          );
        } else {
          b.write('<c r="$ref" s="$s"><v>${cell.number}</v></c>');
        }
      }
      b.write('</row>');
    }
    b.write('</sheetData></worksheet>');
    return b.toString();
  }
}
