import 'dart:typed_data';

import '../../../core/export/xlsx_writer.dart';
import '../../../core/money/money.dart';
import '../../../domain/models/promise.dart' show PromiseOutcome;
import '../../../domain/reports/report_charts.dart';
import '../../../domain/reports/report_model.dart';
import '../../contracts/application/loan_label.dart';
import 'report_format.dart';

/// Top-level entry point for `compute()`.
Uint8List renderReportXlsx(ReportModel model) =>
    const XlsxReportRenderer().render(model);

/// Renders a [ReportModel] as an `.xlsx` workbook (Sprint 9d).
///
/// Sheets: Summary (always), then one per included section: Loans created,
/// Disbursements, Collections (every payment and reversal), Collections
/// itemised (Sprint 7: time, ref, phone, mode reference), Waivers (when
/// any), Interest actions (when any), Rollovers, Cancelled, Promises,
/// Overdue and Promised, then the chart data tables (the PDF charts'
/// figures). Each section sheet has a totals row. Interest-loan split rows and columns appear only when the report
/// has an interest-loan entry. Amounts are numeric
/// rupee cells in the Indian format; dates are real date cells; header rows
/// are frozen.
class XlsxReportRenderer {
  const XlsxReportRenderer({
    SpreadsheetWriter writer = const ArchiveXlsxWriter(),
  }) : _writer = writer;

  final SpreadsheetWriter _writer;

  Uint8List render(ReportModel m) => _writer.encode(buildWorkbook(m));

  /// The workbook before encoding (tests read the cells from here too).
  XlsxWorkbook buildWorkbook(ReportModel m) => XlsxWorkbook(<XlsxSheet>[
    _summary(m),
    if (m.includes(ReportSection.loansCreated)) _loansCreated(m),
    if (m.includes(ReportSection.disbursements)) _disbursements(m),
    if (m.includes(ReportSection.collections)) _collections(m),
    if (m.includes(ReportSection.collectionsItemised)) _itemised(m),
    if (m.includes(ReportSection.collections) && m.waivers.isNotEmpty)
      _waivers(m),
    if (m.includes(ReportSection.collections) && m.interestActions.isNotEmpty)
      _interestActions(m),
    if (m.includes(ReportSection.rollovers)) _rollovers(m),
    if (m.includes(ReportSection.cancelled)) _cancelled(m),
    if (m.includes(ReportSection.promises)) _promises(m),
    if (m.overdue != null) ...<XlsxSheet>[
      _overdue(m.overdue!),
      _promised(m.overdue!),
    ],
    // The PDF charts' figures as tables (G-3; no native Excel charts).
    if (m.includes(ReportSection.collectionsItemised)) _dailyChartData(m),
    if (m.includes(ReportSection.collections)) _modeChartData(m),
    if (m.includes(ReportSection.promises)) _promiseChartData(m),
  ]);

  /// Sheet names of the chart data tables.
  static const String dailyChartSheet = 'Chart daily due vs collected';
  static const String modeChartSheet = 'Chart collections by mode';
  static const String promiseChartSheet = 'Chart promise outcomes';

  static const XlsxCell? _gap = null;

  static XlsxCell _t(String v) => XlsxCell.text(v);
  static XlsxCell _b(String v) => XlsxCell.text(v, style: XlsxStyle.bold);
  static XlsxCell _n(int v) => XlsxCell.number(v);
  static XlsxCell _r(Money v, {bool bold = false}) =>
      XlsxCell.rupees(v, bold: bold);

  XlsxSheet _summary(ReportModel m) {
    final s = m.summary;
    final rows = <List<XlsxCell?>>[
      <XlsxCell?>[_b('Nordic Ledger report')],
      <XlsxCell?>[_t('Company'), _t(m.meta.companyName)],
      <XlsxCell?>[
        _t('Range'),
        XlsxCell.date(m.range.from),
        XlsxCell.date(m.range.to),
      ],
      <XlsxCell?>[_t('Generated'), _t(generatedLine(m.meta))],
      if (!m.complete) <XlsxCell?>[_b(ReportModel.incompleteNotice)],
      <XlsxCell?>[],
      <XlsxCell?>[
        const XlsxCell.header('Figure'),
        const XlsxCell.header('Value'),
      ],
      <XlsxCell?>[_b('Loans created'), _n(s.loansCreated)],
      <XlsxCell?>[_t('New'), _n(s.newLoans)],
      <XlsxCell?>[_t('Onboarded'), _n(s.onboardedLoans)],
      <XlsxCell?>[_t('Rollover'), _n(s.rolloverLoans)],
      <XlsxCell?>[
        _t('Entered in range and cancelled since (not counted)'),
        _n(s.cancelledCreated),
      ],
      <XlsxCell?>[_b('Disbursed'), _r(s.disbursed, bold: true)],
      <XlsxCell?>[_t('Disbursements'), _n(s.disbursementCount)],
      <XlsxCell?>[
        _b('Collected (net of reversals)'),
        _r(s.collected, bold: true),
      ],
      <XlsxCell?>[_t('Payments'), _n(s.paymentCount)],
      <XlsxCell?>[_t('Reversed'), _r(s.reversed)],
      <XlsxCell?>[_t('Reversals'), _n(s.reversalCount)],
      <XlsxCell?>[_t('Of which onboarding cash'), _r(s.onboardingCash)],
      <XlsxCell?>[_t('Waived (not cash)'), _r(s.waived)],
      // Interest loans only (Sprint 11d); none for an upfront-only report.
      if (m.hasInterestLoans) <XlsxCell?>[_b('Interest loans')],
      for (final l in interestSplitLines(m))
        <XlsxCell?>[_t(l.label), _r(l.amount)],
      <XlsxCell?>[_b('Rolled over'), _n(s.rolloverCount)],
      <XlsxCell?>[
        _t('Settled into new loans (not cash)'),
        _r(s.rolloverSettled),
      ],
      <XlsxCell?>[_t('Net cash on new loans'), _r(s.rolloverNetCash)],
      <XlsxCell?>[_b('Cancelled'), _n(s.cancelledCount)],
      <XlsxCell?>[],
      <XlsxCell?>[
        const XlsxCell.header('Collections by mode'),
        const XlsxCell.header('Payments'),
        const XlsxCell.header('Reversals'),
        const XlsxCell.header('Received'),
        const XlsxCell.header('Reversed'),
        const XlsxCell.header('Net'),
      ],
      for (final t in m.collectionsByMode)
        <XlsxCell?>[
          _t(t.label),
          _n(t.paymentCount),
          _n(t.reversalCount),
          _r(t.gross),
          _r(t.reversed),
          _r(t.net),
        ],
      <XlsxCell?>[
        _b('Total collected'),
        _n(s.paymentCount),
        _n(s.reversalCount),
        _r(s.collected + s.reversed, bold: true),
        _r(s.reversed, bold: true),
        _r(s.collected, bold: true),
      ],
      if (m.overdue != null) ...<List<XlsxCell?>>[
        <XlsxCell?>[],
        <XlsxCell?>[_b('Overdue snapshot'), XlsxCell.date(m.overdue!.asOf)],
        <XlsxCell?>[_t('Overdue loans'), _n(m.overdue!.loans.length)],
        <XlsxCell?>[_t('Overdue amount'), _r(m.overdue!.total, bold: true)],
      ],
      <XlsxCell?>[],
      <XlsxCell?>[_t('Amounts in Indian rupees. Dates in IST.')],
    ];
    return XlsxSheet(
      name: 'Summary',
      rows: rows,
      columnWidths: const <double>[44, 18, 14, 16, 16, 16],
    );
  }

  /// The E-2 terms columns (headers).
  static const List<String> _termsHeaders = <String>[
    'Loan type',
    'Frequency',
    'Periods',
    'Rate % per period',
    'Upfront interest',
    'First due',
    'Guarantor',
  ];

  static const List<double> _termsWidths = <double>[11, 14, 9, 10, 16, 14, 22];

  /// The E-2 terms cells: periods and rate are numbers (blank when
  /// open-ended or not an interest loan), upfront interest is rupees.
  static List<XlsxCell?> _termsCells(LoanTerms? t) {
    if (t == null) return List<XlsxCell?>.filled(_termsHeaders.length, _gap);
    return <XlsxCell?>[
      _t(loanKindLabel(t.contractKind)),
      _t(frequencyLabel(t.frequency)),
      t.isOpenEnded ? _t('Open-ended') : _n(t.periodCount),
      t.interestRateBps == null
          ? _gap
          : XlsxCell.number(t.interestRateBps! / 100),
      t.upfrontInterest == null ? _gap : _r(t.upfrontInterest!),
      XlsxCell.date(t.firstDueDate),
      t.guarantor == null ? _gap : _t(t.guarantor!),
    ];
  }

  XlsxSheet _loansCreated(ReportModel m) {
    final counted = m.loansCreated.where((CreatedLoanRow r) => !r.cancelled);
    return XlsxSheet(
      name: 'Loans created',
      frozenRows: 1,
      columnWidths: const <double>[
        14,
        10,
        28,
        12,
        16,
        14,
        16,
        14,
        18,
        12,
        18,
        ..._termsWidths,
      ],
      rows: <List<XlsxCell?>>[
        _headers(<String>[
          'Date',
          'Loan #',
          'Borrower',
          'Type',
          'Sanctioned',
          'Upfront',
          'Net disbursed',
          'Disbursed on',
          'Created by',
          'Status',
          'Phone',
          ..._termsHeaders,
        ]),
        for (final r in m.loansCreated)
          <XlsxCell?>[
            XlsxCell.date(r.date),
            _t(loanNumber(r.loanNo)),
            _t(r.borrowerName),
            _t(r.kind.label),
            _r(r.sanctioned),
            _r(r.upfront),
            _r(r.netDisbursed),
            XlsxCell.date(r.disbursedOn),
            _t(r.createdBy),
            r.cancelled ? _t('Cancelled') : _gap,
            _t(reportPhone(r.borrowerPhoneE164)),
            ..._termsCells(r.terms),
          ],
        <XlsxCell?>[
          _b('Total (excluding cancelled)'),
          _gap,
          _gap,
          _gap,
          _r(
            Money.sum(counted.map((CreatedLoanRow r) => r.sanctioned)),
            bold: true,
          ),
          _r(
            Money.sum(counted.map((CreatedLoanRow r) => r.upfront)),
            bold: true,
          ),
          _r(
            Money.sum(counted.map((CreatedLoanRow r) => r.netDisbursed)),
            bold: true,
          ),
        ],
      ],
    );
  }

  XlsxSheet _disbursements(ReportModel m) => XlsxSheet(
    name: 'Disbursements',
    frozenRows: 1,
    columnWidths: const <double>[14, 10, 28, 12, 16, 18, 18, ..._termsWidths],
    rows: <List<XlsxCell?>>[
      _headers(<String>[
        'Date',
        'Loan #',
        'Borrower',
        'Type',
        'Amount',
        'Recorded by',
        'Phone',
        ..._termsHeaders,
      ]),
      for (final r in m.disbursements)
        <XlsxCell?>[
          XlsxCell.date(r.date),
          _t(loanNumber(r.loanNo)),
          _t(r.borrowerName),
          _t(r.kind.label),
          _r(r.amount),
          _t(r.recordedBy),
          _t(reportPhone(r.borrowerPhoneE164)),
          ..._termsCells(r.terms),
        ],
      <XlsxCell?>[
        _b('Total'),
        _gap,
        _gap,
        _gap,
        _r(m.summary.disbursed, bold: true),
      ],
    ],
  );

  XlsxSheet _collections(ReportModel m) {
    // Interest loans (Sprint 11d): two more columns, only when the range
    // has an interest-loan entry; upfront rows leave them blank.
    final split = m.hasInterestLoans;
    return XlsxSheet(
      name: 'Collections',
      frozenRows: 1,
      columnWidths: <double>[
        14,
        10,
        28,
        12,
        12,
        16,
        18,
        14,
        12,
        if (split) ...<double>[16, 16],
      ],
      rows: <List<XlsxCell?>>[
        _headers(<String>[
          'Date',
          'Loan #',
          'Borrower',
          'Type',
          'Mode',
          'Amount',
          'Recorded by',
          'Source',
          'Attachments',
          if (split) ...<String>['Interest', 'Principal'],
        ]),
        for (final i in m.collectionItems)
          <XlsxCell?>[
            XlsxCell.date(i.date),
            _t(loanNumber(i.loanNo)),
            _t(i.borrowerName),
            _t(i.kind.label),
            _t(modeLabel(i.mode)),
            _r(i.amount),
            _t(i.recordedBy),
            _t(i.onboarding ? 'Onboarding' : 'Live'),
            _n(i.attachmentCount),
            if (split) ...<XlsxCell?>[
              i.interest == null ? _gap : _r(i.interest!),
              i.principal == null ? _gap : _r(i.principal!),
            ],
          ],
        <XlsxCell?>[
          _b('Total collected (net of reversals)'),
          _gap,
          _gap,
          _gap,
          _gap,
          _r(m.summary.collected, bold: true),
          if (split) ...<XlsxCell?>[
            _gap,
            _gap,
            _gap,
            _r(m.summary.interestCollected, bold: true),
            _r(m.summary.principalCollected, bold: true),
          ],
        ],
      ],
    );
  }

  XlsxSheet _interestActions(ReportModel m) => XlsxSheet(
    name: 'Interest actions',
    frozenRows: 1,
    columnWidths: const <double>[14, 10, 28, 14, 22, 16, 18],
    rows: <List<XlsxCell?>>[
      _headers(<String>[
        'Date',
        'Loan #',
        'Borrower',
        'Period due',
        'Action (not cash)',
        'Amount',
        'Recorded by',
      ]),
      for (final a in m.interestActions)
        <XlsxCell?>[
          XlsxCell.date(a.date),
          _t(loanNumber(a.loanNo)),
          _t(a.borrowerName),
          XlsxCell.date(a.periodDueDate),
          _t(a.kind.label),
          _r(a.amount),
          _t(a.recordedBy),
        ],
      <XlsxCell?>[
        _b('Total'),
        _gap,
        _gap,
        _gap,
        _gap,
        _r(
          Money.sum(m.interestActions.map((InterestActionRow a) => a.amount)),
          bold: true,
        ),
      ],
    ],
  );

  XlsxSheet _waivers(ReportModel m) {
    final split = m.hasInterestLoans;
    Money sum(Iterable<Money?> v) =>
        Money.sum(v.map((Money? x) => x ?? Money.zero));
    return XlsxSheet(
      name: 'Waivers',
      frozenRows: 1,
      columnWidths: <double>[
        14,
        10,
        28,
        16,
        18,
        if (split) ...<double>[16, 16],
      ],
      rows: <List<XlsxCell?>>[
        _headers(<String>[
          'Date',
          'Loan #',
          'Borrower',
          'Waived (not cash)',
          'Recorded by',
          if (split) ...<String>['Interest', 'Principal'],
        ]),
        for (final w in m.waivers)
          <XlsxCell?>[
            XlsxCell.date(w.date),
            _t(loanNumber(w.loanNo)),
            _t(w.borrowerName),
            _r(w.amount),
            _t(w.recordedBy),
            if (split) ...<XlsxCell?>[
              w.interest == null ? _gap : _r(w.interest!),
              w.principal == null ? _gap : _r(w.principal!),
            ],
          ],
        <XlsxCell?>[
          _b('Total'),
          _gap,
          _gap,
          _r(m.summary.waived, bold: true),
          if (split) ...<XlsxCell?>[
            _gap,
            _r(sum(m.waivers.map((WaiverRow w) => w.interest)), bold: true),
            _r(sum(m.waivers.map((WaiverRow w) => w.principal)), bold: true),
          ],
        ],
      ],
    );
  }

  XlsxSheet _rollovers(ReportModel m) => XlsxSheet(
    name: 'Rollovers',
    frozenRows: 1,
    columnWidths: const <double>[14, 12, 12, 28, 16, 16, 18],
    rows: <List<XlsxCell?>>[
      _headers(<String>[
        'Date',
        'Old loan #',
        'New loan #',
        'Borrower',
        'Amount carried',
        'Net cash',
        'Recorded by',
      ]),
      for (final r in m.rollovers)
        <XlsxCell?>[
          XlsxCell.date(r.date),
          _t(loanNumber(r.oldLoanNo)),
          _t(r.newLoanNo == null ? '—' : loanNumber(r.newLoanNo!)),
          _t(r.borrowerName),
          _r(r.settled),
          _r(r.netCash),
          _t(r.recordedBy),
        ],
      <XlsxCell?>[
        _b('Total'),
        _gap,
        _gap,
        _gap,
        _r(m.summary.rolloverSettled, bold: true),
        _r(m.summary.rolloverNetCash, bold: true),
      ],
    ],
  );

  XlsxSheet _cancelled(ReportModel m) => XlsxSheet(
    name: 'Cancelled',
    frozenRows: 1,
    columnWidths: const <double>[14, 10, 28, 12, 16, 40, 18],
    rows: <List<XlsxCell?>>[
      _headers(<String>[
        'Date',
        'Loan #',
        'Borrower',
        'Type',
        'Sanctioned',
        'Reason',
        'Cancelled by',
      ]),
      for (final r in m.cancelled)
        <XlsxCell?>[
          XlsxCell.date(r.date),
          _t(loanNumber(r.loanNo)),
          _t(r.borrowerName),
          _t(r.onboarded ? 'Onboarded' : 'New'),
          _r(r.sanctioned),
          _t(r.reason),
          _t(r.cancelledBy),
        ],
      <XlsxCell?>[
        _b('Total'),
        _gap,
        _gap,
        _gap,
        _r(
          Money.sum(m.cancelled.map((CancelledRow r) => r.sanctioned)),
          bold: true,
        ),
      ],
    ],
  );

  XlsxSheet _overdue(OverdueSnapshot o) {
    final rows = o.rows;
    return XlsxSheet(
      name: 'Overdue',
      frozenRows: 1,
      columnWidths: const <double>[10, 28, 16, 14, 14, 14, 18, 11, 14, 28],
      rows: <List<XlsxCell?>>[
        _headers(<String>[
          'Loan #',
          'Borrower',
          'Overdue',
          'Days overdue',
          'Oldest due',
          'Installments',
          'Phone',
          'Loan type',
          'Promised on',
          'Promise reason',
        ]),
        for (var i = 0; i < o.loans.length; i++)
          <XlsxCell?>[
            _t(loanNumber(o.loans[i].loanNo)),
            _t(o.loans[i].borrowerName),
            _r(o.loans[i].amount),
            _n(o.loans[i].daysOverdue),
            XlsxCell.date(o.loans[i].oldestDueDate),
            _n(o.loans[i].installmentCount),
            _t(reportPhone(rows[i].phoneE164)),
            _t(loanKindLabel(rows[i].kind)),
            rows[i].promisedOn == null
                ? _gap
                : XlsxCell.date(rows[i].promisedOn!),
            rows[i].promiseReason == null ? _gap : _t(rows[i].promiseReason!),
          ],
        <XlsxCell?>[_b('Total'), _gap, _r(o.total, bold: true)],
        <XlsxCell?>[_t('Snapshot as of'), XlsxCell.date(o.asOf)],
      ],
    );
  }

  /// Promised (E-3): overdue money an open promise holds, apart from
  /// Overdue.
  XlsxSheet _promised(OverdueSnapshot o) => XlsxSheet(
    name: 'Promised',
    frozenRows: 1,
    columnWidths: const <double>[10, 28, 18, 11, 16, 14, 14, 14, 28],
    rows: <List<XlsxCell?>>[
      _headers(<String>[
        'Loan #',
        'Borrower',
        'Phone',
        'Loan type',
        'Promised (not overdue)',
        'Days overdue',
        'Oldest due',
        'Promised on',
        'Reason',
      ]),
      for (final r in o.promisedRows)
        <XlsxCell?>[
          _t(loanNumber(r.loanNo)),
          _t(r.borrowerName),
          _t(reportPhone(r.phoneE164)),
          _t(loanKindLabel(r.kind)),
          _r(r.amount),
          _n(r.daysOverdue),
          XlsxCell.date(r.oldestDueDate),
          r.promisedOn == null ? _gap : XlsxCell.date(r.promisedOn!),
          r.promiseReason == null ? _gap : _t(r.promiseReason!),
        ],
      <XlsxCell?>[
        _b('Total'),
        _gap,
        _gap,
        _gap,
        _r(o.promisedTotal, bold: true),
      ],
      <XlsxCell?>[_t('Snapshot as of'), XlsxCell.date(o.asOf)],
    ],
  );

  /// Collections itemised (E-1): one row per payment and reversal, by day
  /// and time; reversals are negative and say "Reversal".
  XlsxSheet _itemised(ReportModel m) {
    final split = m.hasInterestLoans;
    Money sum(Iterable<Money?> v) =>
        Money.sum(v.map((Money? x) => x ?? Money.zero));
    return XlsxSheet(
      name: 'Collections itemised',
      frozenRows: 1,
      columnWidths: <double>[
        14,
        8,
        11,
        28,
        18,
        10,
        11,
        10,
        12,
        18,
        16,
        if (split) ...<double>[16, 16],
        18,
        12,
      ],
      rows: <List<XlsxCell?>>[
        _headers(<String>[
          'Date',
          'Time',
          'Ref',
          'Borrower',
          'Phone',
          'Loan #',
          'Loan type',
          'Entry',
          'Mode',
          'Reference',
          'Amount',
          if (split) ...<String>['Interest', 'Principal'],
          'Recorded by',
          'Source',
        ]),
        for (final l in m.collectionLines)
          <XlsxCell?>[
            XlsxCell.date(l.date),
            _t(reportTime(l.dateTime)),
            _t(l.ref),
            _t(l.borrowerName),
            _t(reportPhone(l.phoneE164)),
            _t(loanNumber(l.loanNo)),
            _t(loanKindLabel(l.kind)),
            _t(l.isReversal ? 'Reversal' : 'Payment'),
            _t(modeLabel(l.mode)),
            l.reference == null ? _gap : _t(l.reference!),
            _r(l.amount),
            if (split) ...<XlsxCell?>[
              l.interest == null ? _gap : _r(l.interest!),
              l.principal == null ? _gap : _r(l.principal!),
            ],
            _t(l.recordedBy),
            _t(l.onboarding ? 'Onboarding' : 'Live'),
          ],
        <XlsxCell?>[
          _b('Total (net of reversals)'),
          _gap,
          _gap,
          _gap,
          _gap,
          _gap,
          _gap,
          _gap,
          _gap,
          _gap,
          _r(m.collectionLinesTotal, bold: true),
          if (split) ...<XlsxCell?>[
            _r(
              sum(m.collectionLines.map((CollectionLineRow l) => l.interest)),
              bold: true,
            ),
            _r(
              sum(m.collectionLines.map((CollectionLineRow l) => l.principal)),
              bold: true,
            ),
          ],
        ],
      ],
    );
  }

  /// Promises (E-4).
  XlsxSheet _promises(ReportModel m) => XlsxSheet(
    name: 'Promises',
    frozenRows: 1,
    columnWidths: const <double>[14, 28, 18, 10, 14, 16, 28, 18, 12, 16],
    rows: <List<XlsxCell?>>[
      _headers(<String>[
        'Recorded on',
        'Borrower',
        'Phone',
        'Loan #',
        'Promised for',
        'Amount',
        'Reason',
        'Recorded by',
        'Outcome',
        'Collected',
      ]),
      for (final p in m.promises)
        <XlsxCell?>[
          XlsxCell.date(p.recordedOn),
          _t(p.borrowerName),
          _t(reportPhone(p.phoneE164)),
          _t(loanNumber(p.loanNo)),
          XlsxCell.date(p.promisedOn),
          _r(p.amount),
          _t(p.reason),
          _t(p.recordedBy),
          _t(p.outcomeLabel),
          _r(p.collected),
        ],
      <XlsxCell?>[
        _b('Total'),
        _gap,
        _gap,
        _gap,
        _gap,
        _r(Money.sum(m.promises.map((PromiseRow p) => p.amount)), bold: true),
        _gap,
        _gap,
        _gap,
        _r(
          Money.sum(m.promises.map((PromiseRow p) => p.collected)),
          bold: true,
        ),
      ],
    ],
  );

  // ------------------------------------------------------- chart data

  /// The daily chart's figures. Due is blank (not 0) on days it is not
  /// shown, so an under-stated due never reads as a figure.
  XlsxSheet _dailyChartData(ReportModel m) {
    final days = dailyDueVsCollectedOf(m);
    final caption = dueReliabilityCaption(m.range, m.dueReliableFrom);
    return XlsxSheet(
      name: dailyChartSheet,
      frozenRows: 1,
      columnWidths: const <double>[14, 16, 16, 12],
      rows: <List<XlsxCell?>>[
        _headers(<String>['Date', 'Due', 'Collected', 'Due shown']),
        for (final d in days)
          <XlsxCell?>[
            XlsxCell.date(d.date),
            d.dueShown ? _r(d.due) : _gap,
            _r(d.collected),
            _t(d.dueShown ? 'Yes' : 'No'),
          ],
        <XlsxCell?>[
          _b('Total'),
          _r(Money.sum(days.map((DailyDueCollected d) => d.due)), bold: true),
          _r(
            Money.sum(days.map((DailyDueCollected d) => d.collected)),
            bold: true,
          ),
        ],
        <XlsxCell?>[],
        <XlsxCell?>[_t(dailyDueVsCollectedSummary(days))],
        if (caption != null) <XlsxCell?>[_t(caption)],
      ],
    );
  }

  XlsxSheet _modeChartData(ReportModel m) {
    final bars = collectionsByMode(m.collectionsByMode);
    return XlsxSheet(
      name: modeChartSheet,
      frozenRows: 1,
      columnWidths: const <double>[16, 12, 16],
      rows: <List<XlsxCell?>>[
        _headers(<String>['Mode', 'Payments', 'Collected (net)']),
        for (final b in bars)
          <XlsxCell?>[_t(b.label), _n(b.paymentCount), _r(b.amount)],
        <XlsxCell?>[
          _b('Total'),
          _n(bars.fold(0, (int a, ModeBar b) => a + b.paymentCount)),
          _r(Money.sum(bars.map((ModeBar b) => b.amount)), bold: true),
        ],
        <XlsxCell?>[],
        <XlsxCell?>[_t(collectionsByModeSummary(bars))],
      ],
    );
  }

  XlsxSheet _promiseChartData(ReportModel m) {
    final c = promiseOutcomeCounts(m.promises);
    return XlsxSheet(
      name: promiseChartSheet,
      frozenRows: 1,
      columnWidths: const <double>[22, 10],
      rows: <List<XlsxCell?>>[
        _headers(<String>['Outcome', 'Promises']),
        for (final o in <PromiseOutcome>[
          PromiseOutcome.kept,
          PromiseOutcome.broken,
          PromiseOutcome.open,
          PromiseOutcome.withdrawn,
        ])
          <XlsxCell?>[_t(promiseOutcomeLabel(o)), _n(c.of(o))],
        <XlsxCell?>[_b('Total'), _n(c.total)],
        <XlsxCell?>[_t('Kept % of decided'), XlsxCell.number(c.keptBps / 100)],
        <XlsxCell?>[],
        <XlsxCell?>[_t(promiseOutcomeSummary(c))],
      ],
    );
  }

  static List<XlsxCell?> _headers(List<String> names) => <XlsxCell?>[
    for (final n in names) XlsxCell.header(n),
  ];
}
