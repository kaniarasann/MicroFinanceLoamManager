/// Pure rules for the Activity feed read side (Sprint 9c, Task 26): IST
/// day grouping, date-range filters, unread counting and display labels.
///
/// Instants (`occurredAt`, `recordedAt`, `lastSeenActivityAt`) are UTC
/// [DateTime]s. "Now" comes from [Clock.nowIst], whose wall-clock fields are
/// IST; [istInstantFromWall] turns it into an instant without depending on
/// the device time zone.
library;

import '../../core/time/civil_date.dart';
import '../models/models.dart';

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
  ActivityType.onboardingRepaired => ActivityTone.moneyIn,
  ActivityType.loanCancelled ||
  ActivityType.paymentReversed ||
  ActivityType.waiverRecorded ||
  ActivityType.openingBalanceReversed ||
  ActivityType.memberRemoved ||
  ActivityType.inviteRevoked ||
  ActivityType.attachmentRemoved => ActivityTone.destructive,
  ActivityType.installmentRescheduled => ActivityTone.schedule,
  _ => ActivityTone.neutral,
};

/// Short type label shown beside the icon.
String activityTypeLabel(ActivityType t) => switch (t) {
  ActivityType.loanCreated => 'Loan created',
  ActivityType.loanOnboarded => 'Loan onboarded',
  ActivityType.loanRolledOver => 'Rolled over',
  ActivityType.loanCancelled => 'Loan cancelled',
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
