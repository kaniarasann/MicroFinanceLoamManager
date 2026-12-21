import 'dart:convert';
import 'dart:typed_data';

import '../money/money.dart';
import '../time/civil_date.dart';

/// A minimal RFC 4180 CSV writer (2026-12-17 run, Task 15): CRLF line
/// ends, fields quoted only when they hold a comma, a quote, CR or LF
/// (quotes doubled), and UTF-8 bytes with a byte-order mark so Excel reads
/// non-ASCII text (names, `·`) correctly.
///
/// Pure Dart (no Flutter): usable in an isolate.

/// MIME type of a `.csv` file.
const String csvMimeType = 'text/csv';

/// The UTF-8 byte-order mark.
const List<int> utf8Bom = <int>[0xEF, 0xBB, 0xBF];

/// [rows] as CSV text: one line per row, each ended by CRLF.
String encodeCsv(List<List<String>> rows) {
  final b = StringBuffer();
  for (final row in rows) {
    b
      ..write(row.map(csvField).join(','))
      ..write('\r\n');
  }
  return b.toString();
}

/// [rows] as UTF-8 bytes with a BOM ([encodeCsv]).
Uint8List encodeCsvBytes(List<List<String>> rows) =>
    Uint8List.fromList(<int>[...utf8Bom, ...utf8.encode(encodeCsv(rows))]);

/// One field, quoted when it must be (RFC 4180).
String csvField(String value) {
  final needsQuotes =
      value.contains(',') ||
      value.contains('"') ||
      value.contains('\r') ||
      value.contains('\n');
  if (!needsQuotes) return value;
  return '"${value.replaceAll('"', '""')}"';
}

/// Free text typed by a user (notes, names), made safe for spreadsheets: a
/// value starting with `=`, `+`, `-`, `@`, a tab or CR would be read as a
/// formula, so it gets a leading `'`. Never use it on amounts.
String csvText(String value) {
  if (value.isEmpty) return value;
  const risky = <String>{'=', '+', '-', '@', '\t', '\r'};
  return risky.contains(value[0]) ? "'$value" : value;
}

/// [money] as plain rupees with 2 decimals: no `₹`, no grouping, an ASCII
/// `-` when negative (`12345.67`, `-0.05`, `0.00`).
String csvRupees(Money money) {
  final sign = money.isNegative ? '-' : '';
  final abs = money.paise.abs();
  final paise = (abs % 100).toString().padLeft(2, '0');
  return '$sign${abs ~/ 100}.$paise';
}

/// [date] as `yyyy-MM-dd`.
String csvDate(CivilDate date) => date.toString();
