import '../../../core/money/inr_format.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/reports/report_model.dart';
import '../../contracts/application/loan_label.dart';
import 'report_format.dart';

// The PDF tables of the Sprint 7 sections (E-1 to E-4), as plain text.
// The renderer only draws them, so tests read exactly what the PDF prints.
// A cell may hold several lines ("\n"): the PDF stacks them in one cell
// (e.g. a loan's terms), which keeps the A4 table readable at 1.3×.

/// Above this many itemised rows the PDF prints [itemisedTooManyRowsNote]
/// instead of the table (Excel is unlimited).
const int pdfItemisedRowLimit = 5000;

/// The note printed instead of an itemised table over [pdfItemisedRowLimit].
String itemisedTooManyRowsNote(int rows) =>
    'Too many rows for PDF (${groupIndianDigits(rows)} entries, the limit is '
    '${groupIndianDigits(pdfItemisedRowLimit)}). Use Excel for the itemised '
    'list; the totals above are complete.';

/// How a row is drawn.
enum ReportRowKind {
  /// A data row.
  body,

  /// A per-day subtotal (shaded, semibold).
  subtotal,

  /// The grand total (shaded, semibold).
  total,
}

/// One row of a [ReportTable].
final class ReportTableRow {
  const ReportTableRow(this.cells, {this.kind = ReportRowKind.body});

  final List<String> cells;
  final ReportRowKind kind;
}

/// A table as the PDF prints it.
final class ReportTable {
  const ReportTable({
    required this.headers,
    required this.numeric,
    required this.flex,
    required this.rows,
  });

  final List<String> headers;

  /// Right-aligned, tabular-figure columns.
  final Set<int> numeric;
  final List<double> flex;
  final List<ReportTableRow> rows;

  /// The body rows only (no subtotals or total).
  Iterable<ReportTableRow> get bodyRows =>
      rows.where((ReportTableRow r) => r.kind == ReportRowKind.body);
}

String _dash(Money? m) => m == null ? '—' : formatInr(m);

Money _sumSplit(Iterable<Money?> values) =>
    Money.sum(values.map((Money? v) => v ?? Money.zero));

/// "#24 · Upfront".
String _loanWithKind(int loanNo, String kind) =>
    '${loanNumber(loanNo)} · $kind';

/// Collections · itemised (E-1): one row per payment and reversal, by day
/// and time, a subtotal per day and the grand total. Null when there are
/// more than [pdfItemisedRowLimit] rows (the PDF prints the note instead).
///
/// Reversals say "Reversal" in the Mode column and carry a negative
/// amount, so they never rely on colour.
ReportTable? itemisedCollectionsTable(ReportModel m) {
  if (m.collectionLines.length > pdfItemisedRowLimit) return null;
  final split = m.hasInterestLoans;
  List<String> splitCells(Money? interest, Money? principal) => <String>[
    if (split) ...<String>[_dash(interest), _dash(principal)],
  ];
  final rows = <ReportTableRow>[];
  for (final day in m.collectionLineDays) {
    for (final l in day.lines) {
      final mode = <String>[
        if (l.isReversal) 'Reversal',
        modeLabel(l.mode),
        if (l.onboarding) 'Onboarding',
      ].join(' · ');
      rows.add(
        ReportTableRow(<String>[
          '${formatCivilDate(l.date)}\n${reportTime(l.dateTime)}',
          l.ref,
          l.borrowerName,
          reportPhone(l.phoneE164),
          _loanWithKind(l.loanNo, loanKindLabel(l.kind)),
          l.reference == null || l.reference!.trim().isEmpty
              ? mode
              : '$mode\n${l.reference!.trim()}',
          formatInr(l.amount),
          ...splitCells(l.interest, l.principal),
          l.recordedBy,
        ]),
      );
    }
    final counts = <String>[
      plural(day.paymentCount, 'payment'),
      if (day.reversalCount > 0) plural(day.reversalCount, 'reversal'),
    ].join(' · ');
    rows.add(
      ReportTableRow(<String>[
        'Subtotal ${formatCivilDate(day.date)}',
        '',
        counts,
        '',
        '',
        '',
        formatInr(day.subtotal),
        if (split) ...<String>[
          formatInr(
            _sumSplit(day.lines.map((CollectionLineRow l) => l.interest)),
          ),
          formatInr(
            _sumSplit(day.lines.map((CollectionLineRow l) => l.principal)),
          ),
        ],
        '',
      ], kind: ReportRowKind.subtotal),
    );
  }
  rows.add(
    ReportTableRow(<String>[
      'Total',
      '',
      plural(m.collectionLines.length, 'entry', 'entries'),
      '',
      '',
      '',
      formatInr(m.collectionLinesTotal),
      if (split) ...<String>[
        formatInr(
          _sumSplit(m.collectionLines.map((CollectionLineRow l) => l.interest)),
        ),
        formatInr(
          _sumSplit(
            m.collectionLines.map((CollectionLineRow l) => l.principal),
          ),
        ),
      ],
      '',
    ], kind: ReportRowKind.total),
  );
  return ReportTable(
    headers: <String>[
      'Date · time',
      'Ref',
      'Borrower',
      'Phone',
      'Loan',
      'Mode · reference',
      'Amount',
      if (split) ...<String>['Interest', 'Principal'],
      'Recorded by',
    ],
    numeric: split ? const <int>{6, 7, 8} : const <int>{6},
    flex: <double>[
      2.6,
      2.4,
      3,
      3,
      2.4,
      2.8,
      3,
      if (split) ...<double>[2.8, 2.8],
      2.4,
    ],
    rows: rows,
  );
}

/// Promises (E-4): recorded on, borrower and phone, loan, promised date and
/// amount, reason, recorded by, the outcome label, and the cash collected
/// in the promise's window. Totals: promised and collected.
ReportTable promisesTable(ReportModel m) => ReportTable(
  headers: const <String>[
    'Recorded on',
    'Borrower',
    'Loan',
    'Promised for',
    'Amount',
    'Reason',
    'Recorded by',
    'Outcome',
    'Collected',
  ],
  numeric: const <int>{4, 8},
  flex: const <double>[2.6, 3.6, 1.6, 2.6, 2.8, 3.4, 2.4, 2.2, 2.8],
  rows: <ReportTableRow>[
    for (final p in m.promises)
      ReportTableRow(<String>[
        formatCivilDate(p.recordedOn),
        '${p.borrowerName}\n${reportPhone(p.phoneE164)}',
        loanNumber(p.loanNo),
        formatCivilDate(p.promisedOn),
        formatInr(p.amount),
        p.reason.isEmpty ? '—' : p.reason,
        p.recordedBy,
        p.outcomeLabel,
        formatInr(p.collected),
      ]),
    ReportTableRow(<String>[
      'Total',
      plural(m.promises.length, 'promise'),
      '',
      '',
      formatInr(Money.sum(m.promises.map((PromiseRow p) => p.amount))),
      '',
      '',
      '',
      formatInr(Money.sum(m.promises.map((PromiseRow p) => p.collected))),
    ], kind: ReportRowKind.total),
  ],
);

/// Loans created (E-2): the loan, borrower and phone, the terms (frequency,
/// tenure, rate or upfront interest, first due, guarantor) and the money.
/// The total leaves out cancelled loans, as the summary does.
ReportTable loansCreatedTable(ReportModel m) {
  final counted = m.loansCreated.where((CreatedLoanRow r) => !r.cancelled);
  return ReportTable(
    headers: const <String>[
      'Date',
      'Loan',
      'Borrower',
      'Terms',
      'Sanctioned',
      'Upfront',
      'Net disbursed',
      'Created by',
    ],
    numeric: const <int>{4, 5, 6},
    flex: const <double>[2.4, 2.4, 3.4, 4.6, 2.8, 2.6, 2.8, 2.4],
    rows: <ReportTableRow>[
      for (final r in m.loansCreated)
        ReportTableRow(<String>[
          formatCivilDate(r.date),
          '${loanNumber(r.loanNo)}\n${r.kind.label} · '
              '${loanKindLabel(r.terms.contractKind)}'
              '${r.cancelled ? '\nCancelled' : ''}',
          '${r.borrowerName}\n${reportPhone(r.borrowerPhoneE164)}',
          termsLines(r.terms).join('\n'),
          formatInr(r.sanctioned),
          formatInr(r.upfront),
          formatInr(r.netDisbursed),
          r.createdBy,
        ]),
      ReportTableRow(<String>[
        'Total',
        plural(counted.length, 'loan'),
        m.summary.cancelledCreated == 0 ? '' : 'Excludes cancelled',
        '',
        formatInr(Money.sum(counted.map((CreatedLoanRow r) => r.sanctioned))),
        formatInr(Money.sum(counted.map((CreatedLoanRow r) => r.upfront))),
        formatInr(Money.sum(counted.map((CreatedLoanRow r) => r.netDisbursed))),
        '',
      ], kind: ReportRowKind.total),
    ],
  );
}

/// Disbursements (E-2): as before plus the borrower's phone and the loan's
/// terms ("—" when the loan is not in the report's loans).
ReportTable disbursementsTable(ReportModel m) => ReportTable(
  headers: const <String>[
    'Date',
    'Loan',
    'Borrower',
    'Terms',
    'Amount',
    'Recorded by',
  ],
  numeric: const <int>{4},
  flex: const <double>[2.4, 2.4, 3.6, 4.8, 3, 2.6],
  rows: <ReportTableRow>[
    for (final d in m.disbursements)
      ReportTableRow(<String>[
        formatCivilDate(d.date),
        '${loanNumber(d.loanNo)}\n${d.kind.label}',
        '${d.borrowerName}\n${reportPhone(d.borrowerPhoneE164)}',
        d.terms == null ? '—' : termsLines(d.terms!).join('\n'),
        formatInr(d.amount),
        d.recordedBy,
      ]),
    ReportTableRow(<String>[
      'Total',
      '',
      '',
      '',
      formatInr(m.summary.disbursed),
      '',
    ], kind: ReportRowKind.total),
  ],
);

/// Rollovers (E-2): old → new loan number and the amount carried.
ReportTable rolloversTable(ReportModel m) => ReportTable(
  headers: const <String>[
    'Date',
    'Old → new loan',
    'Borrower',
    'Amount carried',
    'Net cash',
    'Recorded by',
  ],
  numeric: const <int>{3, 4},
  flex: const <double>[2.6, 3, 4, 3, 3, 3],
  rows: <ReportTableRow>[
    for (final r in m.rollovers)
      ReportTableRow(<String>[
        formatCivilDate(r.date),
        '${loanNumber(r.oldLoanNo)} → '
            '${r.newLoanNo == null ? '—' : loanNumber(r.newLoanNo!)}',
        r.borrowerName,
        formatInr(r.settled),
        formatInr(r.netCash),
        r.recordedBy,
      ]),
    ReportTableRow(<String>[
      'Total',
      '',
      '',
      formatInr(m.summary.rolloverSettled),
      formatInr(m.summary.rolloverNetCash),
      '',
    ], kind: ReportRowKind.total),
  ],
);

/// Overdue (E-3): loans with overdue money no open promise covers. A loan
/// whose promise covers part of it also shows the promise.
ReportTable overdueTable(OverdueSnapshot o) => ReportTable(
  headers: const <String>[
    'Loan',
    'Borrower',
    'Oldest due',
    'Days late',
    'Overdue',
    'Open promise',
  ],
  numeric: const <int>{3, 4},
  flex: const <double>[2.4, 4, 2.6, 1.8, 3, 4],
  rows: <ReportTableRow>[
    for (final r in o.rows)
      ReportTableRow(<String>[
        _loanWithKind(r.loanNo, loanKindLabel(r.kind)),
        '${r.borrowerName}\n${reportPhone(r.phoneE164)}',
        formatCivilDate(r.oldestDueDate),
        '${r.daysOverdue}',
        formatInr(r.amount),
        _promiseText(r),
      ]),
    ReportTableRow(<String>[
      'Total',
      plural(o.loans.length, 'loan'),
      '',
      '',
      formatInr(o.total),
      '',
    ], kind: ReportRowKind.total),
  ],
);

/// Promised (E-3): overdue money an open promise holds, kept apart from
/// overdue, with the promised date and reason.
ReportTable promisedTable(OverdueSnapshot o) => ReportTable(
  headers: const <String>[
    'Loan',
    'Borrower',
    'Oldest due',
    'Days late',
    'Promised',
    'Promised for',
    'Reason',
  ],
  numeric: const <int>{3, 4},
  flex: const <double>[2.4, 4, 2.6, 1.8, 3, 2.6, 3.4],
  rows: <ReportTableRow>[
    for (final r in o.promisedRows)
      ReportTableRow(<String>[
        _loanWithKind(r.loanNo, loanKindLabel(r.kind)),
        '${r.borrowerName}\n${reportPhone(r.phoneE164)}',
        formatCivilDate(r.oldestDueDate),
        '${r.daysOverdue}',
        formatInr(r.amount),
        r.promisedOn == null ? '—' : formatCivilDate(r.promisedOn!),
        r.promiseReason ?? '—',
      ]),
    ReportTableRow(<String>[
      'Total',
      plural(o.promised.length, 'loan'),
      '',
      '',
      formatInr(o.promisedTotal),
      '',
      '',
    ], kind: ReportRowKind.total),
  ],
);

String _promiseText(OverdueReportRow r) {
  if (r.promisedOn == null) return '—';
  final reason = r.promiseReason;
  final on = 'Promised for ${formatCivilDate(r.promisedOn!)}';
  return reason == null || reason.isEmpty ? on : '$on\n$reason';
}
