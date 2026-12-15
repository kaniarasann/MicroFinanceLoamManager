import '../../../core/money/inr_format.dart';
import '../../../core/money/money.dart';
import '../../../core/phone/indian_phone.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/models/enums.dart';
import '../../../domain/reports/report_model.dart';
import '../../../domain/reports/report_range.dart';
import '../../contracts/application/loan_label.dart' show frequencyLabel;

/// Text helpers shared by the preview, the PDF and the Excel file, so the
/// three always word things the same way.

/// The export formats.
enum ReportFormat {
  pdf('pdf', 'application/pdf'),
  xlsx(
    'xlsx',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );

  const ReportFormat(this.extension, this.mimeType);

  final String extension;
  final String mimeType;
}

/// `NordicLedger_<company>_<from>_<to>.<ext>`; the company name keeps
/// letters and digits only (runs of anything else become one `_`).
String reportFileName(String company, ReportRange range, ReportFormat f) {
  final safe = company
      .trim()
      .replaceAll(RegExp('[^A-Za-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final name = safe.isEmpty ? 'Company' : safe;
  return 'NordicLedger_${name}_${range.from}_${range.to}.${f.extension}';
}

/// "30 Nov 2026, 18:20 IST" for a wall-clock IST [dateTime].
String formatGeneratedAt(DateTime dateTime) {
  final d = CivilDate.fromDateTime(dateTime);
  final hh = dateTime.hour.toString().padLeft(2, '0');
  final mm = dateTime.minute.toString().padLeft(2, '0');
  return '${formatCivilDate(d)}, $hh:$mm IST';
}

/// "Generated 30 Nov 2026, 18:20 IST by Kani".
String generatedLine(ReportMeta meta) =>
    'Generated ${formatGeneratedAt(meta.generatedAt)} by ${meta.generatedBy}';

/// "59.1%" for basis points.
String formatPercentBps(int bps) {
  final tenths = (bps.abs() + 5) ~/ 10;
  final sign = bps < 0 && tenths > 0 ? minusSign : '';
  return '$sign${tenths ~/ 10}.${tenths % 10}%';
}

/// "1 loan" / "3 loans".
String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

/// "11 new · 3 onboarded" (+ " · 2 rollover" when any).
String loansCreatedCaption(ReportSummary s) {
  final parts = <String>[
    '${s.newLoans} new',
    '${s.onboardedLoans} onboarded',
    if (s.rolloverLoans > 0) '${s.rolloverLoans} rollover',
  ];
  return parts.join(' · ');
}

/// "98 payments · 2 reversed".
String collectedCaption(ReportSummary s) {
  final parts = <String>[
    plural(s.paymentCount, 'payment'),
    if (s.reversalCount > 0) '${s.reversalCount} reversed',
  ];
  return parts.join(' · ');
}

/// Share of [part] in [total] as "59.1%" ("0.0%" when the total is 0).
String shareText(Money part, Money total) =>
    formatPercentBps(part.percentOf(total));

/// How a headline figure is coloured. Colour is never the only signal: the
/// label always says what the figure is.
enum HeadlineTone { neutral, collected, cancelled }

/// One summary figure: the same label, value and caption on screen and in
/// the PDF.
final class ReportHeadline {
  const ReportHeadline({
    required this.label,
    required this.value,
    required this.caption,
    this.tone = HeadlineTone.neutral,
  });

  final String label;
  final String value;
  final String caption;
  final HeadlineTone tone;
}

/// The six summary figures of [m], in display order: loans created,
/// disbursed, collected, reversed, rolled over and cancelled.
List<ReportHeadline> reportHeadlines(ReportModel m) {
  final s = m.summary;
  return <ReportHeadline>[
    ReportHeadline(
      label: 'Loans created',
      value: '${s.loansCreated}',
      caption: loansCreatedCaption(s),
    ),
    ReportHeadline(
      label: 'Disbursed',
      value: formatInr(s.disbursed),
      caption: 'Across ${plural(s.disbursementCount, 'disbursement')}',
    ),
    ReportHeadline(
      label: 'Collected (net of reversals)',
      value: formatInr(s.collected),
      caption: collectedCaption(s),
      tone: HeadlineTone.collected,
    ),
    ReportHeadline(
      label: 'Reversed',
      value: formatInr(s.reversed),
      caption: '${plural(s.reversalCount, 'payment')} reversed',
    ),
    ReportHeadline(
      label: 'Rolled over',
      value: plural(s.rolloverCount, 'loan'),
      caption: '${formatInr(s.rolloverSettled)} settled into new loans',
    ),
    ReportHeadline(
      label: 'Cancelled',
      value: plural(s.cancelledCount, 'loan'),
      caption: switch (m.cancelled.length) {
        0 => 'None in this period',
        1 => m.cancelled.single.reason,
        _ => 'Reasons listed in the report',
      },
      tone: s.cancelledCount > 0
          ? HeadlineTone.cancelled
          : HeadlineTone.neutral,
    ),
  ];
}

// ------------------------------------------------ Sprint 7 (E-1 to E-4)

/// `+91 98450 12890`, or "—" when the phone is unknown ('').
String reportPhone(String e164) =>
    e164.isEmpty ? '—' : IndianPhone.format(e164);

/// "Upfront" / "Interest".
String loanKindLabel(ContractKind k) => switch (k) {
  ContractKind.upfront => 'Upfront',
  ContractKind.interest => 'Interest',
};

/// "14:32" (IST wall clock).
String reportTime(DateTime istWallClock) =>
    '${istWallClock.hour.toString().padLeft(2, '0')}:'
    '${istWallClock.minute.toString().padLeft(2, '0')}';

/// "10 installments" (upfront), "12 periods" or "Open-ended" (interest).
String termsPeriodsText(LoanTerms t) {
  if (t.isOpenEnded) return 'Open-ended';
  return t.isInterest
      ? plural(t.periodCount, 'period')
      : plural(t.periodCount, 'installment');
}

/// "2.00% per week" (interest) or "Upfront interest ₹5,000".
String termsRateText(LoanTerms t) {
  if (t.isInterest) {
    final bps = t.interestRateBps ?? 0;
    final per = switch (t.frequency) {
      Frequency.daily => 'day',
      Frequency.weekly => 'week',
      Frequency.monthly => 'month',
      Frequency.semiMonthly => 'half-month',
      Frequency.custom => 'period',
    };
    return '${bps ~/ 100}.${(bps % 100).toString().padLeft(2, '0')}% per $per';
  }
  return 'Upfront interest ${formatInr(t.upfrontInterest ?? Money.zero)}';
}

/// The loan's terms as lines (E-2): frequency and tenure, rate or upfront
/// interest, first due date, and the guarantor when one was entered.
List<String> termsLines(LoanTerms t) => <String>[
  '${frequencyLabel(t.frequency)} · ${termsPeriodsText(t)}',
  termsRateText(t),
  'First due ${formatCivilDate(t.firstDueDate)}',
  if (t.guarantor != null) 'Guarantor ${t.guarantor}',
];

/// One interest-loan figure (Sprint 11d): the same label and amount on
/// screen, in the PDF and in the Excel file.
final class InterestSplitLine {
  const InterestSplitLine(this.label, this.amount);

  final String label;
  final Money amount;
}

/// The interest-loan split of [m]'s summary, or none when the range has no
/// interest-loan entry (upfront-only reports are unchanged).
List<InterestSplitLine> interestSplitLines(ReportModel m) {
  if (!m.hasInterestLoans) return const <InterestSplitLine>[];
  final s = m.summary;
  return <InterestSplitLine>[
    InterestSplitLine('Interest collected', s.interestCollected),
    InterestSplitLine('Principal collected', s.principalCollected),
    InterestSplitLine('Interest waived (not cash)', s.interestWaived),
    InterestSplitLine(
      'Interest added to principal (not cash)',
      s.interestCapitalised,
    ),
  ];
}
