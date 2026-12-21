/// Pure rules for the Activity feed read side (Sprint 9c, Task 26): IST
/// day grouping, date-range filters, unread counting and display labels.
///
/// Instants (`occurredAt`, `recordedAt`, `lastSeenActivityAt`) are UTC
/// [DateTime]s. "Now" comes from [Clock.nowIst], whose wall-clock fields are
/// IST; [istInstantFromWall] turns it into an instant without depending on
/// the device time zone.
library;

import '../../core/money/inr_format.dart';
import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/models.dart';
import 'activity_builder.dart' show activityRatePercent, promiseReasonLabel;

/// India has no DST: IST is always UTC+05:30.
const Duration istOffset = Duration(hours: 5, minutes: 30);

/// Entries per page (feed and "Load older").
const int activityPageSize = 30;

/// The badge shows "99+" above this.
const int activityBadgeCap = 99;

/// How far back the badge looks before the first visit (no
/// `lastSeenActivityAt` yet), so a first install never shows 99+.
const Duration activityFirstVisitWindow = Duration(days: 7);

/// An entry synced more than this after it happened gets the
/// "Recorded offline · synced HH:mm" pill.
const Duration activityOfflineThreshold = Duration(minutes: 5);

/// [instant]'s IST wall-clock fields, encoded as a UTC [DateTime].
DateTime istWall(DateTime instant) => instant.toUtc().add(istOffset);

/// The instant whose IST wall-clock fields are [wall]'s fields (the zone of
/// [wall] is ignored). `istInstantFromWall(clock.nowIst())` is "now".
DateTime istInstantFromWall(DateTime wall) => DateTime.utc(
  wall.year,
  wall.month,
  wall.day,
  wall.hour,
  wall.minute,
  wall.second,
  wall.millisecond,
).subtract(istOffset);

/// The IST civil day of [instant].
CivilDate istDayOf(DateTime instant) =>
    CivilDate.fromDateTime(istWall(instant));

/// The instant of IST midnight at the start of [day].
DateTime istStartOfDay(CivilDate day) =>
    DateTime.utc(day.year, day.month, day.day).subtract(istOffset);

String _two(int v) => v.toString().padLeft(2, '0');

/// `HH:mm` in IST (24-hour).
String activityTimeLabel(DateTime instant) {
  final w = istWall(instant);
  return '${_two(w.hour)}:${_two(w.minute)}';
}

/// Day header: "Today", "Yesterday", "Fri, 28 Nov" (this year) or
/// "Fri, 28 Nov 2025".
String activityDayLabel(CivilDate day, CivilDate today) {
  if (day == today) return 'Today';
  if (day == today.addDays(-1)) return 'Yesterday';
  final base = formatCivilDateWithWeekday(day);
  return day.year == today.year ? base : '$base ${day.year}';
}

/// "1 event" / "3 events".
String activityEventCount(int n) => n == 1 ? '1 event' : '$n events';

/// Badge text: "" for 0, the count up to 99, then "99+".
String activityBadgeLabel(int count) {
  if (count <= 0) return '';
  return count > activityBadgeCap ? '$activityBadgeCap+' : '$count';
}

/// The "Recorded offline · synced HH:mm" pill text, or null when the entry
/// reached the server within [activityOfflineThreshold] (or is pending).
String? activityOfflineLabel(ActivityEvent e) {
  final recorded = e.recordedAt;
  if (recorded == null) return null;
  if (recorded.difference(e.occurredAt) <= activityOfflineThreshold) {
    return null;
  }
  return 'Recorded offline · synced ${activityTimeLabel(recorded)}';
}

/// One IST day of the feed, newest entry first.
final class ActivityDay {
  const ActivityDay(this.day, this.events);

  final CivilDate day;
  final List<ActivityEvent> events;
}

/// [events] sorted newest first (by `occurredAt`, then id for a stable
/// order), de-duplicated by id and grouped by IST day.
List<ActivityDay> groupActivityByDay(Iterable<ActivityEvent> events) {
  final byId = <String, ActivityEvent>{for (final e in events) e.id: e};
  final sorted = byId.values.toList()
    ..sort((ActivityEvent a, ActivityEvent b) {
      final t = b.occurredAt.compareTo(a.occurredAt);
      return t != 0 ? t : b.id.compareTo(a.id);
    });
  final days = <ActivityDay>[];
  for (final e in sorted) {
    final day = istDayOf(e.occurredAt);
    if (days.isEmpty || days.last.day != day) {
      days.add(ActivityDay(day, <ActivityEvent>[]));
    }
    days.last.events.add(e);
  }
  return days;
}

/// The feed's date filter.
enum ActivityDateRange {
  anyTime,
  today,
  last7Days,
  last30Days,
  thisMonth,
  custom,
}

/// Chip label of a date filter. [custom] shows its dates when set.
String activityDateRangeLabel(
  ActivityDateRange r, {
  CivilDate? from,
  CivilDate? to,
}) => switch (r) {
  ActivityDateRange.anyTime => 'Any date',
  ActivityDateRange.today => 'Today',
  ActivityDateRange.last7Days => '7 days',
  ActivityDateRange.last30Days => '30 days',
  ActivityDateRange.thisMonth => 'This month',
  ActivityDateRange.custom =>
    from == null || to == null
        ? 'Custom'
        : '${formatCivilDateDayMonth(from)} – ${formatCivilDateDayMonth(to)}',
};

/// Category chip label ("All" for null).
String activityCategoryLabel(ActivityCategory? c) => switch (c) {
  null => 'All',
  ActivityCategory.loans => 'Loans',
  ActivityCategory.money => 'Money',
  ActivityCategory.borrowers => 'Borrowers & schedule',
  ActivityCategory.team => 'Team & company',
};

/// The feed filters. They combine: category AND person AND date range.
final class ActivityFilter {
  const ActivityFilter({
    this.category,
    this.actorUid,
    this.range = ActivityDateRange.anyTime,
    this.customFrom,
    this.customTo,
  });

  /// Null = all categories.
  final ActivityCategory? category;

  /// Null = everyone.
  final String? actorUid;
  final ActivityDateRange range;

  /// Inclusive IST civil dates; used only when [range] is custom.
  final CivilDate? customFrom;
  final CivilDate? customTo;

  bool get isDefault =>
      category == null &&
      actorUid == null &&
      range == ActivityDateRange.anyTime;

  ActivityFilter withCategory(ActivityCategory? c) => ActivityFilter(
    category: c,
    actorUid: actorUid,
    range: range,
    customFrom: customFrom,
    customTo: customTo,
  );

  ActivityFilter withActor(String? uid) => ActivityFilter(
    category: category,
    actorUid: uid,
    range: range,
    customFrom: customFrom,
    customTo: customTo,
  );

  /// A preset range; [custom] needs [from] and [to] (swapped if reversed).
  ActivityFilter withRange(
    ActivityDateRange r, {
    CivilDate? from,
    CivilDate? to,
  }) {
    if (r != ActivityDateRange.custom) {
      return ActivityFilter(category: category, actorUid: actorUid, range: r);
    }
    if (from == null || to == null) {
      throw ArgumentError('A custom range needs both dates');
    }
    final swap = to.isBefore(from);
    return ActivityFilter(
      category: category,
      actorUid: actorUid,
      range: r,
      customFrom: swap ? to : from,
      customTo: swap ? from : to,
    );
  }

  /// The instant window `[from, to)` for [today], or null for any time.
  ActivityWindow? window(CivilDate today) {
    final tomorrow = istStartOfDay(today.addDays(1));
    return switch (range) {
      ActivityDateRange.anyTime => null,
      ActivityDateRange.today => ActivityWindow(istStartOfDay(today), tomorrow),
      ActivityDateRange.last7Days => ActivityWindow(
        istStartOfDay(today.addDays(-6)),
        tomorrow,
      ),
      ActivityDateRange.last30Days => ActivityWindow(
        istStartOfDay(today.addDays(-29)),
        tomorrow,
      ),
      ActivityDateRange.thisMonth => ActivityWindow(
        istStartOfDay(CivilDate(today.year, today.month, 1)),
        tomorrow,
      ),
      ActivityDateRange.custom => ActivityWindow(
        istStartOfDay(customFrom!),
        istStartOfDay(customTo!.addDays(1)),
      ),
    };
  }

  @override
  bool operator ==(Object other) =>
      other is ActivityFilter &&
      other.category == category &&
      other.actorUid == actorUid &&
      other.range == range &&
      other.customFrom == customFrom &&
      other.customTo == customTo;

  @override
  int get hashCode =>
      Object.hash(category, actorUid, range, customFrom, customTo);
}

/// A half-open instant window `[from, to)` on `occurredAt`.
final class ActivityWindow {
  const ActivityWindow(this.from, this.to);

  final DateTime from;
  final DateTime to;

  @override
  bool operator ==(Object other) =>
      other is ActivityWindow && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

/// The instant the badge counts from for one company.
///
/// - [server] is `lastSeenActivityAt[cid]` as read back. It is null both
///   before the first visit and while a `serverTimestamp()` write is still
///   pending.
/// - [local] is the client time of this session's last "mark seen" for the
///   company, so the badge clears at once (also offline) instead of falling
///   back to the 7-day window while the server time is pending.
/// - Neither: [now] − [activityFirstVisitWindow].
DateTime activityUnreadSince({
  required DateTime? server,
  required DateTime? local,
  required DateTime now,
}) {
  if (server != null && local != null) {
    return server.isAfter(local) ? server : local;
  }
  return server ?? local ?? now.subtract(activityFirstVisitWindow);
}

/// Whether [e] counts as unread for [uid]: by another member and recorded on
/// the server after [since]. A pending entry (no `recordedAt`) is the
/// caller's own and never counts.
bool isActivityUnread(
  ActivityEvent e, {
  required String uid,
  required DateTime since,
}) {
  if (e.actorUid == uid) return false;
  final recorded = e.recordedAt;
  return recorded != null && recorded.isAfter(since);
}

/// The unread count for [uid] among [events].
int countUnreadActivity(
  Iterable<ActivityEvent> events, {
  required String uid,
  required DateTime since,
}) => events
    .where((ActivityEvent e) => isActivityUnread(e, uid: uid, since: since))
    .length;

/// How an entry's icon is tinted. Always paired with an icon and a label.
enum ActivityTone {
  /// Navy: neutral (created, edited, team).
  neutral,

  /// Sage: money in.
  moneyIn,

  /// Terracotta: cancel, reversal, waiver, removal.
  destructive,

  /// Amber: reschedule.
  schedule,
}

/// The tint of [t].
ActivityTone activityTone(ActivityType t) => switch (t) {
  ActivityType.paymentRecorded ||
  ActivityType.combinedPaymentRecorded ||
  ActivityType.onboardingRepaired => ActivityTone.moneyIn,
  ActivityType.loanCancelled ||
  ActivityType.paymentReversed ||
  ActivityType.waiverRecorded ||
  ActivityType.openingBalanceReversed ||
  ActivityType.memberRemoved ||
  ActivityType.inviteRevoked ||
  ActivityType.attachmentRemoved ||
  ActivityType.interestWaived ||
  ActivityType.vaultEntryReversed => ActivityTone.destructive,
  ActivityType.installmentRescheduled ||
  ActivityType.interestDeferred ||
  ActivityType.promiseRecorded => ActivityTone.schedule,
  _ => ActivityTone.neutral,
};

/// Short type label shown beside the icon.
String activityTypeLabel(ActivityType t) => switch (t) {
  ActivityType.loanCreated => 'Loan created',
  ActivityType.loanOnboarded => 'Loan onboarded',
  ActivityType.loanRolledOver => 'Rolled over',
  ActivityType.loanCancelled => 'Loan cancelled',
  ActivityType.loanRenamed => 'Loan renamed',
  ActivityType.paymentRecorded => 'Payment',
  ActivityType.paymentReversed => 'Payment reversed',
  ActivityType.waiverRecorded => 'Waiver',
  ActivityType.openingBalanceReversed => 'Opening balance reversed',
  ActivityType.onboardingRepaired => 'Onboarding repaired',
  ActivityType.borrowerAdded => 'Borrower added',
  ActivityType.borrowerEdited => 'Borrower edited',
  ActivityType.borrowerArchived => 'Borrower archived',
  ActivityType.installmentRescheduled => 'Rescheduled',
  ActivityType.companyCreated => 'Company registered',
  ActivityType.memberJoined => 'Member joined',
  ActivityType.memberRoleChanged => 'Role changed',
  ActivityType.memberRemoved => 'Member removed',
  ActivityType.memberLeft => 'Member left',
  ActivityType.inviteSent => 'Invite sent',
  ActivityType.inviteRevoked => 'Invite revoked',
  ActivityType.companySettingsChanged => 'Company renamed',
  ActivityType.attachmentAdded => 'Attachment added',
  ActivityType.attachmentRemoved => 'Attachment removed',
  ActivityType.borrowerLocationSet => 'Location saved',
  ActivityType.interestRateChanged => 'Rate changed',
  ActivityType.interestWaived => 'Interest waived',
  ActivityType.interestCapitalised => 'Interest added to principal',
  ActivityType.interestDeferred => 'Interest deferred',
  ActivityType.promiseRecorded => 'Promise recorded',
  ActivityType.promiseWithdrawn => 'Promise withdrawn',
  ActivityType.combinedPaymentRecorded => 'Combined payment',
  ActivityType.vaultSetUp => 'Vault set up',
  ActivityType.vaultStartChanged => 'Vault start changed',
  ActivityType.vaultAccountAdded => 'Account added',
  ActivityType.vaultAccountEdited => 'Account edited',
  ActivityType.vaultAccountArchived => 'Account archived',
  ActivityType.vaultDefaultBankChanged => 'Default bank changed',
  ActivityType.vaultEntryRecorded => 'Vault entry',
  ActivityType.vaultTransferRecorded => 'Transfer',
  ActivityType.vaultEntryReversed => 'Vault entry reversed',
  ActivityType.lenderAdded => 'Lender added',
  ActivityType.lenderEdited => 'Lender edited',
  ActivityType.vaultCategoryAdded => 'Category added',
};

/// "1 field updated" / "3 fields updated", or null without changes.
String? activityChangesLabel(ActivityEvent e) {
  final n = e.changes?.length ?? 0;
  if (n == 0) return null;
  return n == 1 ? '1 field updated' : '$n fields updated';
}

/// "Activity is recorded from 30 Nov 2026. …": the end-of-feed note.
String activityFeedEndNote(CivilDate oldest) =>
    'Activity is recorded from ${formatCivilDate(oldest)}. Use Reports for '
    'earlier loans and payments.';

// ------------------------------------------- interest loans (Sprint 11d)

/// Whether [e] records the reversal of an earlier interest-loan action
/// (`meta.reversal: true`; the entry carries the original's type).
bool isActivityReversal(ActivityEvent e) => e.meta?['reversal'] == true;

/// The tone of one entry: a reversal is always terracotta, otherwise the
/// tone of its type.
ActivityTone activityEventTone(ActivityEvent e) =>
    isActivityReversal(e) ? ActivityTone.destructive : activityTone(e.type);

/// The pill label of one entry: reversals read as reversals.
String activityEventLabel(ActivityEvent e) {
  if (!isActivityReversal(e)) return activityTypeLabel(e.type);
  return switch (e.type) {
    ActivityType.interestRateChanged => 'Rate change reversed',
    ActivityType.interestWaived => 'Interest waiver reversed',
    ActivityType.interestCapitalised => 'Interest to principal reversed',
    ActivityType.interestDeferred => 'Interest deferral reversed',
    _ => '${activityTypeLabel(e.type)} reversed',
  };
}

/// One labelled line of an entry's interest details: a [text] value, or a
/// [money] amount (rendered with `MoneyText`).
final class ActivityDetailLine {
  const ActivityDetailLine(this.label, {this.text, this.money})
    : assert(
        (text == null) != (money == null),
        'exactly one of text and money',
      );

  final String label;
  final String? text;
  final Money? money;

  @override
  bool operator ==(Object other) =>
      other is ActivityDetailLine &&
      other.label == label &&
      other.text == text &&
      other.money == money;

  @override
  int get hashCode => Object.hash(label, text, money);

  @override
  String toString() => 'ActivityDetailLine($label, ${text ?? money})';
}

CivilDate? _metaDate(ActivityEvent e, String key) {
  final v = e.meta?[key];
  return v is String ? CivilDate.tryParse(v) : null;
}

int? _metaInt(ActivityEvent e, String key) {
  final v = e.meta?[key];
  return v is num ? v.toInt() : null;
}

/// The rate as it moved in [e]: "2% → 1.5%" (a reversal moves it back,
/// "1.5% → 2%"), or null without both rates in `meta`.
String? activityRateMove(ActivityEvent e) {
  final before = _metaInt(e, 'rateBpsBefore');
  final after = _metaInt(e, 'rateBpsAfter');
  if (before == null || after == null) return null;
  final (from, to) = isActivityReversal(e) ? (after, before) : (before, after);
  return '${activityRatePercent(from)} → ${activityRatePercent(to)}';
}

/// The interest-loan detail lines of [e] (empty for other entries):
/// - rate change: "Rate per period" before → after and "Effective from";
/// - waive / capitalise / defer: "Period due";
/// - a payment or waiver with the engine's split: "Interest", "Principal"
///   and, when > 0, "Deferred interest" (`meta.*Paise`).
List<ActivityDetailLine> activityInterestDetails(ActivityEvent e) {
  final lines = <ActivityDetailLine>[];
  switch (e.type) {
    case ActivityType.interestRateChanged:
      final move = activityRateMove(e);
      if (move != null) {
        lines.add(ActivityDetailLine('Rate per period', text: move));
      }
      final from = _metaDate(e, 'effectiveFrom');
      if (from != null) {
        lines.add(
          ActivityDetailLine('Effective from', text: formatCivilDate(from)),
        );
      }
    case ActivityType.interestWaived ||
        ActivityType.interestCapitalised ||
        ActivityType.interestDeferred:
      final due = _metaDate(e, 'periodDueDate');
      if (due != null) {
        lines.add(ActivityDetailLine('Period due', text: formatCivilDate(due)));
      }
    case ActivityType.paymentRecorded || ActivityType.waiverRecorded:
      final interest = _metaInt(e, 'interestPaise');
      final principal = _metaInt(e, 'principalPaise');
      final deferred = _metaInt(e, 'deferredPaise');
      if (interest != null) {
        lines.add(ActivityDetailLine('Interest', money: Money(interest)));
      }
      if (principal != null) {
        lines.add(ActivityDetailLine('Principal', money: Money(principal)));
      }
      if (deferred != null && deferred > 0) {
        lines.add(
          ActivityDetailLine('Deferred interest', money: Money(deferred)),
        );
      }
    case ActivityType.promiseRecorded || ActivityType.promiseWithdrawn:
      final by = _metaDate(e, 'promisedOn');
      if (by != null) {
        lines.add(ActivityDetailLine('Promised by', text: formatCivilDate(by)));
      }
      final reason = activityPromiseReason(e);
      if (reason != null) lines.add(ActivityDetailLine('Reason', text: reason));
    default:
      break;
  }
  return lines;
}

/// The one-line interest brief of a feed row, or null:
/// "2% → 1.5% from 22 Dec", "Period due 15 Dec",
/// "Interest ₹200 · Principal ₹0 · Deferred ₹50"; for promises the
/// quick-pick reason ("Not at home"), and for a withdrawal
/// "Was due by 16 Dec · Not at home".
String? activityInterestBrief(ActivityEvent e) {
  switch (e.type) {
    case ActivityType.interestRateChanged:
      final move = activityRateMove(e);
      final from = _metaDate(e, 'effectiveFrom');
      if (move == null) {
        return from == null ? null : 'From ${formatCivilDateDayMonth(from)}';
      }
      return from == null
          ? move
          : '$move from ${formatCivilDateDayMonth(from)}';
    case ActivityType.interestWaived ||
        ActivityType.interestCapitalised ||
        ActivityType.interestDeferred:
      final due = _metaDate(e, 'periodDueDate');
      return due == null ? null : 'Period due ${formatCivilDateDayMonth(due)}';
    case ActivityType.paymentRecorded || ActivityType.waiverRecorded:
      final parts = <String>[
        for (final l in activityInterestDetails(e))
          '${l.label == 'Deferred interest' ? 'Deferred' : l.label} '
              '${formatInr(l.money!)}',
      ];
      return parts.isEmpty ? null : parts.join(' · ');
    case ActivityType.promiseRecorded:
      return activityPromiseReason(e);
    case ActivityType.promiseWithdrawn:
      final by = _metaDate(e, 'promisedOn');
      final reason = activityPromiseReason(e);
      final parts = <String>[
        if (by != null) 'Was due by ${formatCivilDateDayMonth(by)}',
        ?reason,
      ];
      return parts.isEmpty ? null : parts.join(' · ');
    default:
      return null;
  }
}

// ------------------------------------------- promise to pay (Sprint 12)

/// The quick-pick reason of a promise entry ("Not at home"), from
/// `meta.reasonCode`, or null when absent or "other" (its free text is the
/// entry's `reason`, shown as "Reason: …").
String? activityPromiseReason(ActivityEvent e) {
  final code = e.meta?['reasonCode'];
  if (code is! String) return null;
  for (final r in PromiseReason.values) {
    if (r.name == code) {
      return r == PromiseReason.other ? null : promiseReasonLabel(r);
    }
  }
  return null;
}
