import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/features/reports/application/report_exporter.dart';
import 'package:nordic_ledger/features/reports/data/pdf_report_renderer.dart';
import 'package:nordic_ledger/features/reports/data/report_format.dart';

import 'report_sample.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the bundled PDF fonts load from the asset bundle', () async {
    final fonts = await loadBundledPdfFonts();
    expect(fonts.regular.length, greaterThan(100000));
    expect(fonts.semiBold.length, greaterThan(100000));
    expect(fonts.headline.length, greaterThan(50000));
  });

  test(
    'a real PDF from the bundled fonts, rendered on the calling isolate',
    () async {
      final exporter = ReportExporter(
        share: (Uint8List b, String n, String m) async {},
        loadFonts: loadBundledPdfFonts,
        runPdf: renderReportPdf,
      );
      final bytes = await exporter.render(sampleModel(), ReportFormat.pdf);
      expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
    },
  );

  test('export names the file and passes the MIME type', () async {
    final calls = <String>[];
    final exporter = ReportExporter(
      share: (Uint8List b, String name, String mime) async {
        calls.add('$name|$mime|${b.isNotEmpty}');
      },
      loadFonts: loadBundledPdfFonts,
    );
    await exporter.export(sampleModel(), ReportFormat.xlsx);
    expect(calls.single, startsWith('NordicLedger_Sri_Lakshmi_Finance_'));
    expect(calls.single, endsWith('.xlsx|${ReportFormat.xlsx.mimeType}|true'));
  });
}
