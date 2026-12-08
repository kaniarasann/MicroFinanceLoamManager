import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/enums.dart';

/// One row of the interest-loan form's preview: a period's due date, its
/// interest on the opening principal, its principal part (fixed style) and
/// the total due.
final class InterestPreviewRow {
  const InterestPreviewRow({
    required this.seq,
    required this.dueDate,
    required this.interest,
    required this.principal,
  });

  final int seq;
  final CivilDate dueDate;
  final Money interest;
  final Money principal;

  Money get total => interest + principal;
}

/// The New loan form's interest-per-period values and everything derived
/// from them live (fee, net cash, per-period interest, period count, last
/// due date, the first periods, validation). Pure; the screen rebuilds it
/// on every edit. Assumes every period is paid exactly on time (the replay
/// in `interest_projection.dart` is the source of truth once saved).
final class InterestLoanDraft {
  const InterestLoanDraft({
    required this.frequency,
    required this.firstDueDate,
    required this.disbursedOn,
    this.sanctioned,
    this.feeMode = UpfrontMode.flat,
    this.feeInput,
    this.interestRateBps,
    this.repaymentStyle = RepaymentStyle.openEnded,
    this.principalPerPeriod,
    this.weekday,
    this.monthDay,
    this.monthDays,
    this.everyNWeeks,
  });

  final Money? sanctioned;
  final UpfrontMode feeMode;

  /// Paise (flat) or basis points (percent); null while empty (= no fee).
  final int? feeInput;

  /// Rate per period in basis points (2.00% = 200); null while empty or
  /// malformed.
  final int? interestRateBps;
  final RepaymentStyle repaymentStyle;
  final Money? principalPerPeriod;
  final Frequency frequency;
  final int? weekday;
  final int? monthDay;
  final List<int>? monthDays;
  final int? everyNWeeks;

  /// As picked (or defaulted); the first period falls on the first anchor
  /// date on or after it ([firstDue]).
  final CivilDate firstDueDate;
  final CivilDate disbursedOn;

  bool get isFixed => repaymentStyle == RepaymentStyle.fixedPrincipal;

  Money get _sanctioned => sanctioned ?? Money.zero;

  /// Only the anchors [frequency] uses.
  SchedulePrefs get anchors => SchedulePrefs.only(
    frequency,
    weekday: weekday,
    monthDay: monthDay,
    monthDays: monthDays,
    everyNWeeks: everyNWeeks,
  );

  /// The schedule anchors with the generator's defaults (as the replay's
  /// `interestSchedulePrefs`).
  SchedulePrefs get _prefs => SchedulePrefs(
    weekday: anchors.weekday ?? firstDueDate.weekday,
    monthDay: anchors.monthDay ?? firstDueDate.day,
    monthDays: anchors.monthDays,
    everyNWeeks: anchors.everyNWeeks,
  );

  List<ValidationError> get errors => validateInterestLoanTerms(
    sanctioned: _sanctioned,
    feeMode: feeMode,
    feeInput: feeInput ?? 0,
    interestRateBps: interestRateBps,
    repaymentStyle: repaymentStyle,
    principalPerPeriod: isFixed ? principalPerPeriod : null,
    frequency: frequency,
    preferredWeekday: anchors.weekday,
    preferredMonthDay: anchors.monthDay,
    scheduleMonthDays: anchors.monthDays,
    everyNWeeks: anchors.everyNWeeks,
    firstDueDate: firstDueDate,
    disbursedOn: disbursedOn,
  );

  bool get isValid => errors.isEmpty;

  /// First error message for [field], if any.
  String? errorFor(String field) {
    for (final e in errors) {
      if (e.field == field) return e.message;
    }
    return null;
  }

  /// The processing fee (₹0 while the principal is empty).
  Money get fee => sanctioned == null
      ? Money.zero
      : computeUpfront(_sanctioned, feeMode, feeInput ?? 0);

  /// Principal − fee: the cash handed over.
  Money get netDisbursed => computeNetDisbursed(_sanctioned, fee);

  /// The first period's interest on the full principal, or null while the
  /// principal or rate is missing.
  Money? get interestPerPeriod {
    final rate = interestRateBps;
    final s = sanctioned;
    if (rate == null || s == null || !s.isPositive) return null;
    return Money(interestForPeriodPaise(rate, s.paise));
  }

  /// d₁: the first anchor date on or after [firstDueDate].
  CivilDate get firstDue => firstDueOnOrAfter(firstDueDate, frequency, _prefs);

  /// The first [count] period due dates.
  List<CivilDate> dueDates(int count) {
    final out = <CivilDate>[];
    var d = firstDue;
    while (out.length < count) {
      out.add(d);
      d = nextDueDate(d, frequency, _prefs);
    }
    return out;
  }

  /// Fixed style: ⌈principal ÷ principal per period⌉ when both are
  /// positive; null otherwise (and for open-ended loans).
  int? get periodCount {
    final s = sanctioned;
    final p = principalPerPeriod;
    if (!isFixed || s == null || p == null) return null;
    if (!s.isPositive || !p.isPositive) return null;
    return installmentCount(s, p);
  }

  /// Fixed style: the projected last due date (the [periodCount]-th
  /// period), or null when the count is unknown or above the maximum.
  CivilDate? get lastDue {
    final n = periodCount;
    if (n == null || n > maxInterestPeriods) return null;
    return dueDates(n).last;
  }

  /// The first [count] periods, paid exactly on time: interest on the
  /// opening principal, plus (fixed style) the principal part, the last
  /// part clearing the remainder. Empty while the terms are invalid.
  List<InterestPreviewRow> preview({int count = 3}) {
    if (!isValid) return const <InterestPreviewRow>[];
    final rate = interestRateBps!;
    final part = isFixed ? principalPerPeriod!.paise : 0;
    final n = isFixed ? periodCount! : count;
    final dates = dueDates(n < count ? n : count);
    var principal = _sanctioned.paise;
    final rows = <InterestPreviewRow>[];
    for (var i = 0; i < dates.length; i++) {
      final interest = interestForPeriodPaise(rate, principal);
      final paid = part < principal ? part : principal;
      rows.add(
        InterestPreviewRow(
          seq: i + 1,
          dueDate: dates[i],
          interest: Money(interest),
          principal: Money(paid),
        ),
      );
      principal -= paid;
    }
    return rows;
  }
}

/// "every week", "every 2 weeks", "twice a month", … for the interest
/// helper line.
String frequencyCadence(Frequency frequency, {int? everyNWeeks}) =>
    switch (frequency) {
      Frequency.daily => 'every day',
      Frequency.weekly => 'every week',
      Frequency.semiMonthly => 'twice a month',
      Frequency.monthly => 'every month',
      Frequency.custom =>
        (everyNWeeks ?? 1) == 1 ? 'every week' : 'every $everyNWeeks weeks',
    };
