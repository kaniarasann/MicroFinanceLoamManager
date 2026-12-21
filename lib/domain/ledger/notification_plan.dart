import '../../core/money/inr_format.dart';
import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/user_settings.dart';
import 'portfolio_metrics.dart';

/// How many days ahead (today included) local notifications are scheduled.
/// Android caps pending alarms per app, so the plan never goes further.
const int notificationWindowDays = 14;

/// Upper bound on per-installment reminders in one plan. Together with at
/// most 2 × [notificationWindowDays] digests and nudges this stays well
/// under Android's 500-alarm limit. Reminders past the cap are dropped (the
/// daily digest still covers those rows).
const int maxInstallmentReminders = 300;

/// Upper bound on promise reminders in one plan, so their ids
/// ([promiseIdBase] + n) never reach the lender range
/// ([lenderInterestIdBase]). Reminders are numbered by promised date, then
/// by contract id; past the cap the latest-due ones are dropped (the
/// overdue nudge still counts their money from the day after).
const int maxPromiseReminders = 900;

/// Upper bound on every scheduled notification together (digests, nudges,
/// installment, promise and lender reminders), kept under Android's limit
/// of about 500 pending alarms per app with room to spare.
const int maxScheduledNotifications = 450;

/// The [max] soonest notifications of [plan] (by date, then time, then id),
/// in their original order. Ids are kept, so they stay unique and stable.
/// What is dropped is always the furthest away; it is planned again as the
/// window moves.
List<PlannedNotification> capNotificationPlan(
  List<PlannedNotification> plan, {
  int max = maxScheduledNotifications,
}) {
  if (plan.length <= max) return plan;
  final bySoonest = <PlannedNotification>[...plan]
    ..sort((PlannedNotification a, PlannedNotification b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      final byTime = a.time.minuteOfDay.compareTo(b.time.minuteOfDay);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
  final keep = <int>{for (final n in bySoonest.take(max)) n.id};
  return <PlannedNotification>[
    for (final n in plan)
      if (keep.contains(n.id)) n,
  ];
}

/// The kinds of collection notification.
enum NotificationKind {
  /// "5 collections due today · ₹42,500" → Dashboard, Due Today.
  digest,

  /// "Suresh Verma · Loan #04 · ₹3,500 due today" → Record Payment.
  installment,

  /// "3 overdue · ₹25,500 · highest 5 days" → Overdue tracker. Money an
  /// open promise holds is left out until its promised date has passed.
  overdue,

  /// "Suresh Verma promised ₹3,500 today · Loan #04" on the promised date
  /// → Record Payment for that loan (B-6). Follows the overdue-nudge
  /// setting.
  promise,

  /// "Interest due to Ramesh Capital: ₹15,000 today" on a Vault lender's
  /// interest due date → that lender's Record interest form (D-5). Owners
  /// with a Vault only; see `planLenderNotifications`.
  lenderInterest,
}

/// A wall-clock time of day in IST.
final class DigestTime {
  const DigestTime(this.hour, this.minute)
    : assert(hour >= 0 && hour < 24, 'hour'),
      assert(minute >= 0 && minute < 60, 'minute');

  /// 08:00, the default digest time.
  static const DigestTime fallback = DigestTime(8, 0);

  static final RegExp _pattern = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');

  /// Parses `'HH:mm'` (24 h). Returns [fallback] for anything else.
  factory DigestTime.parse(String? value) {
    final m = _pattern.firstMatch(value ?? '');
    if (m == null) return fallback;
    return DigestTime(int.parse(m.group(1)!), int.parse(m.group(2)!));
  }

  final int hour;
  final int minute;

  /// Minutes since midnight.
  int get minuteOfDay => hour * 60 + minute;

  /// `'HH:mm'`, the stored form.
  String get stored =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// "8:00 AM" / "6:30 PM".
  String get display {
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    final suffix = hour < 12 ? 'AM' : 'PM';
    return '$h12:${minute.toString().padLeft(2, '0')} $suffix';
  }

  @override
  bool operator ==(Object other) =>
      other is DigestTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => Object.hash(hour, minute);

  @override
  String toString() => stored;
}

/// One local notification to schedule, at [date] [time] IST.
final class PlannedNotification {
  const PlannedNotification({
    required this.id,
    required this.kind,
    required this.date,
    required this.time,
    required this.title,
    required this.body,
    this.contractId,
    this.companyId,
    this.lenderId,
  });

  /// Stable within a plan: digests 100+day, nudges 200+day, reminders
  /// 1000+n (n < [maxInstallmentReminders]), promise reminders 2000+n
  /// (n < [maxPromiseReminders]), lender interest reminders 3000+n.
  /// The scheduler cancels everything before re-scheduling.
  final int id;
  final NotificationKind kind;
  final CivilDate date;
  final DigestTime time;
  final String title;
  final String body;

  /// [NotificationKind.installment] and [NotificationKind.promise]: the loan
  /// to collect on.
  final String? contractId;

  /// The company the plan was made for (deep links carry it, so a tapped
  /// notification never opens inside another company).
  final String? companyId;

  /// [NotificationKind.lenderInterest]: the Vault lender to pay.
  final String? lenderId;

  @override
  bool operator ==(Object other) =>
      other is PlannedNotification &&
      other.id == id &&
      other.kind == kind &&
      other.date == date &&
      other.time == time &&
      other.title == title &&
      other.body == body &&
      other.contractId == contractId &&
      other.companyId == companyId &&
      other.lenderId == lenderId;

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    date,
    time,
    title,
    body,
    contractId,
    companyId,
    lenderId,
  );

  @override
  String toString() =>
      'PlannedNotification($id ${kind.name} $date $time "$title" "$body")';
}

/// Base ids per kind (see [PlannedNotification.id]).
const int digestIdBase = 100;
const int overdueIdBase = 200;
const int installmentIdBase = 1000;
const int promiseIdBase = 2000;
const int lenderInterestIdBase = 3000;

/// Builds the local-notification plan for the active company.
///
/// Pure: the caller passes the projected rows, so the plan never reads a
/// clock or the database.
///
/// - [rows]: schedule rows due in `today .. today + windowDays - 1`
///   (`PortfolioMetrics.dueItemsBetween`). History rows, auto-extension rows
///   (they re-plan money that is already overdue) and fully paid rows never
///   notify.
/// - [overdue]: today's overdue rows (`PortfolioMetrics.overdueList`), less
///   what open promises hold.
/// - [promised]: loans whose open promise holds money
///   (`PortfolioMetrics.promisedLoans`). Each gets one reminder on its
///   promised date (overdue-nudge setting); its held overdue money joins
///   the nudge only after that date (the plan assumes it is broken). Kept
///   or withdrawn promises drop out of the inputs, so the re-run plan
///   cancels their reminder.
/// - [companyId]: carried on every entry (deep links name their company).
///   Ids are per plan, not per company: the scheduler cancels every pending
///   and delivered notification when the active company changes.
/// - [nowMinuteOfDay]: the IST time now. Today's slot is planned only while
///   the digest time is still ahead.
///
/// Every notification fires at the digest time. For a future day the plan
/// assumes no further payments: a row still open becomes overdue the day
/// after it is due, and today's overdue rows age by one day per day. Any
/// payment, reversal, reschedule, rollover or sync re-runs the plan.
List<PlannedNotification> planCollectionNotifications({
  required NotificationPrefs prefs,
  required CivilDate today,
  required int nowMinuteOfDay,
  required List<DueRowItem> rows,
  required List<OverdueItem> overdue,
  List<PromisedLoan> promised = const <PromisedLoan>[],
  required String companyName,
  String? companyId,
  int windowDays = notificationWindowDays,
  int maxReminders = maxInstallmentReminders,
  int maxPromises = maxPromiseReminders,
}) {
  assert(
    promiseIdBase + maxPromises <= lenderInterestIdBase,
    'promise ids must stay below the lender range',
  );
  // Deterministic numbering: by promised date (the day loop), then by
  // contract id, whatever order the caller passed.
  final promisedSorted = <PromisedLoan>[...promised]
    ..sort((PromisedLoan a, PromisedLoan b) {
      final byDate = a.promisedOn.compareTo(b.promisedOn);
      return byDate != 0 ? byDate : a.contractId.compareTo(b.contractId);
    });
  final time = DigestTime.parse(prefs.digestTime);
  final last = today.addDays(windowDays - 1);
  final open = <DueRowItem>[
    for (final r in rows)
      if (!r.isHistory &&
          !r.isExtension &&
          !r.isPaid &&
          !r.dueDate.isBefore(today) &&
          !r.dueDate.isAfter(last))
        r,
  ];

  final out = <PlannedNotification>[];
  var reminders = 0;
  var promiseReminders = 0;
  for (var d = 0; d < windowDays; d++) {
    if (d == 0 && nowMinuteOfDay >= time.minuteOfDay) continue;
    final date = today.addDays(d);
    final dueThatDay = <DueRowItem>[
      for (final r in open)
        if (r.dueDate == date) r,
    ];

    if (prefs.digestEnabled && dueThatDay.isNotEmpty) {
      final total = Money.sum(dueThatDay.map((DueRowItem r) => r.remaining));
      out.add(
        PlannedNotification(
          id: digestIdBase + d,
          kind: NotificationKind.digest,
          date: date,
          time: time,
          title: companyName,
          companyId: companyId,
          body:
              '${_count(dueThatDay.length, 'collection')} due today · '
              '${formatInr(total)}',
        ),
      );
    }

    if (prefs.perInstallmentEnabled) {
      for (final r in dueThatDay) {
        if (reminders >= maxReminders) break;
        out.add(
          PlannedNotification(
            id: installmentIdBase + reminders,
            kind: NotificationKind.installment,
            date: date,
            time: time,
            title: companyName,
            companyId: companyId,
            body:
                '${r.borrowerName} · Loan ${_loanNo(r.loanNo)} · '
                '${formatInr(r.remaining)} due today',
            contractId: r.contractId,
          ),
        );
        reminders++;
      }
    }

    if (prefs.overdueNudgeEnabled) {
      for (final l in promisedSorted) {
        if (promiseReminders >= maxPromises) break;
        if (l.promisedOn != date) continue;
        out.add(
          PlannedNotification(
            id: promiseIdBase + promiseReminders,
            kind: NotificationKind.promise,
            date: date,
            time: time,
            title: companyName,
            companyId: companyId,
            body:
                '${l.borrowerName} promised ${formatInr(l.toCollect)} today · '
                'Loan ${_loanNo(l.loanNo)}',
            contractId: l.contractId,
          ),
        );
        promiseReminders++;
      }
    }

    if (prefs.overdueNudgeEnabled) {
      var count = 0;
      var amount = 0;
      var maxDays = 0;
      for (final o in overdue) {
        count++;
        amount += o.amount.paise;
        final days = o.daysOverdue + d;
        if (days > maxDays) maxDays = days;
      }
      for (final r in open) {
        if (!r.dueDate.isBefore(date)) continue;
        // Held money stays out while its promise is open (through the
        // promised date).
        final held = r.promisedOn != null && !date.isAfter(r.promisedOn!)
            ? r.held
            : Money.zero;
        final left = r.remaining - held;
        if (!left.isPositive) continue;
        count++;
        amount += left.paise;
        final days = r.dueDate.daysBetween(date);
        if (days > maxDays) maxDays = days;
      }
      for (final l in promised) {
        // From the day after the promised date the plan assumes it broken:
        // its held overdue money is overdue again.
        if (!date.isAfter(l.promisedOn) || !l.heldOverdue.isPositive) {
          continue;
        }
        count += l.heldOverdueRows;
        amount += l.heldOverdue.paise;
        final days = l.daysOverdue + d;
        if (days > maxDays) maxDays = days;
      }
      if (count > 0) {
        out.add(
          PlannedNotification(
            id: overdueIdBase + d,
            kind: NotificationKind.overdue,
            date: date,
            time: time,
            title: companyName,
            companyId: companyId,
            body:
                '$count overdue · ${formatInr(Money(amount))} · '
                'highest ${_count(maxDays, 'day')}',
          ),
        );
      }
    }
  }
  return List<PlannedNotification>.unmodifiable(out);
}

/// "#04".
String _loanNo(int n) => '#${n.toString().padLeft(2, '0')}';

String _count(int n, String noun) => n == 1 ? '1 $noun' : '$n ${noun}s';
