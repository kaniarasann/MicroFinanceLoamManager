import '../../../core/money/inr_format.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/enums.dart';

/// The create-contract form's current values and everything derived from
/// them live (upfront, net cash handover, effective %, cycles, schedule
/// preview, validation). Pure; the screen rebuilds it on every edit.
final class ContractDraft {
  const ContractDraft({
    required this.frequency,
    required this.firstDueDate,
    required this.disbursedOn,
    this.sanctioned,
    this.upfrontMode = UpfrontMode.flat,
    this.upfrontInput,
    this.installmentAmount,
    this.weekday,
    this.monthDay,
    this.monthDays,
    this.everyNWeeks,
    this.tenure,
  });

  final Money? sanctioned;
  final UpfrontMode upfrontMode;

  /// Paise (flat) or basis points (percent); null while empty.
  final int? upfrontInput;
  final Money? installmentAmount;
  final Frequency frequency;
  final int? weekday;
  final int? monthDay;

  /// Semi-monthly: the two collection days (1–31, ascending).
  final List<int>? monthDays;

  /// Custom: every N weeks on [weekday].
  final int? everyNWeeks;

  /// Optional fixed number of installments (upfront New loan only); the
  /// leftover goes on the last one. Null = ⌈sanctioned ÷ installment⌉.
  final int? tenure;

  /// Only the anchors [frequency] uses.
  SchedulePrefs get anchors => SchedulePrefs.only(
    frequency,
    weekday: weekday,
    monthDay: monthDay,
    monthDays: monthDays,
    everyNWeeks: everyNWeeks,
  );
  final CivilDate firstDueDate;
  final CivilDate disbursedOn;

  Money get _sanctioned => sanctioned ?? Money.zero;

  Money get upfront => sanctioned == null
      ? Money.zero
      : computeUpfront(_sanctioned, upfrontMode, upfrontInput ?? 0);

  Money get netDisbursed => computeNetDisbursed(_sanctioned, upfront);

  /// Upfront as basis points of sanctioned.
  int get effectiveBps => effectiveBpsOf(upfront, _sanctioned);

  /// The number of installments: [tenure] when it is in range, else
  /// ⌈sanctioned / installment⌉; null unless both amounts are positive.
  int? get cycles {
    final blank = blankCycles;
    if (blank == null) return null;
    final t = tenure;
    final max = maxTenure(sanctioned!, installmentAmount!);
    return t != null && t >= 1 && t <= max ? t : blank;
  }

  /// ⌈sanctioned / installment⌉ (the count with a blank tenure) when both
  /// amounts are positive.
  int? get blankCycles {
    final s = sanctioned;
    final i = installmentAmount;
    if (s == null || i == null || !s.isPositive || !i.isPositive) return null;
    return installmentCount(s, i);
  }

  /// The last installment with a blank tenure (the smaller remainder, or a
  /// full installment on an exact multiple); null like [blankCycles].
  Money? get blankLastInstallment {
    final n = blankCycles;
    if (n == null) return null;
    return Money(sanctioned!.paise - installmentAmount!.paise * (n - 1));
  }

  List<ValidationError> get errors => validateContractTerms(
    sanctioned: _sanctioned,
    upfrontMode: upfrontMode,
    upfrontInput: upfrontInput ?? 0,
    installmentAmount: installmentAmount ?? Money.zero,
    frequency: frequency,
    preferredWeekday: anchors.weekday,
    preferredMonthDay: anchors.monthDay,
    scheduleMonthDays: anchors.monthDays,
    everyNWeeks: anchors.everyNWeeks,
    firstDueDate: firstDueDate,
    disbursedOn: disbursedOn,
    tenure: tenure,
  );

  /// First error message for [field], if any.
  String? errorFor(String field) {
    for (final e in errors) {
      if (e.field == field) return e.message;
    }
    return null;
  }

  /// The base schedule, or null while the terms are invalid.
  List<PlannedInstallment>? get schedule {
    if (errors.isNotEmpty) return null;
    return generateSchedule(
      sanctioned: _sanctioned,
      installmentAmount: installmentAmount!,
      frequency: frequency,
      firstDueDate: firstDueDate,
      preferredWeekday: anchors.weekday,
      preferredMonthDay: anchors.monthDay,
      scheduleMonthDays: anchors.monthDays,
      everyNWeeks: anchors.everyNWeeks,
      tenure: tenure,
    );
  }
}

/// [effectiveBps] re-exported under a name that does not clash with the
/// getter.
int effectiveBpsOf(Money upfront, Money sanctioned) =>
    effectiveBps(upfront, sanctioned);

/// The default first collection date: the next matching day after [today]
/// (daily: tomorrow; weekly: the next [weekday]; monthly: the next
/// [monthDay], clamped).
CivilDate defaultFirstDue(
  CivilDate today,
  Frequency frequency, {
  int? weekday,
  int? monthDay,
  List<int>? monthDays,
  int? everyNWeeks,
}) => frequency == Frequency.custom
    // The first custom due is the next [weekday]; the N-week step applies
    // only between due dates.
    ? firstDueOnOrAfter(
        today.addDays(1),
        frequency,
        SchedulePrefs(weekday: weekday, everyNWeeks: everyNWeeks),
      )
    : nextDueDate(
        today,
        frequency,
        SchedulePrefs(
          weekday: weekday,
          monthDay: monthDay,
          monthDays: monthDays,
        ),
      );

final RegExp _percentPattern = RegExp(r'^(\d{1,3})(?:\.(\d{0,2}))?$');

/// "7" → 700, "7.5" → 750, "12.25" → 1225 basis points. Null for empty or
/// malformed input or more than two decimals. Range is checked by
/// `validateContractTerms`.
int? parsePercentBps(String input) {
  final m = _percentPattern.firstMatch(input.trim());
  if (m == null) return null;
  final whole = int.parse(m.group(1)!);
  final frac = (m.group(2) ?? '').padRight(2, '0');
  return whole * 100 + int.parse(frac);
}

/// Basis points with one decimal, rounded half up: 700 → "7.0%",
/// 750 → "7.5%", 725 → "7.3%".
String formatBpsPercent(int bps) {
  final tenths = (bps + 5) ~/ 10;
  return '${tenths ~/ 10}.${tenths % 10}%';
}

/// "7 instalments: 6 × ₹20,000 + last ₹30,000" whenever the last row
/// differs from the rest: a fixed tenure's larger last row, or the blank
/// tenure's smaller remainder ("8 instalments: 7 × ₹20,000 + last
/// ₹10,000"). Null for fewer than two rows or all-equal rows.
String? scheduleBreakdown(List<PlannedInstallment> schedule) {
  if (schedule.length < 2) return null;
  final first = schedule.first.amount;
  final last = schedule.last.amount;
  if (last == first) return null;
  return '${schedule.length} instalments: '
      '${schedule.length - 1} × ${formatInr(first)} + last ${formatInr(last)}';
}
