import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/export/xlsx_writer.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/features/reports/data/pdf_report_renderer.dart';
import 'package:nordic_ledger/features/reports/data/report_format.dart';
import 'package:nordic_ledger/features/reports/data/xlsx_report_renderer.dart';
import 'package:nordic_ledger/features/reports/presentation/widgets/report_preview_card.dart';

import 'report_interest_sample.dart';
import 'report_sample.dart';

Uint8List _asset(String path) => File(path).readAsBytesSync();

num _rupees(Money m) => m.paise / 100;

XlsxSheet _sheet(XlsxWorkbook b, String name) =>
    b.sheets.singleWhere((XlsxSheet s) => s.name == name);

/// The row whose first cell text is [label].
List<XlsxCell?> _row(XlsxSheet s, String label) => s.rows.singleWhere(
  (List<XlsxCell?> r) => r.isNotEmpty && r.first?.text == label,
);

int _col(XlsxSheet s, String header) =>
    s.rows.first.indexWhere((XlsxCell? c) => c?.text == header);

num _sumCol(XlsxSheet s, int col) => s.rows
    .skip(1)
    .take(s.rows.length - 2)
    .map((List<XlsxCell?> r) => col < r.length ? r[col]?.number ?? 0 : 0)
    .fold<num>(0, (num a, num b) => a + b);

void main() {
  final m = interestSampleModel();

  group('model (sample with interest loans)', () {
    test('the split totals of the sample', () {
      final s = m.summary;
      expect(m.hasInterestLoans, isTrue);
      expect(s.interestCollected, const Money.fromRupees(792));
      expect(s.principalCollected, const Money.fromRupees(308));
      expect(s.interestCapitalised, const Money.fromRupees(200));
      // ₹200 waived by the 12 Nov action + the waiver's interest share.
      final waiver = m.waivers.singleWhere((WaiverRow w) => w.hasSplit);
      expect(s.interestWaived, const Money.fromRupees(200) + waiver.interest!);
      expect(waiver.interest! + waiver.principal!, waiver.amount);
      // The upfront figures are those of the upfront sample + ₹1,100 cash.
      final upfront = sampleModel().summary;
      expect(s.collected, upfront.collected + const Money.fromRupees(1100));
      expect(s.disbursed, upfront.disbursed);
    });

    test('interestSplitLines mirrors the summary; none for upfront', () {
      final lines = interestSplitLines(m);
      expect(lines.map((InterestSplitLine l) => l.amount).toList(), <Money>[
        m.summary.interestCollected,
        m.summary.principalCollected,
        m.summary.interestWaived,
        m.summary.interestCapitalised,
      ]);
      expect(interestSplitLines(sampleModel()), isEmpty);
      expect(interestSplitLines(emptyModel()), isEmpty);
    });
  });

  group('XLSX parity', () {
    final book = const XlsxReportRenderer().buildWorkbook(m);

    test('summary lines equal the model', () {
      final summary = _sheet(book, 'Summary');
      for (final l in interestSplitLines(m)) {
        expect(_row(summary, l.label)[1]!.number, _rupees(l.amount));
      }
      expect(_row(summary, 'Interest loans').first!.style, XlsxStyle.bold);
    });

    test('collections columns sum to the model totals', () {
      final c = _sheet(book, 'Collections');
      final iCol = _col(c, 'Interest');
      final pCol = _col(c, 'Principal');
      expect(iCol, greaterThan(0));
      expect(_sumCol(c, iCol), _rupees(m.summary.interestCollected));
      expect(_sumCol(c, pCol), _rupees(m.summary.principalCollected));
      final total = c.rows.last;
      expect(total[iCol]!.number, _rupees(m.summary.interestCollected));
      expect(total[pCol]!.number, _rupees(m.summary.principalCollected));
      // Upfront rows leave the split blank.
      final upfrontRows = c.rows
          .skip(1)
          .where(
            (List<XlsxCell?> r) =>
                r[1]?.text != null && r.length > iCol && r[iCol] == null,
          );
      expect(upfrontRows, isNotEmpty);
    });

    test('waivers and interest actions sheets', () {
      final w = _sheet(book, 'Waivers');
      final iCol = _col(w, 'Interest');
      final waiverInterest = Money.sum(
        m.waivers.map((WaiverRow x) => x.interest ?? Money.zero),
      );
      expect(_sumCol(w, iCol), _rupees(waiverInterest));
      expect(w.rows.last[iCol]!.number, _rupees(waiverInterest));

      final a = _sheet(book, 'Interest actions');
      expect(a.rows, hasLength(m.interestActions.length + 2));
      final actionTotal = Money.sum(
        m.interestActions.map((InterestActionRow x) => x.amount),
      );
      expect(a.rows.last[5]!.number, _rupees(actionTotal));
      expect(
        actionTotal,
        m.summary.interestCapitalised +
            m.summary.interestWaived -
            Money.sum(m.waivers.map((WaiverRow x) => x.interest ?? Money.zero)),
      );
    });

    test('an upfront-only workbook has none of the interest output', () {
      final upfront = const XlsxReportRenderer().buildWorkbook(sampleModel());
      expect(
        upfront.sheets.map((XlsxSheet s) => s.name),
        isNot(contains('Interest actions')),
      );
      for (final s in upfront.sheets) {
        for (final r in s.rows) {
          for (final c in r) {
            expect(
              c?.text,
              isNot(anyOf('Interest', 'Principal', 'Interest loans')),
            );
          }
        }
      }
      // The encoded file still renders.
      expect(const XlsxReportRenderer().render(m), isNotEmpty);
    });
  });

  group('PDF', () {
    test('renders the interest sample', () async {
      final bytes = await const PdfReportRenderer().render(
        m,
        PdfFontBytes(
          regular: _asset(PdfFontAssets.interRegular),
          semiBold: _asset(PdfFontAssets.interSemiBold),
          headline: _asset(PdfFontAssets.jakartaBold),
        ),
      );
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    });
  });

  group('preview', () {
    Future<void> pump(WidgetTester tester, ReportModel model) =>
        tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ReportPreviewCard(model: model),
              ),
            ),
          ),
        );

    testWidgets('lists the interest split for interest loans', (
      WidgetTester tester,
    ) async {
      await pump(tester, m);
      expect(
        find.byKey(const ValueKey<String>('report_interest_split')),
        findsOneWidget,
      );
      expect(find.text('₹792'), findsOneWidget);
      expect(find.text('₹308'), findsOneWidget);
    });

    testWidgets('shows nothing new for an upfront-only report', (
      WidgetTester tester,
    ) async {
      await pump(tester, sampleModel());
      expect(
        find.byKey(const ValueKey<String>('report_interest_split')),
        findsNothing,
      );
    });
  });
}
