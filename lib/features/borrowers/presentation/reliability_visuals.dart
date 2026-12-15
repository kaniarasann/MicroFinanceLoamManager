import 'package:flutter/material.dart';

import '../../../core/time/civil_date.dart';
import '../../../core/widgets/status_pill.dart';
import '../../../domain/ledger/ledger.dart';

/// Labels, icons, status colours and copy of the reliability score (D-2,
/// D-3, G-2), shared by the profile card, the explainer, the list pill and
/// the create-loan summary so they can never disagree.
abstract final class ReliabilityCopy {
  static const String title = 'Reliability';
  static const String howCalculated = 'How is this calculated?';
  static const String viewDetails = 'View details';
  static const String unavailable = 'Score unavailable';
  static const String unavailableBody =
      "The score can't be worked out right now. Loans are not affected.";
  static const String partialNote =
      'Some history could not be loaded. Showing the score from what is '
      'available.';
  static const String newBorrowerLong = 'New borrower: not enough history';
  static const String newBorrowerShort = 'New';
  static const String needsDues =
      'Needs at least $reliabilityMinDues dues in the last 12 months.';
  static const String advisory =
      'This company only. Advisory, never blocks a loan.';
  static const String rules =
      "Waived amounts count as paid. Reversed payments don't count. A due "
      'today counts once it is paid.';
  static const String monthByMonth = 'Month by month';
  static const String noDues = 'No dues in the last 12 months.';
  static const String onTime = 'On time';
  static const String late = 'Late (1–7 days)';
  static const String missed = 'Missed';
  static const String brokenPromises = 'Broken promises';

  static String bandLabel(ReliabilityBand band) => switch (band) {
    ReliabilityBand.reliable => 'Reliable',
    ReliabilityBand.fair => 'Fair',
    ReliabilityBand.risky => 'Risky',
    ReliabilityBand.newBorrower => newBorrowerLong,
  };

  static IconData bandIcon(ReliabilityBand band) => switch (band) {
    ReliabilityBand.reliable => Icons.check_circle_outline,
    ReliabilityBand.fair => Icons.schedule,
    ReliabilityBand.risky => Icons.warning_amber_rounded,
    ReliabilityBand.newBorrower => Icons.eco_outlined,
  };

  static StatusKind bandKind(ReliabilityBand band) => switch (band) {
    ReliabilityBand.reliable => StatusKind.collected,
    ReliabilityBand.fair => StatusKind.upcoming,
    ReliabilityBand.risky => StatusKind.overdue,
    ReliabilityBand.newBorrower => StatusKind.neutral,
  };

  /// "Reliability 86%, Fair. 19 on time, 2 late, 1 missed, 1 broken
  /// promise in the last 12 months."
  static String semantics(ReliabilityScore s) {
    final head = s.percent == null
        ? 'Reliability: $newBorrowerLong.'
        : 'Reliability ${s.percent}%, ${bandLabel(s.band)}.';
    return '$head ${countsLine(s)} in the last 12 months.';
  }

  /// "19 on time · 2 late · 1 missed · 1 broken promise".
  static String countsLine(ReliabilityScore s, {String sep = ', '}) => <String>[
    '${s.onTime} on time',
    '${s.late} late',
    '${s.missed} missed',
    '${s.brokenPromises} broken '
        '${s.brokenPromises == 1 ? 'promise' : 'promises'}',
  ].join(sep);

  /// "Last 12 months · 22 dues · this company only".
  static String caption(ReliabilityScore s) =>
      'Last 12 months · ${s.duesCounted} '
      '${s.duesCounted == 1 ? 'due' : 'dues'} · this company only';

  /// "1 Jan 2026 – 14 Dec 2026".
  static String window(CivilDate start, CivilDate today) =>
      '${formatCivilDate(start)} – ${formatCivilDate(today)}';

  /// Half points as text: 2 → "1", 3 → "1.5".
  static String halves(int n) => n.isEven ? '${n ~/ 2}' : '${n ~/ 2}.5';

  /// Weighted sum ÷ dues before promises, to one decimal (half up): 20 /
  /// 22 → "90.9". Null without dues.
  static String? beforePromises(ReliabilityScore s) {
    final dues = s.duesCounted;
    if (dues == 0) return null;
    final n = (2 * s.onTime + s.late) * 1000;
    final d = 2 * dues;
    final tenths = (2 * n + d) ~/ (2 * d);
    return tenths % 10 == 0
        ? '${tenths ~/ 10}'
        : '${tenths ~/ 10}.${tenths % 10}';
  }

  /// "(19 + 2 × 0.5) ÷ 22 = 90.9% − 5 = 86%". Null for a new borrower.
  static String? formula(ReliabilityScore s) {
    final percent = s.percent;
    final before = beforePromises(s);
    if (percent == null || before == null) return null;
    final penalty = reliabilityBrokenPenalty * s.brokenPromises;
    final head = '(${s.onTime} + ${s.late} × 0.5) ÷ ${s.duesCounted}';
    if (penalty == 0) {
      return before == '$percent'
          ? '$head = $percent%'
          : '$head = $before% ≈ $percent%';
    }
    return '$head = $before% − $penalty = $percent%';
  }

  /// "Jul 2026: 1 on time, 0 late, 1 missed, 1 broken promise".
  static String monthDetail(MonthOutcome m) {
    final parts = m.month.split('-');
    final month = civilMonthShortName(int.parse(parts[1]));
    return '$month ${parts[0]}: ${m.onTime} on time, ${m.late} late, '
        '${m.missed} missed, ${m.brokenPromises} broken '
        '${m.brokenPromises == 1 ? 'promise' : 'promises'}';
  }

  /// "J" for a `'yyyy-MM'` month.
  static String monthInitial(MonthOutcome m) =>
      civilMonthShortName(int.parse(m.month.split('-')[1])).substring(0, 1);
}
