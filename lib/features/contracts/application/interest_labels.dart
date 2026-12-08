import '../../../core/money/inr_format.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/activity/activity_builder.dart'
    show activityRatePercent;
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';

/// The period an interest loan's rate is quoted per: "day", "week",
/// "month", "half-month", "2 weeks".
String ratePeriodNoun(Contract c) => switch (c.frequency) {
  Frequency.daily => 'day',
  Frequency.weekly => 'week',
  Frequency.monthly => 'month',
  Frequency.semiMonthly => 'half-month',
  Frequency.custom =>
    (c.everyNWeeks ?? 1) <= 1 ? 'week' : '${c.everyNWeeks} weeks',
};

/// "2% / week" (trailing zeros dropped).
String rateShortLabel(int bps, Contract c) =>
    '${activityRatePercent(bps)} / ${ratePeriodNoun(c)}';

/// "2.00%": two decimals, as typed in the rate field.
String ratePercentFixed(int bps) =>
    '${bps ~/ 100}.${(bps % 100).toString().padLeft(2, '0')}%';

/// Smallest and largest rate per period, in basis points (0.01%–50%).
const int minRateBps = 1;
const int maxRateBps = 5000;

/// Parses a typed percent ("1.5", "1.50", "2") to basis points; null when
/// it isn't a number with at most two decimals.
int? parseRateBps(String text) {
  final t = text.trim();
  final m = RegExp(r'^(\d{1,3})(?:\.(\d{0,2}))?$').firstMatch(t);
  if (m == null) return null;
  final whole = int.parse(m.group(1)!);
  final frac = (m.group(2) ?? '').padRight(2, '0');
  return whole * 100 + int.parse(frac);
}

/// Null when [bps] is a valid new rate, else the inline error.
String? rateChangeError(int? bps, {required int currentBps}) {
  if (bps == null) return 'Enter a rate like 1.5 (up to two decimals).';
  if (bps < minRateBps || bps > maxRateBps) {
    return 'Enter a rate between 0.01% and 50%.';
  }
  if (bps == currentBps) {
    return 'The new rate is the same as the current '
        '${ratePercentFixed(currentBps)}.';
  }
  return null;
}

/// What the Record Payment sheet offers for an interest loan on [paidOn].
final class InterestPaymentFigures {
  const InterestPaymentFigures({
    required this.interestDueNow,
    required this.overdueInterest,
    required this.principalDue,
    required this.principalOutstanding,
    required this.payoff,
  });

  /// Overdue + current-period regular interest (what "Interest only" pays).
  final Money interestDueNow;

  /// The overdue share of [interestDueNow].
  final Money overdueInterest;

  /// Fixed style: unpaid principal parts up to the current period.
  final Money principalDue;
  final Money principalOutstanding;

  /// What closes the loan on [paidOn].
  final Money payoff;

  Money get currentInterest => interestDueNow - overdueInterest;

  factory InterestPaymentFigures.of(InterestProjection ip, CivilDate paidOn) {
    final payoff = ip.payoff(paidOn);
    final all = ip.previewAllocation(payoff, paidOn);
    // Overdue share, principal parts and principal as they stood on
    // paidOn (a back-dated payment must not see later payments).
    final then = paidOn.isBefore(ip.today) ? ip.asOf(paidOn) : ip;
    var parts = Money.zero;
    var overdue = Money.zero;
    for (final p in then.periods) {
      if (p.dueDate.isBefore(paidOn)) overdue += p.unpaidInterest;
      parts += p.unpaidPrincipalPart;
      if (!p.dueDate.isBefore(paidOn)) break;
    }
    final dueNow = all.interest;
    return InterestPaymentFigures(
      interestDueNow: dueNow,
      overdueInterest: Money.min(overdue, dueNow),
      principalDue: parts,
      principalOutstanding: then.principalOutstanding,
      payoff: payoff,
    );
  }
}

/// Principal repaid (cash and waiver) by the allocations dated inside each
/// period's window `(d_{k-1}, d_k]`, keyed by period seq.
Map<int, Money> principalPaidByPeriod(InterestProjection ip) {
  final out = <int, Money>{};
  if (ip.periods.isEmpty) return out;
  var i = 0;
  for (final a in ip.allocations) {
    while (i < ip.periods.length - 1 && a.date.isAfter(ip.periods[i].dueDate)) {
      i++;
    }
    if (!a.principal.isPositive) continue;
    final seq = ip.periods[i].seq;
    out[seq] = (out[seq] ?? Money.zero) + a.principal;
  }
  return out;
}

/// The owner-event list line: "Rate 2% → 1.5% from 28 Dec",
/// "Interest waived · 21 Dec", …
String contractEventLabel(ContractEvent e) {
  final period = e.periodDueDate == null
      ? ''
      : ' · ${formatCivilDateDayMonth(e.periodDueDate!)}';
  return switch (e.type) {
    ContractEventType.rateChange =>
      'Rate ${e.rateBpsBefore == null ? '' : '${activityRatePercent(e.rateBpsBefore!)} → '}'
          '${activityRatePercent(e.rateBpsAfter ?? 0)}'
          '${e.effectiveFrom == null ? '' : ' from ${formatCivilDateDayMonth(e.effectiveFrom!)}'}',
    ContractEventType.interestWaive => 'Interest waived$period',
    ContractEventType.interestCapitalise => 'Added to principal$period',
    ContractEventType.interestDefer => 'Deferred to closing$period',
    ContractEventType.eventReversal => 'Undone',
  };
}

/// "₹196 interest overdue · 1 period · 7d late" (+ principal parts).
String interestOverdueLabel(InterestProjection ip) {
  final n = ip.periods
      .where((InterestPeriod p) => p.status == InterestPeriodStatus.overdue)
      .length;
  final parts = ip.overduePrincipalParts;
  final what = parts.isPositive
      ? '${formatInr(ip.overdueInterest + parts)} overdue '
            '(${formatInr(ip.overdueInterest)} interest, '
            '${formatInr(parts)} principal)'
      : '${formatInr(ip.overdueInterest)} interest overdue';
  return '$what · $n ${n == 1 ? 'period' : 'periods'} · '
      '${ip.maxDaysOverdue}d late';
}
