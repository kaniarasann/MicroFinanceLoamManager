import '../../core/time/civil_date.dart';

/// An Indian financial year: 1 April [startYear] to 31 March
/// [startYear] + 1, on IST civil dates.
final class FinancialYear implements Comparable<FinancialYear> {
  const FinancialYear(this.startYear);

  /// The FY [date] falls in: 31 Mar 2027 → FY 2026-27, 1 Apr 2027 →
  /// FY 2027-28.
  factory FinancialYear.of(CivilDate date) =>
      FinancialYear(date.month >= 4 ? date.year : date.year - 1);

  final int startYear;

  /// 1 April.
  CivilDate get from => CivilDate(startYear, 4, 1);

  /// 31 March of the next year.
  CivilDate get to => CivilDate(startYear + 1, 3, 31);

  /// "FY 2026-27".
  String get label =>
      'FY $startYear-${((startYear + 1) % 100).toString().padLeft(2, '0')}';

  /// "FY2026-27", for file names.
  String get compactLabel => label.replaceFirst(' ', '');

  FinancialYear get previous => FinancialYear(startYear - 1);
  FinancialYear get next => FinancialYear(startYear + 1);

  bool contains(CivilDate date) => !date.isBefore(from) && !date.isAfter(to);

  /// The year picker (F-5, F-7): every FY from [startOn]'s to [today]'s,
  /// oldest first. Never empty: a [today] before [startOn] (a skewed
  /// clock) still lists the start's FY.
  static List<FinancialYear> yearsBetween(CivilDate startOn, CivilDate today) {
    final first = FinancialYear.of(startOn).startYear;
    final last = FinancialYear.of(today).startYear;
    return <FinancialYear>[
      for (var y = first; y <= (last < first ? first : last); y++)
        FinancialYear(y),
    ];
  }

  @override
  int compareTo(FinancialYear other) => startYear.compareTo(other.startYear);

  @override
  bool operator ==(Object other) =>
      other is FinancialYear && other.startYear == startYear;

  @override
  int get hashCode => startYear.hashCode;

  @override
  String toString() => label;
}

/// An inclusive civil-date range. [isEmpty] when [to] is before [from].
final class DateWindow {
  const DateWindow(this.from, this.to);

  final CivilDate from;
  final CivilDate to;

  bool get isEmpty => to.isBefore(from);

  bool contains(CivilDate date) =>
      !isEmpty && !date.isBefore(from) && !date.isAfter(to);

  @override
  bool operator ==(Object other) =>
      other is DateWindow && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => '$from..$to';
}

/// The part of [fy] the Vault reports on (G-1, F-5): from max(FY start,
/// Vault start) to min(FY end, today). Empty for a year wholly before the
/// start or after today.
DateWindow vaultWindow(FinancialYear fy, CivilDate startOn, CivilDate today) =>
    DateWindow(
      fy.from.isBefore(startOn) ? startOn : fy.from,
      fy.to.isAfter(today) ? today : fy.to,
    );
