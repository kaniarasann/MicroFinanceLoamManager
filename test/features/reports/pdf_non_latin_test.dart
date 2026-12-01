import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_builder.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/features/reports/data/pdf_report_renderer.dart';

import '../../domain/reports/report_fixtures.dart';

void main() {
  // Inter has no Tamil or Devanagari glyphs and the pdf package does not
  // shape Indic scripts: such names print blank in the PDF (the Excel file
  // keeps them). The export must still succeed.
  test('names in Indic scripts or emoji do not break the PDF', () async {
    final fonts = PdfFontBytes(
      regular: File(PdfFontAssets.interRegular).readAsBytesSync(),
      semiBold: File(PdfFontAssets.interSemiBold).readAsBytesSync(),
      headline: File(PdfFontAssets.jakartaBold).readAsBytesSync(),
    );
    final m = buildReport(
      data: ReportData(
        transactions: <LedgerTransaction>[
          tx(
            'p',
            type: TxType.payment,
            amount: 100,
            on: const CivilDate(2026, 11, 5),
            mode: PaymentMode.cash,
            borrower: 'மீனா सुरेश 😀',
          ),
        ],
        createdContracts: <Contract>[contract('c', borrower: 'மீனா सुरेश')],
        cancelledContracts: const <Contract>[],
      ),
      range: november,
      sections: ReportSection.defaults,
      meta: ReportMeta(
        companyName: 'ஸ்ரீ லட்சுமி',
        generatedBy: 'கனி',
        generatedAt: DateTime(2026, 11, 30),
      ),
    );
    final b = await const PdfReportRenderer().render(m, fonts);
    expect(b, isNotEmpty);
  });
}
