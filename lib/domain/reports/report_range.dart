import '../../core/time/civil_date.dart';

/// How a [ReportRange] was chosen.
enum ReportRangeKind { thisMonth, lastMonth, custom }

/// An inclusive range of IST civil dates for a report (Sprint 9d).
///
/// At most [maxDays] days, which bounds the server reads and the PDF size.
final class ReportRange {
  const ReportRange._(this.kind, this.from, this.to);

  /// The 1st of [today]'s month to [today] (month to date).
  factory ReportRange.thisMonth(CivilDate today) => ReportRange._(
    ReportRangeKind.thisMonth,
    CivilDate(today.year, today.month, 1),
    today,
  );

  /// The whole calendar month before [today]'s month.
  factory ReportRange.lastMonth(CivilDate today) {
    final first = CivilDate(today.year, today.month, 1).addMonthsClamped(-1);
    return ReportRange._(
      ReportRangeKind.lastMonth,
      first,
      CivilDate(
        first.year,
        first.month,
        CivilDate.daysInMonth(first.year, first.month),
      ),
    );
  }

  /// A custom range. Throws [ArgumentError] when [validateCustom] fails.
  factory ReportRange.custom(CivilDate from, CivilDate to) {
    final error = validateCustom(from, to);
    if (error != null) throw ArgumentError(error);
    return ReportRange._(ReportRangeKind.custom, from, to);
  }

  /// The longest range one report may cover.
  static const int maxDays = 366;

  static const String fromAfterToMessage =
      'The start date must be on or before the end date.';

  static const String tooLongMessage =
      'Pick a range of $maxDays days or fewer.';

  /// Null when [from]..[to] is a valid custom range, else the message.
  static String? validateCustom(CivilDate from, CivilDate to) {
    if (from.isAfter(to)) return fromAfterToMessage;
    if (from.daysBetween(to) + 1 > maxDays) return tooLongMessage;
    return null;
  }

  final ReportRangeKind kind;
  final CivilDate from;
  final CivilDate to;

  /// Number of days, both ends included.
  int get days => from.daysBetween(to) + 1;

  bool contains(CivilDate date) => !date.isBefore(from) && !date.isAfter(to);

  /// "October 2026" for a whole calendar month, else "1 Nov 2026 – 20 Nov
  /// 2026".
  String get label {
    final wholeMonth =
        from.day == 1 &&
        to.year == from.year &&
        to.month == from.month &&
        to.day == CivilDate.daysInMonth(to.year, to.month);
    if (wholeMonth) return '${civilMonthName(from.month)} ${from.year}';
    return '${formatCivilDate(from)} – ${formatCivilDate(to)}';
  }

  @override
  bool operator ==(Object other) =>
      other is ReportRange &&
      other.kind == kind &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(kind, from, to);

  @override
  String toString() => 'ReportRange(${kind.name}, $from..$to)';
}

/// IST is UTC+05:30 all year (no daylight saving).
const Duration istOffset = Duration(hours: 5, minutes: 30);

/// The IST civil date of the instant [dateTime].
CivilDate istCivilDateOf(DateTime dateTime) =>
    CivilDate.fromDateTime(dateTime.toUtc().add(istOffset));

/// 00:00 IST on [date], as a UTC instant.
DateTime istStartOfDayUtc(CivilDate date) =>
    DateTime.utc(date.year, date.month, date.day).subtract(istOffset);
