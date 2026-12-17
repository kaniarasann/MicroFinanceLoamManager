import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/contract.dart';
import '../models/enums.dart';

/// Hard ceiling on base installments (keeps a create-contract batch under
/// Firestore's 500-op limit).
const int maxInstallmentCount = 366;

/// Semi-monthly days used when a schedule has none (the 1st and 16th).
const List<int> defaultScheduleMonthDays = <int>[1, 16];

/// Weekday / month-day anchors for a schedule.
final class SchedulePrefs {
  const SchedulePrefs({
    this.weekday,
    this.monthDay,
    this.monthDays,
    this.everyNWeeks,
  });

  /// The anchors stored on [contract].
  factory SchedulePrefs.of(Contract contract) => SchedulePrefs(
    weekday: contract.preferredWeekday,
    monthDay: contract.preferredMonthDay,
    monthDays: contract.scheduleMonthDays,
    everyNWeeks: contract.everyNWeeks,
  );

  /// Only the anchors [frequency] uses; the others are dropped (null):
  /// weekday for weekly and custom, month day for monthly, the day pair
  /// for semi-monthly, N weeks for custom. Writers store exactly these.
  factory SchedulePrefs.only(
    Frequency frequency, {
    int? weekday,
    int? monthDay,
    List<int>? monthDays,
    int? everyNWeeks,
  }) => SchedulePrefs(
    weekday: frequency == Frequency.weekly || frequency == Frequency.custom
        ? weekday
        : null,
    monthDay: frequency == Frequency.monthly ? monthDay : null,
    monthDays: frequency == Frequency.semiMonthly ? monthDays : null,
    everyNWeeks: frequency == Frequency.custom ? everyNWeeks : null,
  );

  /// 1 = Mon … 7 = Sun. Used by [Frequency.weekly] and [Frequency.custom].
  final int? weekday;

  /// 1–31, clamped to the month length. Used by [Frequency.monthly].
  final int? monthDay;

  /// Two days 1–31, each clamped to the month length. Used by
  /// [Frequency.semiMonthly]; null or empty means
  /// [defaultScheduleMonthDays].
  final List<int>? monthDays;

  /// 1–8. Used by [Frequency.custom]; null means 1.
  final int? everyNWeeks;

  @override
  bool operator ==(Object other) =>
      other is SchedulePrefs &&
      other.weekday == weekday &&
      other.monthDay == monthDay &&
      _sameDays(other.monthDays, monthDays) &&
      other.everyNWeeks == everyNWeeks;

  @override
  int get hashCode => Object.hash(
    weekday,
    monthDay,
    monthDays == null ? null : Object.hashAll(monthDays!),
    everyNWeeks,
  );
}

bool _sameDays(List<int>? a, List<int>? b) {
  if (a == null || b == null) return a == b;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// One base installment to be written when a contract is created.
final class PlannedInstallment {
  const PlannedInstallment({
    required this.seq,
    required this.dueDate,
    required this.amount,
  });

  final int seq;
  final CivilDate dueDate;
  final Money amount;

  @override
  bool operator ==(Object other) =>
      other is PlannedInstallment &&
      other.seq == seq &&
      other.dueDate == dueDate &&
      other.amount == amount;

  @override
  int get hashCode => Object.hash(seq, dueDate, amount);

  @override
  String toString() => 'PlannedInstallment($seq, $dueDate, ${amount.paise})';
}

/// n = ⌈sanctioned / installment⌉. Requires both to be positive.
int installmentCount(Money sanctioned, Money installment) {
  if (sanctioned.paise <= 0 || installment.paise <= 0) {
    throw ArgumentError('sanctioned and installment must be positive');
  }
  return (sanctioned.paise + installment.paise - 1) ~/ installment.paise;
}

/// The most rows a fixed tenure may have: every row but the last pays
/// [installment], so more than ⌈sanctioned / installment⌉ rows would leave
/// the last at ₹0 or less. Capped at [maxInstallmentCount]. Requires both
/// amounts to be positive.
int maxTenure(Money sanctioned, Money installment) {
  final n = installmentCount(sanctioned, installment);
  return n < maxInstallmentCount ? n : maxInstallmentCount;
}

/// The first schedule date strictly after [after] for [frequency]:
///
/// - daily: `after + 1`;
/// - weekly: the next date (after [after]) on `prefs.weekday`; with no
///   preferred weekday, `after + 7`;
/// - monthly: the next date (after [after]) whose day is `prefs.monthDay`
///   clamped to that month's length (31 → 28/29 Feb → 31 Mar); with no
///   preferred day, [after]'s own day is the anchor.
///
/// - semiMonthly: the next date (after [after]) whose day is one of
///   `prefs.monthDays`, each clamped to that month's length (31 → 30 Apr).
///   When clamping lands both days on the same date (30 + 31 in February)
///   they collapse into one due date;
/// - custom: the next date (after [after]) on `prefs.weekday`; when
///   [after] is already on that weekday, `after + 7 × everyNWeeks`. With
///   no preferred weekday, `after + 7 × everyNWeeks`.
///
/// When [after] is already on the anchor this is a plain +1 day / +7 days /
/// +1 month step, so it serves both the base schedule and the
/// auto-extension (whose last row may be a rescheduled, off-anchor date).
CivilDate nextDueDate(
  CivilDate after,
  Frequency frequency, [
  SchedulePrefs prefs = const SchedulePrefs(),
]) {
  switch (frequency) {
    case Frequency.semiMonthly:
      final days = prefs.monthDays;
      final anchors = days == null || days.isEmpty
          ? defaultScheduleMonthDays
          : days;
      // The next month always holds a candidate, so `best` is set.
      CivilDate? best;
      for (var m = 0; m <= 1; m++) {
        for (final day in anchors) {
          final c = after.addMonthsClamped(m, preferredDay: day);
          if (c.isAfter(after) && (best == null || c.isBefore(best))) {
            best = c;
          }
        }
      }
      return best!;
    case Frequency.custom:
      final step = 7 * (prefs.everyNWeeks ?? 1);
      final wanted = prefs.weekday;
      if (wanted == null) return after.addDays(step);
      final delta = (wanted - after.weekday) % 7;
      return after.addDays(delta == 0 ? step : delta);
    case Frequency.daily:
      return after.addDays(1);
    case Frequency.weekly:
      final wanted = prefs.weekday;
      if (wanted == null) return after.addDays(7);
      var delta = (wanted - after.weekday) % 7;
      if (delta == 0) delta = 7;
      return after.addDays(delta);
    case Frequency.monthly:
      final anchor = prefs.monthDay ?? after.day;
      final thisMonth = after.addMonthsClamped(0, preferredDay: anchor);
      if (thisMonth.isAfter(after)) return thisMonth;
      return after.addMonthsClamped(1, preferredDay: anchor);
  }
}

/// The first schedule date on or after [from].
///
/// For [Frequency.custom] this is the first `prefs.weekday` on or after
/// [from] ([from] itself with no preferred weekday); the N-week step only
/// applies between due dates.
CivilDate firstDueOnOrAfter(
  CivilDate from,
  Frequency frequency, [
  SchedulePrefs prefs = const SchedulePrefs(),
]) {
  if (frequency == Frequency.custom) {
    final wanted = prefs.weekday ?? from.weekday;
    return from.addDays((wanted - from.weekday) % 7);
  }
  return nextDueDate(from.addDays(-1), frequency, prefs);
}

/// Base schedule: ⌈sanctioned / installment⌉ rows of [installmentAmount],
/// the last taking the remainder (₹1,00,000 at ₹30,000 → 30k, 30k, 30k, 10k).
///
/// With a [tenure] of N there are exactly N rows: rows 1..N−1 pay
/// [installmentAmount] and row N takes `sanctioned − installment × (N−1)`,
/// which may be larger than the others (₹1,50,000 at ₹20,000 over 7 →
/// six × 20k, then 30k). A tenure outside 1..[maxTenure] throws
/// [ArgumentError].
///
/// Dates start at the first anchor date ≥ [firstDueDate] and step with
/// [nextDueDate]. Throws [ArgumentError] on non-positive amounts or more
/// than [maxInstallmentCount] rows; call `validateContractTerms` first.
List<PlannedInstallment> generateSchedule({
  required Money sanctioned,
  required Money installmentAmount,
  required Frequency frequency,
  required CivilDate firstDueDate,
  int? preferredWeekday,
  int? preferredMonthDay,
  List<int>? scheduleMonthDays,
  int? everyNWeeks,
  int? tenure,
}) {
  if (tenure != null) {
    final max = maxTenure(sanctioned, installmentAmount);
    if (tenure < 1 || tenure > max) {
      throw ArgumentError.value(tenure, 'tenure', 'must be 1 to $max');
    }
  }
  final n = tenure ?? installmentCount(sanctioned, installmentAmount);
  if (n > maxInstallmentCount) {
    throw ArgumentError.value(
      n,
      'installmentCount',
      'exceeds $maxInstallmentCount',
    );
  }
  // A missing anchor defaults to the first due date itself.
  final prefs = SchedulePrefs(
    weekday: preferredWeekday ?? firstDueDate.weekday,
    monthDay: preferredMonthDay ?? firstDueDate.day,
    monthDays: scheduleMonthDays,
    everyNWeeks: everyNWeeks,
  );
  final last = sanctioned - installmentAmount * (n - 1);
  final rows = <PlannedInstallment>[];
  var date = firstDueOnOrAfter(firstDueDate, frequency, prefs);
  for (var i = 1; i <= n; i++) {
    if (i > 1) date = nextDueDate(date, frequency, prefs);
    rows.add(
      PlannedInstallment(
        seq: i,
        dueDate: date,
        amount: i == n ? last : installmentAmount,
      ),
    );
  }
  return rows;
}
