import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/export/csv_writer.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';

void main() {
  test('fields are quoted only when needed, quotes doubled', () {
    expect(csvField('plain'), 'plain');
    expect(csvField(''), '');
    expect(csvField('a,b'), '"a,b"');
    expect(csvField('say "hi"'), '"say ""hi"""');
    expect(csvField('line\nbreak'), '"line\nbreak"');
    expect(csvField('cr\rhere'), '"cr\rhere"');
  });

  test('rows end with CRLF', () {
    expect(
      encodeCsv(<List<String>>[
        <String>['A', 'B'],
        <String>['1,5', 'x'],
      ]),
      'A,B\r\n"1,5",x\r\n',
    );
    expect(encodeCsv(const <List<String>>[]), '');
  });

  test('bytes are UTF-8 with a BOM', () {
    final bytes = encodeCsvBytes(<List<String>>[
      <String>['Meena · Loan #04'],
    ]);
    expect(bytes.sublist(0, 3), utf8Bom);
    expect(utf8.decode(bytes.sublist(3)), 'Meena · Loan #04\r\n');
  });

  test('rupees: 2 decimals, no symbol, no grouping, ASCII minus', () {
    expect(csvRupees(Money.zero), '0.00');
    expect(csvRupees(const Money(5)), '0.05');
    expect(csvRupees(const Money(123456789)), '1234567.89');
    expect(csvRupees(const Money.fromRupees(100000)), '100000.00');
    expect(csvRupees(const Money(-5)), '-0.05');
    expect(csvRupees(const Money(-123450)), '-1234.50');
  });

  test('dates are yyyy-MM-dd', () {
    expect(csvDate(const CivilDate(2026, 6, 5)), '2026-06-05');
  });

  test('free text that a spreadsheet would run as a formula is defused', () {
    expect(csvText(''), '');
    expect(csvText('Fuel'), 'Fuel');
    for (final s in <String>['=1+1', '+91', '-5', '@x', '\tx', '\rx']) {
      expect(csvText(s), "'$s");
    }
  });
}
