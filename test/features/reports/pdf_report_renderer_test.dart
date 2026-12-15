import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/inr_format.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/features/reports/data/pdf_report_renderer.dart';
import 'package:nordic_ledger/features/reports/data/report_format.dart';
import 'package:pdf/pdf.dart';

import 'report_sample.dart';

Uint8List _asset(String path) => File(path).readAsBytesSync();

PdfFontBytes _fonts() => PdfFontBytes(
  regular: _asset(PdfFontAssets.interRegular),
  semiBold: _asset(PdfFontAssets.interSemiBold),
  headline: _asset(PdfFontAssets.jakartaBold),
);

/// Page objects in the file ("/Type /Page", not "/Pages").
int _pageCount(Uint8List pdf) =>
    RegExp(r'/Type\s*/Page(?![s\w])').allMatches(latin1.decode(pdf)).length;

void main() {
  group('PDF fonts', () {
    for (final path in PdfFontAssets.all) {
      test('$path is a static TTF with the ₹ glyph', () {
        final ttf = TtfParser(ByteData.sublistView(_asset(path)));
        expect(
          ttf.charToGlyphIndexMap[0x20B9],
          isNotNull,
          reason: '₹ (U+20B9) missing in $path',
        );
        expect(
          ttf.charToGlyphIndexMap[0x2212],
          isNotNull,
          reason: 'minus sign (U+2212) missing in $path',
        );
        // A variable font would carry an fvar table.
        final raw = latin1.decode(_asset(path).sublist(0, 512));
        expect(raw.contains('fvar'), isFalse, reason: '$path is variable');
      });
    }

    test('no bundled PDF font has a paperclip, so the column is text', () {
      // The Attachments column prints "Files" + a number; a 📎 (U+1F4CE)
      // would render as a tofu box with these fonts.
      for (final path in PdfFontAssets.all) {
        final ttf = TtfParser(ByteData.sublistView(_asset(path)));
        expect(ttf.charToGlyphIndexMap[0x1F4CE], isNull, reason: path);
      }
    });

    test('the PDF fonts are bundled as assets', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('- assets/fonts/pdf/'));
    });
  });

  group('render', () {
    test('a full report: non-empty A4 PDF embedding both families', () async {
      final bytes = await const PdfReportRenderer().render(
        sampleModel(),
        _fonts(),
      );
      expect(bytes.length, greaterThan(1000));
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
      final text = latin1.decode(bytes);
      expect(text, contains('Inter'));
      expect(text, contains('PlusJakartaSans'));
      expect(text, contains('FontFile2'));
      expect(_pageCount(bytes), greaterThanOrEqualTo(1));
    });

    test('0 rows and 1 row fit on one page', () async {
      final empty = await const PdfReportRenderer().render(
        emptyModel(),
        _fonts(),
      );
      expect(_pageCount(empty), 1);
      final one = await const PdfReportRenderer().render(
        sampleModel(),
        _fonts(),
      );
      // Sprint 7: the by-mode chart, the richer loan rows (E-2) and the
      // Promised table add about a page.
      expect(_pageCount(one), lessThanOrEqualTo(3));
    });

    test(
      '3,000 loan rows span many pages under the page cap',
      () async {
        final big = await const PdfReportRenderer().render(
          sampleModel(extraLoans: 3000),
          _fonts(),
        );
        final pages = _pageCount(big);
        expect(pages, greaterThan(50));
        expect(pages, lessThan(PdfReportRenderer.maxPages));
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );

    test('renderReportPdf (the compute entry point) renders too', () async {
      final bytes = await renderReportPdf(PdfRenderJob(emptyModel(), _fonts()));
      expect(bytes, isNotEmpty);
    });
  });

  group('shared headlines (PDF summary == preview)', () {
    test('values come from the model through inr_format', () {
      final m = sampleModel();
      final h = reportHeadlines(m);
      expect(h.map((ReportHeadline x) => x.label).toList(), <String>[
        'Loans created',
        'Disbursed',
        'Collected (net of reversals)',
        'Reversed',
        'Rolled over',
        'Cancelled',
      ]);
      expect(h[0].value, '${m.summary.loansCreated}');
      expect(h[1].value, formatInr(m.summary.disbursed));
      expect(h[2].value, '₹1,86,450');
      expect(h[2].tone, HeadlineTone.collected);
      expect(h[3].value, '₹2,000');
      expect(h[4].value, '1 loan');
      expect(h[5].value, '1 loan');
      expect(h[5].caption, 'Duplicate entry, wrong borrower');
      expect(h[5].tone, HeadlineTone.cancelled);
    });

    test('the cancelled caption never uses the Stitch mock wording', () {
      for (final m in <ReportModel>[sampleModel(), emptyModel()]) {
        for (final h in reportHeadlines(m)) {
          expect(h.caption, isNot(contains('Voided')));
          expect(h.caption, isNot(contains('No funds disbursed')));
        }
      }
      expect(reportHeadlines(emptyModel())[5].caption, 'None in this period');
      expect(reportHeadlines(emptyModel())[5].tone, HeadlineTone.neutral);
    });
  });

  group('report_format', () {
    test('file names', () {
      final m = sampleModel();
      expect(
        reportFileName(' Sri Lakshmi & Co. ', m.range, ReportFormat.pdf),
        'NordicLedger_Sri_Lakshmi_Co_2026-11-01_2026-11-30.pdf',
      );
      expect(
        reportFileName('—', m.range, ReportFormat.xlsx),
        'NordicLedger_Company_2026-11-01_2026-11-30.xlsx',
      );
      expect(ReportFormat.pdf.mimeType, 'application/pdf');
      expect(ReportFormat.xlsx.mimeType, contains('spreadsheetml'));
    });

    test('percent, plural, captions, generated line', () {
      expect(formatPercentBps(5910), '59.1%');
      expect(formatPercentBps(10000), '100.0%');
      expect(formatPercentBps(0), '0.0%');
      expect(formatPercentBps(-250), '${minusSign}2.5%');
      expect(shareText(const Money(1), Money.zero), '0.0%');
      expect(plural(1, 'loan'), '1 loan');
      expect(plural(2, 'entry', 'entries'), '2 entries');
      final m = sampleModel();
      expect(
        loansCreatedCaption(m.summary),
        '1 new · 1 onboarded · 1 rollover',
      );
      expect(collectedCaption(m.summary), '4 payments · 1 reversed');
      expect(generatedLine(m.meta), 'Generated 30 Nov 2026, 18:20 IST by Kani');
      expect(collectedCaption(emptyModel().summary), '0 payments');
      expect(loansCreatedCaption(emptyModel().summary), '0 new · 0 onboarded');
    });
  });
}
