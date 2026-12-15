import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../domain/reports/report_model.dart';
import '../data/pdf_report_renderer.dart';
import '../data/report_format.dart';
import '../data/xlsx_report_renderer.dart';

/// Hands a finished file to the Android share sheet.
typedef ShareFileFn =
    Future<void> Function(Uint8List bytes, String fileName, String mimeType);

/// Renders a PDF job (by default on a background isolate).
typedef PdfRunner = Future<Uint8List> Function(PdfRenderJob job);

/// Renders the Excel file (the platform runs it on a background isolate).
typedef XlsxRunner = Future<Uint8List> Function(ReportModel model);

/// Loads the static PDF fonts.
typedef PdfFontLoader = Future<PdfFontBytes> Function();

/// Renders a [ReportModel] as PDF or Excel and opens the share sheet. The
/// share sheet is the only exit: nothing is uploaded.
class ReportExporter {
  ReportExporter({
    required ShareFileFn share,
    required PdfFontLoader loadFonts,
    PdfRunner? runPdf,
    XlsxRunner? runXlsx,
  }) : _share = share,
       _loadFonts = loadFonts,
       _runPdf = runPdf ?? _pdfInIsolate,
       _runXlsx = runXlsx ?? _xlsxInline;

  /// share_plus, the bundled fonts and a background isolate for the PDF.
  factory ReportExporter.platform() => ReportExporter(
    share: _shareFile,
    loadFonts: loadBundledPdfFonts,
    runXlsx: _xlsxInIsolate,
  );

  final ShareFileFn _share;
  final PdfFontLoader _loadFonts;
  final PdfRunner _runPdf;
  final XlsxRunner _runXlsx;

  /// Renders [model] as [format] and shares it as
  /// `NordicLedger_<company>_<from>_<to>.<ext>`.
  Future<void> export(ReportModel model, ReportFormat format) async {
    final bytes = await render(model, format);
    await _share(
      bytes,
      reportFileName(model.meta.companyName, model.range, format),
      format.mimeType,
    );
  }

  /// The file bytes alone.
  Future<Uint8List> render(ReportModel model, ReportFormat format) async {
    switch (format) {
      case ReportFormat.pdf:
        return _runPdf(PdfRenderJob(model, await _loadFonts()));
      case ReportFormat.xlsx:
        return _runXlsx(model);
    }
  }

  // A 3,000-row month must not jank the UI thread.
  static Future<Uint8List> _pdfInIsolate(PdfRenderJob job) =>
      compute(renderReportPdf, job);

  static Future<Uint8List> _xlsxInline(ReportModel m) async =>
      const XlsxReportRenderer().render(m);

  // An 18,000-row itemised sheet is built off the UI thread too.
  static Future<Uint8List> _xlsxInIsolate(ReportModel m) =>
      compute(renderReportXlsx, m);

  static Future<void> _shareFile(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async {
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[
          XFile.fromData(bytes, mimeType: mimeType, name: fileName),
        ],
        fileNameOverrides: <String>[fileName],
        subject: fileName,
      ),
    );
  }
}

/// The static PDF fonts from the asset bundle.
Future<PdfFontBytes> loadBundledPdfFonts([AssetBundle? bundle]) async {
  final b = bundle ?? rootBundle;
  Future<Uint8List> load(String path) async {
    final data = await b.load(path);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  return PdfFontBytes(
    regular: await load(PdfFontAssets.interRegular),
    semiBold: await load(PdfFontAssets.interSemiBold),
    headline: await load(PdfFontAssets.jakartaBold),
  );
}
