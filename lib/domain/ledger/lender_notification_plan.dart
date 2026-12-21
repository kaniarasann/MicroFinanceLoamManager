import '../../core/money/inr_format.dart';
import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/user_settings.dart';
import 'lender_interest.dart';
import 'notification_plan.dart';

/// Upper bound on lender interest reminders in one plan (ids
/// [lenderInterestIdBase] .. +99). With monthly due dates a lender has at
/// most two in a 14-day window, so this only guards Android's alarm limit.
const int maxLenderReminders = 100;

/// Builds the Vault lender interest reminders for the active company
/// (D-5): "Interest due to Ramesh Capital: ₹15,000 today", at the digest
/// time on each lender's interest due date inside the window. They are
/// local notifications to the owner on this phone; lenders are never
/// messaged.
///
/// Pure: the caller passes [lenders] replayed as of [today]
/// (`lenderStatesProvider`), and passes none for collectors and companies
/// without a Vault. A state replayed for another day is skipped.
///
/// - Off when [NotificationPrefs.lenderReminderEnabled] is off.
/// - A lender with no outstanding principal and no interest due gets none.
/// - Today (when today is one of the lender's due dates and the digest
///   time is still ahead, see [nowMinuteOfDay]): the interest due now
///   (`LenderState.interestDue`, arrears included).
/// - The next due date ([LenderState.nextDue], strictly after [today]) when
///   it falls inside the window: what will be payable then
///   (`LenderDue.payable`), assuming nothing more is paid before it. Any
///   lender entry or reversal re-runs the plan.
/// - Nothing to pay (₹0, e.g. interest paid in advance) → no reminder.
///
/// Reminders are ordered by date, then by the order of [lenders] (by
/// name), and numbered [lenderInterestIdBase] + n.
List<PlannedNotification> planLenderNotifications({
  required NotificationPrefs prefs,
  required CivilDate today,
  required int nowMinuteOfDay,
  required List<LenderState> lenders,
  required String companyName,
  String? companyId,
  int windowDays = notificationWindowDays,
  int maxReminders = maxLenderReminders,
}) {
  if (!prefs.lenderReminderEnabled) return const <PlannedNotification>[];
  final time = DigestTime.parse(prefs.digestTime);
  final last = today.addDays(windowDays - 1);
  final todayAhead = nowMinuteOfDay < time.minuteOfDay;

  final due = <({CivilDate on, int order, LenderState s, Money amount})>[];
  for (var i = 0; i < lenders.length; i++) {
    final s = lenders[i];
    // A replay for another day (around midnight) waits for the next run.
    if (s.asOf != today) continue;
    if (!s.outstandingPrincipal.isPositive && !s.interestDue.isPositive) {
      continue;
    }
    if (todayAhead &&
        s.interestDue.isPositive &&
        s.periods.any((LenderPeriod p) => p.dueOn == today)) {
      due.add((on: today, order: i, s: s, amount: s.interestDue));
    }
    final next = s.nextDue;
    // `nextDue` is strictly after `asOf` (= today), so it never repeats
    // today's reminder.
    if (next != null && !next.dueOn.isAfter(last) && next.payable.isPositive) {
      due.add((on: next.dueOn, order: i, s: s, amount: next.payable));
    }
  }
  due.sort((a, b) {
    final byDate = a.on.compareTo(b.on);
    return byDate != 0 ? byDate : a.order.compareTo(b.order);
  });

  return List<PlannedNotification>.unmodifiable(<PlannedNotification>[
    for (var n = 0; n < due.length && n < maxReminders; n++)
      PlannedNotification(
        id: lenderInterestIdBase + n,
        kind: NotificationKind.lenderInterest,
        date: due[n].on,
        time: time,
        title: companyName,
        companyId: companyId,
        lenderId: due[n].s.lender.id,
        body:
            'Interest due to ${due[n].s.lender.name}: '
            '${formatInr(due[n].amount)} today',
      ),
  ]);
}
