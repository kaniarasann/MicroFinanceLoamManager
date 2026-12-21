/// Pure validators for the capital-lender write paths (2026-12-17 run,
/// Task 11, D-1). `LenderRepository` throws the first error as a
/// `ValidationFailure`; the Add / Edit lender form binds the same lists to
/// `FormGate`, so a shown error and a blocked save agree.
library;

import '../../core/money/inr_format.dart';
import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/vault_lender.dart';
import 'validators.dart' show ValidationError;

/// Form field names of the lender errors.
abstract final class LenderFields {
  static const String name = 'name';
  static const String phone = 'phone';
  static const String rate = 'rate';
  static const String dueDay = 'dueDay';
  static const String openingPrincipal = 'openingPrincipal';
  static const String openingOriginal = 'openingOriginal';
}

/// Longest lender name (rules: 1–60).
const int maxLenderName = 60;

/// Rate bounds in hundredths of a percent per month: > 0% and ≤ 10%.
const int minLenderRateBps = 1;
const int maxLenderRateBps = 1000;

/// Most rate steps a lender may carry (rules: 1–60).
const int maxLenderRates = 60;

final RegExp _rate = RegExp(r'^(\d{1,3})(?:\.(\d{0,2}))?$');
final RegExp _e164 = RegExp(r'^\+91[6-9]\d{9}$');

/// A typed percent ("1.5", "1.50", "2") in hundredths of a percent; null
/// when it is not a number with at most two decimals.
int? parseLenderRateBps(String text) {
  final m = _rate.firstMatch(text.trim());
  if (m == null) return null;
  final whole = int.parse(m.group(1)!);
  final frac = (m.group(2) ?? '').padRight(2, '0');
  return whole * 100 + int.parse(frac);
}

/// The first due date strictly after [today] for [dueDay] (clamped to the
/// month length): the start of the next interest period, from which a rate
/// change applies (D-1).
CivilDate lenderNextPeriodStart(int dueDay, CivilDate today) {
  final last = CivilDate.daysInMonth(today.year, today.month);
  final thisMonth = CivilDate(
    today.year,
    today.month,
    dueDay > last ? last : dueDay,
  );
  return thisMonth.isAfter(today)
      ? thisMonth
      : thisMonth.addMonthsClamped(1, preferredDay: dueDay);
}

List<ValidationError> _name(String name) {
  final n = name.trim();
  if (n.isEmpty) {
    return const <ValidationError>[
      ValidationError(LenderFields.name, 'Enter a name.'),
    ];
  }
  if (n.length > maxLenderName) {
    return const <ValidationError>[
      ValidationError(
        LenderFields.name,
        'Keep the name within $maxLenderName characters.',
      ),
    ];
  }
  return const <ValidationError>[];
}

List<ValidationError> _phone(String? phoneE164) =>
    phoneE164 == null || _e164.hasMatch(phoneE164)
    ? const <ValidationError>[]
    : const <ValidationError>[
        ValidationError(
          LenderFields.phone,
          'Enter a 10-digit Indian mobile number (starts with 6–9).',
        ),
      ];

List<ValidationError> _rateBps(int? rateBps) {
  if (rateBps == null) {
    return const <ValidationError>[
      ValidationError(
        LenderFields.rate,
        'Enter a rate like 1.5 (up to two decimals).',
      ),
    ];
  }
  if (rateBps < minLenderRateBps || rateBps > maxLenderRateBps) {
    return const <ValidationError>[
      ValidationError(
        LenderFields.rate,
        'Enter a rate above 0% and up to 10% a month.',
      ),
    ];
  }
  return const <ValidationError>[];
}

/// D-1: a new lender. [phoneE164] is null when no phone was entered (an
/// invalid typed number is passed through as typed, so it fails here).
/// [openingOriginal] only matters for a flat lender with an opening
/// principal: it must be at least that principal.
List<ValidationError> validateNewLender({
  required String name,
  required String? phoneE164,
  required int? rateBps,
  required LenderInterestType interestType,
  required int? dueDay,
  required Money openingPrincipal,
  required Money openingOriginal,
}) => <ValidationError>[
  ..._name(name),
  ..._phone(phoneE164),
  ..._rateBps(rateBps),
  if (dueDay == null || dueDay < 1 || dueDay > 31)
    const ValidationError(LenderFields.dueDay, 'Pick a due day from 1 to 31.'),
  if (openingPrincipal.isNegative)
    const ValidationError(
      LenderFields.openingPrincipal,
      'The amount cannot be below ₹0.',
    ),
  if (interestType == LenderInterestType.flatOnOriginal &&
      openingPrincipal.isPositive &&
      openingOriginal < openingPrincipal)
    ValidationError(
      LenderFields.openingOriginal,
      'Enter the original amount: at least the '
      '${formatInr(openingPrincipal)} outstanding.',
    ),
  // A flat base restarts once nothing is outstanding, so an original
  // amount with no opening principal would never be charged.
  if (interestType == LenderInterestType.flatOnOriginal &&
      !openingPrincipal.isPositive &&
      openingOriginal.isPositive)
    const ValidationError(
      LenderFields.openingOriginal,
      'Enter the principal still outstanding first, or leave the original '
      'amount empty.',
    ),
];

/// D-1: editing [before]'s name, phone and rate. A new rate (different
/// from the latest step) is appended from [lenderNextPeriodStart]; that is
/// refused when a step from that date or later is already saved (the
/// schedule is append-only, each step later than the last).
List<ValidationError> validateLenderEdit({
  required VaultLender before,
  required String name,
  required String? phoneE164,
  required int? rateBps,
  required CivilDate today,
}) {
  final errors = <ValidationError>[
    ..._name(name),
    ..._phone(phoneE164),
    ..._rateBps(rateBps),
  ];
  final last = before.rates.isEmpty ? null : before.rates.last;
  if (errors.any((ValidationError e) => e.field == LenderFields.rate) ||
      last == null ||
      rateBps == last.rateBps) {
    return errors;
  }
  final from = lenderNextPeriodStart(before.dueDay, today);
  if (!from.isAfter(last.from)) {
    errors.add(
      ValidationError(
        LenderFields.rate,
        'A new rate from ${formatCivilDate(last.from)} is already saved. '
        'You can change it again after that date.',
      ),
    );
  } else if (before.rates.length >= maxLenderRates) {
    errors.add(
      const ValidationError(
        LenderFields.rate,
        'This lender has too many rate changes to add another.',
      ),
    );
  }
  return errors;
}

/// The rate in force on [on]: the last step with `from <= on`, else the
/// first (as the interest replay does); null for an empty schedule.
LenderRate? lenderRateOn(VaultLender lender, CivilDate on) {
  if (lender.rates.isEmpty) return null;
  var rate = lender.rates.first;
  for (final r in lender.rates) {
    if (!r.from.isAfter(on)) rate = r;
  }
  return rate;
}

/// A saved step that starts after [today] (a scheduled rate change), or
/// null.
LenderRate? lenderScheduledRate(VaultLender lender, CivilDate today) {
  if (lender.rates.length < 2) return null;
  final last = lender.rates.last;
  return last.from.isAfter(today) ? last : null;
}
