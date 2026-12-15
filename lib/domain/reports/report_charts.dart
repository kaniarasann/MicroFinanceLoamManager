import '../../core/money/inr_format.dart';
import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../ledger/portfolio_metrics.dart';
import '../models/enums.dart';
import '../models/promise.dart';
import 'report_model.dart';
import 'report_range.dart';

// Chart data for the PDF report (G-3, G-5). Pure: every series is read from
// the same figures the report's tables and summary show (DayTotal,
// ModeTotal, PromiseRow), never recomputed from raw rows, so a chart can
// never disagree with the numbers beside it. Each chart has a one-line text
// summary for the PDF caption and screen readers.

/// One day of the daily due-vs-collected chart.
final class DailyDueCollected {
  const DailyDueCollected({
    required this.date,
    required this.due,
    required this.collected,
    this.dueShown = true,
  });

  final CivilDate date;

  /// Σ effective due of the day's rows (the neutral bar). Zero, and not
  /// drawn, when [dueShown] is false.
  final Money due;

  /// False for a day before the date due is reliable from (the dashboard's
  /// history window): only collected is drawn for it, never an
  /// under-stated due bar.
  final bool dueShown;

  /// Payments − reversals dated that day (the sage bar): the day's
  /// [DayTotal.net].
  final Money collected;
}

/// Σ effective due per day of [range] from the ledger: the calendar's
/// `scheduled` figure ([PortfolioMetrics.calendarBuckets], the same rows as
/// the dashboard chart and calendar). Days with nothing due are left out.
/// Closed loans count only within the history window the metrics hold.
Map<CivilDate, Money> dueByDayFrom(PortfolioMetrics m, ReportRange range) {
  final out = <CivilDate, Money>{};
  var month = CivilDate(range.from.year, range.from.month, 1);
  while (!month.isAfter(range.to)) {
    for (final d in m.calendarBuckets(month.year, month.month)) {
      if (range.contains(d.date) && d.scheduled.isPositive) {
        out[d.date] = d.scheduled;
      }
    }
    month = month.addMonthsClamped(1, preferredDay: 1);
  }
  return out;
}

/// One bar per day of [range], oldest first. Days with nothing due or
/// collected are kept as zero bars so the axis is continuous. [dueByDay]
/// and [collectionsByDay] outside the range are ignored.
///
/// [dueFrom] is the first day due is reliable from (null: every day). Days
/// before it get `dueShown: false` and a zero due, so the chart never draws
/// an under-stated due bar; collected is kept for every day.
List<DailyDueCollected> dailyDueVsCollected(
  ReportRange range, {
  required Map<CivilDate, Money> dueByDay,
  required List<DayTotal> collectionsByDay,
  CivilDate? dueFrom,
}) {
  final collected = <CivilDate, Money>{
    for (final d in collectionsByDay) d.date: d.net,
  };
  return List<DailyDueCollected>.generate(range.days, (int i) {
    final date = range.from.addDays(i);
    final shown = dueFrom == null || !date.isBefore(dueFrom);
    return DailyDueCollected(
      date: date,
      due: shown ? dueByDay[date] ?? Money.zero : Money.zero,
      collected: collected[date] ?? Money.zero,
      dueShown: shown,
    );
  }, growable: false);
}

/// [dailyDueVsCollected] of [m], with due from [ReportModel.dueReliableFrom].
List<DailyDueCollected> dailyDueVsCollectedOf(ReportModel m) =>
    dailyDueVsCollected(
      m.range,
      dueByDay: m.dueByDay,
      collectionsByDay: m.collectionsByDay,
      dueFrom: m.dueReliableFrom,
    );

/// "Collected ₹12,000 of ₹15,000 due over 30 days (80%)." The collected
/// total equals the report's Collected figure.
///
/// When due is not shown for some days, the percentage compares only the
/// days due is shown for: "Collected ₹12,000 over 30 days. From 1 Sep:
/// ₹9,000 of ₹10,000 due (90%)."
String dailyDueVsCollectedSummary(List<DailyDueCollected> days) {
  final due = Money.sum(days.map((DailyDueCollected d) => d.due));
  final collected = Money.sum(days.map((DailyDueCollected d) => d.collected));
  final span = days.length == 1 ? 'on this day' : 'over ${days.length} days';
  final shown = days.where((DailyDueCollected d) => d.dueShown).toList();
  if (shown.length < days.length) {
    final head = 'Collected ${formatInr(collected)} $span';
    if (shown.isEmpty) return '$head; due is not available for this range.';
    final from = formatCivilDateDayMonth(shown.first.date);
    if (due.isZero) return '$head. Nothing was due from $from.';
    final part = Money.sum(shown.map((DailyDueCollected d) => d.collected));
    return '$head. From $from: ${formatInr(part)} of ${formatInr(due)} due '
        '(${formatBpsPercent(part.percentOf(due))}).';
  }
  if (due.isZero && collected.isZero) {
    return 'Nothing was due or collected in this range.';
  }
  if (due.isZero) {
    return 'Collected ${formatInr(collected)} $span; nothing was due.';
  }
  return 'Collected ${formatInr(collected)} of ${formatInr(due)} due $span '
      '(${formatBpsPercent(collected.percentOf(due))}).';
}

/// The caption line when due is not reliable for the whole of [range]
/// (due per day comes from the dashboard's history window), else null:
/// "Due shown from 1 Sep; collected shown for the full range."
String? dueReliabilityCaption(ReportRange range, CivilDate? dueFrom) {
  if (dueFrom == null || !range.from.isBefore(dueFrom)) return null;
  if (range.to.isBefore(dueFrom)) {
    return 'Due is not shown (before ${formatCivilDate(dueFrom)}, older than '
        'the ledger history on this phone); collected shown for the full '
        'range.';
  }
  return 'Due shown from ${formatCivilDateDayMonth(dueFrom)}; collected '
      'shown for the full range.';
}

/// One bar of the collections-by-mode chart.
final class ModeBar {
  const ModeBar({
    required this.mode,
    required this.amount,
    required this.paymentCount,
  });

  /// Null for entries recorded without a mode.
  final PaymentMode? mode;

  /// Net of reversals: the mode's [ModeTotal.net].
  final Money amount;
  final int paymentCount;

  String get label => modeLabel(mode);
}

/// One bar per mode, in the report's order (cash, UPI, bank, then "Not
/// recorded" when used).
List<ModeBar> collectionsByMode(List<ModeTotal> modes) => <ModeBar>[
  for (final m in modes)
    ModeBar(mode: m.mode, amount: m.net, paymentCount: m.paymentCount),
];

/// "Cash ₹8,000 · UPI ₹4,000 · Bank ₹0. Total ₹12,000." The total equals
/// the report's Collected figure.
String collectionsByModeSummary(List<ModeBar> bars) {
  final total = Money.sum(bars.map((ModeBar b) => b.amount));
  final any = bars.any((ModeBar b) => b.paymentCount > 0 || !b.amount.isZero);
  if (!any) return 'No collections in this range.';
  final parts = bars
      .map((ModeBar b) => '${b.label} ${formatInr(b.amount)}')
      .join(' · ');
  return '$parts. Total ${formatInr(total)}.';
}

/// Promises recorded in the range, by outcome. Shown as separate labelled
/// rows (never stacked: kept / broken / open / withdrawn).
final class PromiseOutcomeCounts {
  const PromiseOutcomeCounts({
    required this.kept,
    required this.broken,
    required this.open,
    required this.withdrawn,
  });

  final int kept;
  final int broken;
  final int open;
  final int withdrawn;

  int get total => kept + broken + open + withdrawn;

  /// Kept as bps of the decided promises (kept + broken); 0 when none is
  /// decided yet.
  int get keptBps {
    final decided = kept + broken;
    return decided == 0 ? 0 : kept * 10000 ~/ decided;
  }

  /// The count of [o].
  int of(PromiseOutcome o) => switch (o) {
    PromiseOutcome.kept => kept,
    PromiseOutcome.broken => broken,
    PromiseOutcome.open => open,
    PromiseOutcome.withdrawn => withdrawn,
  };
}

/// Counts [rows] (the report's Promises section) by outcome.
PromiseOutcomeCounts promiseOutcomeCounts(List<PromiseRow> rows) {
  var kept = 0;
  var broken = 0;
  var open = 0;
  var withdrawn = 0;
  for (final r in rows) {
    switch (r.outcome) {
      case PromiseOutcome.kept:
        kept++;
      case PromiseOutcome.broken:
        broken++;
      case PromiseOutcome.open:
        open++;
      case PromiseOutcome.withdrawn:
        withdrawn++;
    }
  }
  return PromiseOutcomeCounts(
    kept: kept,
    broken: broken,
    open: open,
    withdrawn: withdrawn,
  );
}

/// "4 promises: 2 kept, 1 broken, 1 open, 0 withdrawn (67% kept)."
String promiseOutcomeSummary(PromiseOutcomeCounts c) {
  if (c.total == 0) return 'No promises recorded in this range.';
  final noun = c.total == 1 ? 'promise' : 'promises';
  final rate = c.kept + c.broken == 0
      ? ''
      : ' (${formatBpsPercent(c.keptBps)} kept)';
  return '${c.total} $noun: ${c.kept} kept, ${c.broken} broken, '
      '${c.open} open, ${c.withdrawn} withdrawn$rate.';
}

/// Basis points as a whole percent, rounded half up: 8000 → "80%".
String formatBpsPercent(int bps) => '${(bps + 50) ~/ 100}%';
