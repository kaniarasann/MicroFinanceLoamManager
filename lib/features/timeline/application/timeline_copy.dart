/// Display text of the loan timeline (C-2): entry labels, effect lines,
/// day headers, chart tooltips and the chart's semantics summary. Every
/// amount and date comes from the typed effects of `loan_timeline.dart`.
library;

import '../../../core/money/inr_format.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/activity/activity_builder.dart'
    show activityModeLabel, activityRatePercent, promiseReasonLabel;
import '../../../domain/activity/activity_feed.dart' show activityTimeLabel;
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../contracts/application/loan_label.dart';

/// "4 Dec" this year, "4 Dec 2025" otherwise.
String _day(CivilDate d, CivilDate today) =>
    d.year == today.year ? formatCivilDateDayMonth(d) : formatCivilDate(d);

/// Day header: "Today · 14 Dec", "Yesterday · 13 Dec", "4 Dec",
/// "4 Dec 2025".
String timelineDayLabel(CivilDate day, CivilDate today) {
  final short = formatCivilDateDayMonth(day);
  if (day == today) return 'Today · $short';
  if (day == today.addDays(-1)) return 'Yesterday · $short';
  return _day(day, today);
}

/// Month header: "December 2026".
String timelineMonthLabel(CivilDate day) =>
    '${civilMonthName(day.month)} ${day.year}';

/// The receivable (or, on an interest loan, the principal) after [e], for
/// the row's "Bal ₹…": only on entries that set or move it, and never on
/// a reversed / undone one.
Money? timelineBalanceAfter(TimelineEntry e) {
  if (e.reversed || e.undone) return null;
  return switch (e.effect) {
    BalanceChangeEffect(:final after) => after,
    InterestSplitEffect(:final principalAfter) => principalAfter,
    LoanTermsEffect(:final sanctioned) => sanctioned,
    _ => null,
  };
}

/// The entry's title.
String timelineEntryLabel(TimelineEntry e) {
  final fx = e.effect;
  return switch (e.kind) {
    TimelineEntryKind.loanCreated => 'Loan created',
    TimelineEntryKind.loanOnboarded => 'Loan onboarded',
    TimelineEntryKind.rolloverIn =>
      fx is RolloverEffect
          ? 'Rolled over from ${loanLabel(fx.relatedLoanNo)}'
          : 'Rolled over from an earlier loan',
    TimelineEntryKind.rolloverOut =>
      fx is RolloverEffect
          ? 'Rolled over to ${loanLabel(fx.relatedLoanNo)}'
          : 'Rolled over to a new loan',
    TimelineEntryKind.closed => 'Loan closed',
    TimelineEntryKind.cancelled => 'Loan cancelled',
    TimelineEntryKind.renamed => 'Loan renamed',
    TimelineEntryKind.payment =>
      e.openingBalance
          ? 'Opening balance'
          : e.onboarding
          ? 'Recorded at onboarding'
          : 'Payment',
    TimelineEntryKind.reversal => 'Payment reversed',
    TimelineEntryKind.waiver => 'Waiver',
    TimelineEntryKind.reschedule => 'Rescheduled',
    TimelineEntryKind.promiseRecorded => 'Promise to pay',
    TimelineEntryKind.promiseKept => 'Promise kept',
    TimelineEntryKind.promiseBroken => 'Promise broken',
    TimelineEntryKind.promiseWithdrawn => 'Promise withdrawn',
    TimelineEntryKind.rateChange => 'Rate changed',
    TimelineEntryKind.interestWaived => 'Interest waived',
    TimelineEntryKind.interestCapitalised => 'Added to principal',
    TimelineEntryKind.interestDeferred => 'Interest deferred',
    TimelineEntryKind.eventUndone => 'Undo',
    TimelineEntryKind.attachmentAdded => 'File added',
    TimelineEntryKind.attachmentRemoved => 'File removed',
  };
}

String _frequencyWord(Frequency f) => switch (f) {
  Frequency.daily => 'daily',
  Frequency.weekly => 'weekly',
  Frequency.monthly => 'monthly',
  Frequency.semiMonthly => 'semi-monthly',
  Frequency.custom => 'every few weeks',
};

String _undoneName(ContractEventType t) => switch (t) {
  ContractEventType.rateChange => 'rate change',
  ContractEventType.interestWaive => 'interest waiver',
  ContractEventType.interestCapitalise => 'add to principal',
  ContractEventType.interestDefer => 'interest deferral',
  ContractEventType.eventReversal => 'undo',
};

String _promiseLine(PromiseEffect fx, CivilDate today) {
  final amount = fx.amount;
  final on = fx.promisedOn;
  final head = amount == null ? 'Promised' : 'Promised ${formatInr(amount)}';
  final parts = <String>[on == null ? head : '$head for ${_day(on, today)}'];
  final reason = fx.reason;
  final text = fx.reasonText?.trim();
  if (reason == PromiseReason.other && text != null && text.isNotEmpty) {
    parts.add(text);
  } else if (reason != null) {
    parts.add(promiseReasonLabel(reason));
  }
  return parts.join(' · ');
}

/// The effect line (C-2), or null when the entry has none.
String? timelineEffectLine(TimelineEntry e, CivilDate today) {
  final fx = e.effect;
  switch (fx) {
    case null:
      return e.kind == TimelineEntryKind.closed
          ? 'Balance reached ${formatInr(Money.zero)}'
          : null;
    case LoanTermsEffect():
      final freq = _frequencyWord(fx.frequency);
      final from = _day(fx.firstDueDate, today);
      final rate = fx.rateBps;
      final onboarded = fx.onboardedOn == null
          ? ''
          : ' · onboarded ${_day(fx.onboardedOn!, today)}';
      if (fx.kind == ContractKind.interest) {
        return '${formatInr(fx.sanctioned)}'
            '${rate == null ? '' : ' at ${activityRatePercent(rate)} per period'}'
            ' · $freq from $from$onboarded';
      }
      return 'Upfront ${formatInr(fx.upfront)} · disbursed '
          '${formatInr(fx.netDisbursed)} · ${fx.installmentCount} × '
          '${formatInr(fx.installmentAmount)} $freq from $from$onboarded';
    case BalanceChangeEffect():
      final cleared = fx.clearedSeqs.isEmpty
          ? ''
          : fx.clearedSeqs.length == 1
          ? ' · clears installment ${fx.clearedSeqs.single}'
          : ' · clears installments ${fx.clearedSeqs.join(', ')}';
      return 'Balance ${formatInr(fx.before)} → ${formatInr(fx.after)}'
          '$cleared';
    case InterestSplitEffect():
      final total = e.amount ?? fx.interest + fx.principal + fx.deferred;
      final parts = <String>[
        '${fx.isWaiver ? 'Waiver' : 'Payment'} ${formatInr(total)}',
        'interest ${formatInr(fx.interest)}',
        'principal ${formatInr(fx.principal)}',
        if (fx.deferred.isPositive) 'deferred ${formatInr(fx.deferred)}',
        if (fx.excess.isPositive) 'excess ${formatInr(fx.excess)}',
      ];
      return parts.join(' · ');
    case RescheduleEffect():
      return 'Rescheduled ${formatInr(fx.amount)} from '
          '${_day(fx.fromDueDate, today)} to ${_day(fx.toDueDate, today)}';
    case PromiseEffect():
      final line = _promiseLine(fx, today);
      return switch (e.kind) {
        TimelineEntryKind.promiseKept || TimelineEntryKind.promiseBroken
            when fx.collected != null =>
          '$line · collected ${formatInr(fx.collected!)}',
        TimelineEntryKind.promiseRecorded
            when fx.outcome == PromiseOutcome.withdrawn =>
          '$line · withdrawn',
        _ => line,
      };
    case RateChangeEffect():
      final before = fx.rateBpsBefore;
      return 'Rate ${before == null ? '' : '${activityRatePercent(before)} → '}'
          '${activityRatePercent(fx.rateBpsAfter)} from '
          '${_day(fx.effectiveFrom, today)}';
    case PeriodActionEffect():
      final period = _day(fx.periodDueDate, today);
      return switch (e.kind) {
        TimelineEntryKind.interestCapitalised =>
          fx.principalBefore != null && fx.principalAfter != null
              ? 'Added ${formatInr(fx.amount)} to principal · principal '
                    '${formatInr(fx.principalBefore!)} → '
                    '${formatInr(fx.principalAfter!)}'
              : 'Added ${formatInr(fx.amount)} to principal',
        TimelineEntryKind.interestDeferred =>
          'Deferred ${formatInr(fx.amount)} interest of the $period period',
        _ => 'Waived ${formatInr(fx.amount)} interest of the $period period',
      };
    case UndoEffect():
      return 'Undid the ${_undoneName(fx.undoneType)}';
    case RolloverEffect():
      final settled = fx.settled;
      return '${e.kind == TimelineEntryKind.rolloverIn ? 'From' : 'To'} '
          '${loanLabel(fx.relatedLoanNo)}'
          '${settled == null ? '' : ' · settled ${formatInr(settled)}'}';
    case AttachmentEffect():
      final extra = e.kind == TimelineEntryKind.attachmentRemoved
          ? fx.removeReason
          : fx.caption;
      return <String>[
        fx.fileName,
        if (fx.txId != null) 'on a payment',
        if (extra != null && extra.trim().isNotEmpty) extra.trim(),
      ].join(' · ');
  }
}

/// "Suresh · 10:32 · UPI": who recorded it, the IST time and the payment
/// mode. Null for a derived entry with none of them.
String? timelineByLine(TimelineEntry e) {
  final parts = <String>[
    if (e.actorName != null && e.actorName!.trim().isNotEmpty)
      e.actorName!.trim(),
    if (e.recordedAt != null) activityTimeLabel(e.recordedAt!),
    if (e.mode != null) activityModeLabel(e.mode!),
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// The "See …" link label of an entry with a [TimelineEntry.linkedId].
String? timelineLinkLabel(TimelineEntry e) {
  if (e.linkedId == null) return null;
  if (e.reversed) return 'See reversal';
  if (e.undone) return 'See undo';
  return switch (e.kind) {
    TimelineEntryKind.reversal ||
    TimelineEntryKind.eventUndone ||
    TimelineEntryKind.promiseKept ||
    TimelineEntryKind.promiseBroken ||
    TimelineEntryKind.promiseWithdrawn => 'See original',
    TimelineEntryKind.attachmentAdded => 'See removal',
    _ => null,
  };
}

/// Legend / tooltip name of a chart marker kind.
String markerLabel(BalanceMarkerKind k) => switch (k) {
  BalanceMarkerKind.payment => 'Payment',
  BalanceMarkerKind.reversal => 'Reversal',
  BalanceMarkerKind.waiver => 'Waiver',
  BalanceMarkerKind.capitalise => 'Added to principal',
  BalanceMarkerKind.rateChange => 'Rate change',
  BalanceMarkerKind.promiseRecorded => 'Promise',
  BalanceMarkerKind.promiseKept => 'Promise kept',
  BalanceMarkerKind.promiseBroken => 'Promise broken',
  BalanceMarkerKind.rollover => 'Rollover',
};

/// "Balance" (upfront receivable) or "Principal" (interest loans).
String measureNoun(BalanceMeasure m) =>
    m == BalanceMeasure.principal ? 'Principal' : 'Balance';

/// The chart card title.
String chartTitle(BalanceMeasure m) => m == BalanceMeasure.principal
    ? 'Principal outstanding'
    : 'Outstanding balance';

/// Tooltip of [marker]: "4 Dec · Added ₹196 to principal" over
/// "Principal ₹9,996".
String markerTooltip(
  BalanceMarker marker,
  TimelineEntry? entry,
  BalanceMeasure measure,
  CivilDate today,
) {
  final label = entry == null
      ? markerLabel(marker.kind)
      : timelineEntryLabel(entry);
  final amount = entry?.amount;
  final fx = entry?.effect;
  final what =
      fx is PeriodActionEffect && marker.kind == BalanceMarkerKind.capitalise
      ? 'Added ${formatInr(fx.amount)} to principal'
      : amount == null
      ? label
      : '$label ${formatInr(amount)}';
  return '${_day(marker.date, today)} · $what\n'
      '${measureNoun(measure)} ${formatInr(marker.balance)}';
}

/// The chart's semantics summary: "Balance from ₹10,000 on 1 Oct to ₹9,996
/// today; 12 payments" (the end is "on 14 Dec" for a closed loan).
String balanceSummary(BalanceSeries s, CivilDate today) {
  final first = s.points.first;
  final last = s.points.last;
  final payments = s.markers
      .where((BalanceMarker m) => m.kind == BalanceMarkerKind.payment)
      .length;
  final end = last.date == today ? 'today' : 'on ${_day(last.date, today)}';
  return '${measureNoun(s.measure)} from ${formatInr(first.balance)} on '
      '${_day(first.date, today)} to ${formatInr(last.balance)} $end; '
      '$payments ${payments == 1 ? 'payment' : 'payments'}';
}
