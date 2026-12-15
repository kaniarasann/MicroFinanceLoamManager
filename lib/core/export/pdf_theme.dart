/// Print tokens for PDF exports (Sprint 9d): colours from [AppColors] and a
/// type scale in points. Kept here, beside the other export code, so
/// screens and widgets never hold a font size.
library;

import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../theme/app_theme.dart';

/// The widest advance among the digits 0–9 of [font], in em.
double widestDigitEm(Uint8List font) {
  final ttf = TtfParser(ByteData.sublistView(font));
  var widest = 0.0;
  for (var c = 0x30; c <= 0x39; c++) {
    final glyph = ttf.charToGlyphIndexMap[c];
    final w = glyph == null ? 0.0 : ttf.glyphInfoMap[glyph]?.advanceWidth ?? 0;
    if (w > widest) widest = w;
  }
  return widest;
}

/// PDF colours (from the app tokens) and type scale (points; A4 is 595pt
/// wide, so the app's dp sizes are scaled down to print sizes here).
final class PdfReportTheme {
  PdfReportTheme({
    required this.regular,
    required this.semiBold,
    required this.headline,
    required this.regularDigitEm,
    required this.semiBoldDigitEm,
    this.textScale = 1,
  });

  /// Multiplies every font size (1.3 = the 1.3× check of E-5). Tables
  /// wrap, so a larger scale makes rows taller, never cuts text.
  final double textScale;

  final pw.Font regular;
  final pw.Font semiBold;
  final pw.Font headline;

  /// Widest digit advance (em) of each Inter weight: the slot every digit
  /// gets in [tabular].
  final double regularDigitEm;
  final double semiBoldDigitEm;

  /// [text] with tabular figures. The `pdf` package does not apply the
  /// OpenType `tnum` feature, so each digit is centred in a slot as wide
  /// as the widest digit; other characters keep their natural width.
  pw.Widget tabular(
    String text,
    pw.TextStyle style,
    double digitEm, {
    bool alignEnd = false,
    bool wrap = false,
  }) {
    final slot = style.fontSize! * digitEm;
    final parts = <pw.Widget>[];
    final run = StringBuffer();
    void flush() {
      if (run.isEmpty) return;
      parts.add(pw.Text(run.toString(), style: style));
      run.clear();
    }

    for (final rune in text.runes) {
      if (rune >= 0x30 && rune <= 0x39) {
        flush();
        parts.add(
          pw.SizedBox(
            width: slot,
            child: pw.Text(
              String.fromCharCode(rune),
              style: style,
              textAlign: pw.TextAlign.center,
            ),
          ),
        );
      } else {
        run.writeCharCode(rune);
      }
    }
    flush();
    if (wrap) {
      return pw.Wrap(
        alignment: alignEnd ? pw.WrapAlignment.end : pw.WrapAlignment.start,
        children: parts,
      );
    }
    return pw.Row(
      mainAxisSize: alignEnd ? pw.MainAxisSize.max : pw.MainAxisSize.min,
      mainAxisAlignment: alignEnd
          ? pw.MainAxisAlignment.end
          : pw.MainAxisAlignment.start,
      children: parts,
    );
  }

  static PdfColor _c(Color c) => PdfColor.fromInt(c.toARGB32());

  // Chart colours (G-3): the neutral due bar, sage collected, and the
  // status hues for promise outcomes, each always beside its label.
  static final PdfColor chartDue = _c(AppColors.chartDue);
  static final PdfColor upcoming = _c(AppColors.upcoming);
  static final PdfColor neutral = _c(AppColors.textTertiary);
  static final PdfColor track = _c(AppColors.track);

  static final PdfColor primary = _c(AppColors.primary);
  static final PdfColor surface = _c(AppColors.surface);
  static final PdfColor border = _c(AppColors.border);
  static final PdfColor collected = _c(AppColors.collected);
  static final PdfColor overdue = _c(AppColors.overdue);
  static final PdfColor upcomingTint = _c(AppColors.upcomingTint);
  static final PdfColor pressed = _c(AppColors.background);
  static final PdfColor textPrimary = _c(AppColors.textPrimary);
  static final PdfColor textSecondary = _c(AppColors.textSecondary);

  // Print sizes in points.
  static const double margin = 36;
  static const double brandSize = 30;
  static const double radius = AppRadii.base;
  static const double rule = 1.2;
  static const double gapXs = AppSpacing.xs;
  static const double gapSm = AppSpacing.sm;
  static const double gapMd = 12;
  static const double gapLg = 18;
  static const double sizeBody = 8.5;
  static const double sizeMuted = 7.5;
  static const double sizeSection = 9.5;
  static const double sizeBrand = 15;
  static const double sizeCompany = 13;
  static const double sizeFigure = 15;

  pw.TextStyle get brand => pw.TextStyle(
    font: headline,
    fontSize: sizeBrand * textScale,
    color: primary,
  );
  pw.TextStyle get company => pw.TextStyle(
    font: headline,
    fontSize: sizeCompany * textScale,
    color: primary,
  );

  /// Inter, which has the `₹` glyph, for every amount and count.
  pw.TextStyle get figure =>
      pw.TextStyle(font: semiBold, fontSize: sizeFigure * textScale);
  pw.TextStyle get bodyStrong => pw.TextStyle(
    font: semiBold,
    fontSize: sizeBody * textScale,
    color: textPrimary,
  );
  pw.TextStyle get muted => pw.TextStyle(
    font: regular,
    fontSize: sizeMuted * textScale,
    color: textSecondary,
  );
  pw.TextStyle get sectionTitle => pw.TextStyle(
    font: semiBold,
    fontSize: sizeSection * textScale,
    color: textSecondary,
  );
  pw.TextStyle get tableHeader => pw.TextStyle(
    font: semiBold,
    fontSize: sizeBody * textScale,
    color: textSecondary,
  );
  pw.TextStyle get tableCell => pw.TextStyle(
    font: regular,
    fontSize: sizeBody * textScale,
    color: textPrimary,
  );
  pw.TextStyle get tableTotal => pw.TextStyle(
    font: semiBold,
    fontSize: sizeBody * textScale,
    color: textPrimary,
  );

  /// Chart axis labels: muted, tabular slots not needed (short ₹ form).
  pw.TextStyle get axis => pw.TextStyle(
    font: regular,
    fontSize: sizeMuted * textScale,
    color: textSecondary,
  );
}
