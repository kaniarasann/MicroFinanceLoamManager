import 'dart:typed_data';

import '../../../core/export/xlsx_writer.dart';
import '../../../core/money/money.dart';
import '../../../domain/ledger/overdue_tracker.dart';
import '../../../domain/reports/report_model.dart';
import '../../contracts/application/loan_label.dart';
import 'report_format.dart';

/// Renders a [ReportModel] as an `.xlsx` workbook (Sprint 9d).
///
/// Sheets: Summary (always), then one per included section: Loans created,
/// Disbursements, Collections (itemised: every payment and reversal),
/// Waivers (when any), Interest actions (when any), Rollovers, Cancelled and
/// Overdue. Interest-loan split rows and columns appear only when the report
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
    if (m.includes(ReportSection.collections) && m.waivers.isNotEmpty)
      _waivers(m),
    if (m.includes(ReportSection.collections) && m.interestActions.isNotEmpty)
      _interestActions(m),
    if (m.includes(ReportSection.rollovers)) _rollovers(m),
    if (m.includes(ReportSection.cancelled)) _cancelled(m),
    if (m.overdue != null) _overdue(m.overdue!),
  ]);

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

  XlsxSheet _loansCreated(ReportModel m) => XlsxSheet(
    name: 'Loans created',
    frozenRows: 1,
    columnWidths: const <double>[14, 10, 28, 12, 16, 14, 16, 14, 18, 12],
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
        ],
    ],
  );

  XlsxSheet _disbursements(ReportModel m) => XlsxSheet(
    name: 'Disbursements',
    frozenRows: 1,
    columnWidths: const <double>[14, 10, 28, 12, 16, 18],
    rows: <List<XlsxCell?>>[
      _headers(<String>[
        'Date',
        'Loan #',
        'Borrower',
        'Type',
        'Amount',
        'Recorded by',
      ]),
      for (final r in m.disbursements)
        <XlsxCell?>[
          XlsxCell.date(r.date),
          _t(loanNumber(r.loanNo)),
          _t(r.borrowerName),
          _t(r.kind.label),
          _r(r.amount),
          _t(r.recordedBy),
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
        'Settled',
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
    ],
  );

  XlsxSheet _overdue(OverdueSnapshot o) => XlsxSheet(
    name: 'Overdue',
    frozenRows: 1,
    columnWidths: const <double>[10, 28, 16, 14, 14, 14],
    rows: <List<XlsxCell?>>[
      _headers(<String>[
        'Loan #',
        'Borrower',
        'Overdue',
        'Days overdue',
        'Oldest due',
        'Installments',
      ]),
      for (final OverdueLoan l in o.loans)
        <XlsxCell?>[
          _t(loanNumber(l.loanNo)),
          _t(l.borrowerName),
          _r(l.amount),
          _n(l.daysOverdue),
          XlsxCell.date(l.oldestDueDate),
          _n(l.installmentCount),
        ],
      <XlsxCell?>[_b('Total'), _gap, _r(o.total, bold: true)],
      <XlsxCell?>[_t('Snapshot as of'), XlsxCell.date(o.asOf)],
    ],
  );

  static List<XlsxCell?> _headers(List<String> names) => <XlsxCell?>[
    for (final n in names) XlsxCell.header(n),
  ];
}
