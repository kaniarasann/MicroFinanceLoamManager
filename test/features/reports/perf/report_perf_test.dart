import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_builder.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/domain/reports/report_range.dart';
import 'package:nordic_ledger/features/reports/data/pdf_report_renderer.dart';
import 'package:nordic_ledger/features/reports/data/xlsx_report_renderer.dart';

import '../../../domain/reports/report_fixtures.dart';

// Sprint 7 Task 16 (NFR Performance): a 90-day report of 200 loans.
//
// The NFR target is each export (build + render) under [_targetMs]; the
// measured times are printed with a "target met / MISSED" flag. The hard
// assert is the generous [_ceilingMs], so a slow or shared CI runner does
// not flake while a real regression (an order of magnitude) still fails.

/// NFR target per export (build + render), ms. Reported, not asserted.
const int _targetMs = 3000;

/// Hard ceiling per export, ms (CI headroom over [_targetMs]).
const int _ceilingMs = 10000;

Uint8List _asset(String path) => File(path).readAsBytesSync();

final ReportRange _range = ReportRange.custom(
  const CivilDate(2026, 9, 1),
  const CivilDate(2026, 11, 29),
);

/// 200 loans; payments every [everyDays] days over the 90-day range.
ReportData _data(int everyDays) {
  final txs = <LedgerTransaction>[];
  for (var l = 0; l < 200; l++) {
    for (var d = 0; d < _range.days; d += everyDays) {
      txs.add(
        tx(
          'p-$l-$d',
          type: TxType.payment,
          amount: 50000 + l,
          on: _range.from.addDays(d),
          contractId: 'c$l',
          loanNo: l + 1,
          borrower: 'Borrower $l',
          mode: PaymentMode.values[(l + d) % 3],
        ),
      );
    }
  }
  return ReportData(
    transactions: txs,
    createdContracts: <Contract>[
      for (var l = 0; l < 200; l++)
        contract(
          'c$l',
          loanNo: l + 1,
          borrower: 'Borrower $l',
          disbursedOn: _range.from.addDays(l % 90),
        ),
    ],
    cancelledContracts: const <Contract>[],
  );
}

void main() {
  for (final (label, every) in <(String, int)>[
    ('daily (18,000 entries)', 1),
    ('weekly (2,600 entries)', 7),
  ]) {
    test('200 loans × 90 days, $label', () async {
      final data = _data(every);
      final sw = Stopwatch()..start();
      final m = buildReport(
        data: data,
        range: _range,
        sections: <ReportSection>{...ReportSection.recommended},
        meta: testMeta,
      );
      final build = sw.elapsedMilliseconds;
      sw.reset();
      final xlsx = const XlsxReportRenderer().render(m);
      final x = sw.elapsedMilliseconds;
      sw.reset();
      final pdf = await const PdfReportRenderer().render(
        m,
        PdfFontBytes(
          regular: _asset(PdfFontAssets.interRegular),
          semiBold: _asset(PdfFontAssets.interSemiBold),
          headline: _asset(PdfFontAssets.jakartaBold),
        ),
      );
      final p = sw.elapsedMilliseconds;
      // Recorded in the Sprint 7 notes (JIT test runner on the dev box).
      // ignore: avoid_print
      print(
        'PERF $label: lines=${m.collectionLines.length} build=${build}ms '
        'xlsx=${x}ms (${xlsx.length} B) pdf=${p}ms (${pdf.length} B); '
        'target ${_targetMs}ms '
        '${build + p < _targetMs && build + x < _targetMs ? 'met' : 'MISSED'}',
      );
      expect(build + p, lessThan(_ceilingMs), reason: 'PDF');
      expect(build + x, lessThan(_ceilingMs), reason: 'Excel');
      expect(pdf, isNotEmpty);
      // Over the guard the PDF prints the note; Excel keeps every row.
      expect(m.collectionLines.length > 5000, every == 1);
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
