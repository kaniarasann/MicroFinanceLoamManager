import '../../core/money/inr_format.dart';
import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/borrower_phone.dart';
import '../models/enums.dart';
import '../models/promise.dart';
import 'schedule_generator.dart';
import 'upfront.dart';

/// A field-level validation failure. [field] is the contract field name the
/// UI binds to (e.g. `sanctioned`, `upfrontInput`).
final class ValidationError {
  const ValidationError(this.field, this.message);

  final String field;
  final String message;

  @override
  bool operator ==(Object other) =>
      other is ValidationError &&
      other.field == field &&
      other.message == message;

  @override
  int get hashCode => Object.hash(field, message);

  @override
  String toString() => 'ValidationError($field: $message)';
}

/// Field names reported by the validators.
abstract final class LedgerFields {
  static const String sanctioned = 'sanctioned';
  static const String upfrontInput = 'upfrontInput';
  static const String installmentAmount = 'installmentAmount';
  static const String preferredWeekday = 'preferredWeekday';
  static const String preferredMonthDay = 'preferredMonthDay';
  static const String installmentCount = 'installmentCount';
  static const String firstDueDate = 'firstDueDate';
  static const String amount = 'amount';
  static const String newDueDate = 'newDueDate';
  static const String paidOn = 'paidOn';

  // Sprint 12: promise to pay.
  static const String promisedOn = 'promisedOn';
  static const String reasonText = 'reasonText';
  static const String note = 'note';

  // Sprint 11: interest loans and the new frequencies.
  static const String interestRateBps = 'interestRateBps';
  static const String scheduleMonthDays = 'scheduleMonthDays';
  static const String everyNWeeks = 'everyNWeeks';
  static const String principalPerPeriod = 'principalPerPeriod';

  // Onboarding an existing loan.
  static const String disbursedOn = 'disbursedOn';
  static const String pastPayments = 'pastPayments';
  static const String openingTotal = 'openingTotal';
  static const String previousRef = 'previousRef';

  /// Field of an error on itemised past payment [index] (0-based, in the
  /// order the payments were passed): `pastPayments.3`.
  static String pastPayment(int index) => '$pastPayments.$index';

  // Extra phone numbers on a borrower (2026-12-15).
  static const String otherPhones = 'otherPhones';

  /// Field of an error on extra number [index] (0-based): `otherPhone.1`.
  static String otherPhone(int index) => 'otherPhone.$index';

  // Combined payment across a borrower's loans (2026-12-15).
  static const String combinedSplit = 'combinedSplit';

  /// Field of an error on one loan's share of a combined payment:
  /// `combinedShare.<contractId>`.
  static String combinedShare(String contractId) =>
      'combinedShare.$contractId';

  /// The row index of a [pastPayment] field, or null for any other field.
  static int? pastPaymentIndex(String field) {
    const prefix = '$pastPayments.';
    if (!field.startsWith(prefix)) return null;
    return int.tryParse(field.substring(prefix.length));
  }
}

/// Validates new-contract terms. Returns every failure (empty = valid).
List<ValidationError> validateContractTerms({
  required Money sanctioned,
  required UpfrontMode upfrontMode,
  required int upfrontInput,
  required Money installmentAmount,
  required Frequency frequency,
  int? preferredWeekday,
  int? preferredMonthDay,
  List<int>? scheduleMonthDays,
  int? everyNWeeks,
  required CivilDate firstDueDate,
  required CivilDate disbursedOn,
  int? tenure,
}) {
  final errors = <ValidationError>[];
  final sanctionedOk = sanctioned.isPositive;
  if (!sanctionedOk) {
    errors.add(
      const ValidationError(
        LedgerFields.sanctioned,
        'Sanctioned amount must be more than ₹0.',
      ),
    );
  }

  switch (upfrontMode) {
    case UpfrontMode.flat:
      if (upfrontInput < 0) {
        errors.add(
          const ValidationError(
            LedgerFields.upfrontInput,
            'Upfront interest cannot be negative.',
          ),
        );
      } else if (sanctionedOk && upfrontInput >= sanctioned.paise) {
        errors.add(
          const ValidationError(
            LedgerFields.upfrontInput,
            'Upfront interest must be less than the sanctioned amount.',
          ),
        );
      }
    case UpfrontMode.percent:
      if (upfrontInput < 0 || upfrontInput > bpsScale) {
        errors.add(
          const ValidationError(
            LedgerFields.upfrontInput,
            'Upfront percentage must be between 0% and 100%.',
          ),
        );
      } else if (sanctionedOk &&
          computeUpfront(sanctioned, upfrontMode, upfrontInput) >= sanctioned) {
        errors.add(
          const ValidationError(
            LedgerFields.upfrontInput,
            'Upfront interest must be less than the sanctioned amount.',
          ),
        );
      }
  }

  final installmentOk = installmentAmount.isPositive;
  if (!installmentOk) {
    errors.add(
      const ValidationError(
        LedgerFields.installmentAmount,
        'Installment amount must be more than ₹0.',
      ),
    );
  } else if (sanctionedOk && installmentAmount > sanctioned) {
    errors.add(
      const ValidationError(
        LedgerFields.installmentAmount,
        'Installment amount cannot exceed the sanctioned amount.',
      ),
    );
  }

  errors.addAll(
    validateFrequencyConfig(
      frequency: frequency,
      preferredWeekday: preferredWeekday,
      preferredMonthDay: preferredMonthDay,
      scheduleMonthDays: scheduleMonthDays,
      everyNWeeks: everyNWeeks,
    ),
  );

  if (sanctionedOk && installmentOk) {
    final max = maxTenure(sanctioned, installmentAmount);
    final tenureOk = tenure == null || (tenure >= 1 && tenure <= max);
    if (!tenureOk) {
      errors.add(
        ValidationError(
          LedgerFields.installmentCount,
          'Choose 1 to $max instalments. More would leave the last '
          'instalment at ₹0 or less.',
        ),
      );
    }
    // The effective row count. A valid tenure is ≤ max ≤ 366, so it clears
    // this check; an invalid one already carries its own error above.
    final n = tenure ?? installmentCount(sanctioned, installmentAmount);
    if (tenureOk && n > maxInstallmentCount) {
      errors.add(
        ValidationError(
          LedgerFields.installmentCount,
          'This makes $n installments; the maximum is $maxInstallmentCount. '
          'Increase the installment amount.',
        ),
      );
    }
  }

  if (firstDueDate.isBefore(disbursedOn)) {
    errors.add(
      const ValidationError(
        LedgerFields.firstDueDate,
        'First due date cannot be before the disbursement date.',
      ),
    );
  }
  return errors;
}

/// The anchors each [frequency] needs (shared by both loan types):
/// - daily: none;
/// - weekly: a weekday 1–7;
/// - monthly: a day 1–31;
/// - semiMonthly: [validateScheduleMonthDays];
/// - custom: a weekday 1–7 and [validateEveryNWeeks].
List<ValidationError> validateFrequencyConfig({
  required Frequency frequency,
  int? preferredWeekday,
  int? preferredMonthDay,
  List<int>? scheduleMonthDays,
  int? everyNWeeks,
}) {
  final errors = <ValidationError>[];
  void checkWeekday() {
    if (preferredWeekday == null ||
        preferredWeekday < 1 ||
        preferredWeekday > 7) {
      errors.add(
        const ValidationError(
          LedgerFields.preferredWeekday,
          'Choose a collection weekday.',
        ),
      );
    }
  }

  switch (frequency) {
    case Frequency.daily:
      break;
    case Frequency.weekly:
      checkWeekday();
    case Frequency.semiMonthly:
      errors.addAll(validateScheduleMonthDays(scheduleMonthDays));
    case Frequency.custom:
      checkWeekday();
      errors.addAll(validateEveryNWeeks(everyNWeeks));
    case Frequency.monthly:
      if (preferredMonthDay == null ||
          preferredMonthDay < 1 ||
          preferredMonthDay > 31) {
        errors.add(
          const ValidationError(
            LedgerFields.preferredMonthDay,
            'Choose a collection day between 1 and 31.',
          ),
        );
      }
  }

  return errors;
}

/// A manual reschedule moves `0 < amount ≤ remaining` of one row to
/// `newDueDate ≥ today`.
List<ValidationError> validateReschedule({
  required Money amount,
  required Money remaining,
  required CivilDate newDueDate,
  required CivilDate today,
}) {
  final errors = <ValidationError>[];
  if (!amount.isPositive) {
    errors.add(
      const ValidationError(
        LedgerFields.amount,
        'Amount must be more than ₹0.',
      ),
    );
  } else if (amount > remaining) {
    errors.add(
      ValidationError(
        LedgerFields.amount,
        'Amount cannot exceed the unpaid ${formatInr(remaining)}.',
      ),
    );
  }
  if (newDueDate.isBefore(today)) {
    errors.add(
      const ValidationError(
        LedgerFields.newDueDate,
        'The new date cannot be in the past.',
      ),
    );
  }
  return errors;
}

/// A payment must be more than ₹0 and at most the [outstanding] balance.
List<ValidationError> validatePaymentAmount(Money amount, Money outstanding) {
  if (!amount.isPositive) {
    return const <ValidationError>[
      ValidationError(LedgerFields.amount, 'Amount must be more than ₹0.'),
    ];
  }
  if (amount > outstanding) {
    return <ValidationError>[
      ValidationError(
        LedgerFields.amount,
        'Amount cannot exceed the outstanding ${formatInr(outstanding)}.',
      ),
    ];
  }
  return const <ValidationError>[];
}

/// Lowest interest rate per period: 1 bp (0.01%).
const int minInterestRateBps = 1;

/// Highest interest rate per period: 5000 bps (50.00%).
const int maxInterestRateBps = 5000;

/// Most weeks between custom-frequency due dates.
const int maxEveryNWeeks = 8;

/// An interest loan's rate per period must be 1–5000 bps (0.01%–50%).
List<ValidationError> validateInterestRateBps(int? rateBps) {
  if (rateBps == null ||
      rateBps < minInterestRateBps ||
      rateBps > maxInterestRateBps) {
    return const <ValidationError>[
      ValidationError(
        LedgerFields.interestRateBps,
        'Enter a rate between 0.01% and 50% per period.',
      ),
    ];
  }
  return const <ValidationError>[];
}

/// Semi-monthly days: exactly 2, each 1–31, distinct and ascending.
List<ValidationError> validateScheduleMonthDays(List<int>? days) {
  if (days == null ||
      days.length != 2 ||
      days.any((int d) => d < 1 || d > 31)) {
    return const <ValidationError>[
      ValidationError(
        LedgerFields.scheduleMonthDays,
        'Choose two collection days between 1 and 31.',
      ),
    ];
  }
  if (days[0] >= days[1]) {
    return const <ValidationError>[
      ValidationError(
        LedgerFields.scheduleMonthDays,
        'Choose two different days, the earlier one first.',
      ),
    ];
  }
  return const <ValidationError>[];
}

/// Custom frequency: every 1–8 weeks.
List<ValidationError> validateEveryNWeeks(int? weeks) {
  if (weeks == null || weeks < 1 || weeks > maxEveryNWeeks) {
    return const <ValidationError>[
      ValidationError(
        LedgerFields.everyNWeeks,
        'Choose every 1 to $maxEveryNWeeks weeks.',
      ),
    ];
  }
  return const <ValidationError>[];
}

/// Fixed-principal interest loans: the principal part per period must be
/// more than ₹0 and at most the [sanctioned] principal.
List<ValidationError> validatePrincipalPerPeriod(
  Money? principalPerPeriod,
  Money sanctioned,
) {
  if (principalPerPeriod == null || !principalPerPeriod.isPositive) {
    return const <ValidationError>[
      ValidationError(
        LedgerFields.principalPerPeriod,
        'Principal per period must be more than ₹0.',
      ),
    ];
  }
  if (sanctioned.isPositive && principalPerPeriod > sanctioned) {
    return const <ValidationError>[
      ValidationError(
        LedgerFields.principalPerPeriod,
        'Principal per period cannot exceed the principal.',
      ),
    ];
  }
  return const <ValidationError>[];
}

/// Longest promise `reasonText` / withdrawal `note` (rules: ≤ 200).
const int maxPromiseText = 200;

/// Furthest promised date, in days after today (B-1).
const int maxPromiseDays = 7;

/// Validates a new promise to pay (B-1). [due] is what the promise may
/// cover: overdue + due today (`promisableAmount`). Returns every failure
/// (empty = valid); the promise form and `PromiseRepository.record` both
/// use it, so a shown error and a blocked save always agree.
List<ValidationError> validatePromise({
  required CivilDate promisedOn,
  required Money amount,
  required Money due,
  required PromiseReason? reasonCode,
  required String? reasonText,
  required CivilDate today,
}) {
  final errors = <ValidationError>[];
  if (promisedOn.isBefore(today) ||
      promisedOn.isAfter(today.addDays(maxPromiseDays))) {
    errors.add(
      const ValidationError(
        LedgerFields.promisedOn,
        'Promise date must be within $maxPromiseDays days.',
      ),
    );
  }
  if (!amount.isPositive) {
    errors.add(
      const ValidationError(
        LedgerFields.amount,
        'Amount must be more than ₹0.',
      ),
    );
  } else if (amount > due) {
    errors.add(
      const ValidationError(
        LedgerFields.amount,
        "Amount is more than what's due.",
      ),
    );
  }
  final text = reasonText?.trim() ?? '';
  if (reasonCode == null ||
      (reasonCode == PromiseReason.other && text.isEmpty)) {
    errors.add(const ValidationError(LedgerFields.reasonText, 'Add a reason.'));
  } else if (text.length > maxPromiseText) {
    errors.add(
      const ValidationError(
        LedgerFields.reasonText,
        'Keep the reason within $maxPromiseText characters.',
      ),
    );
  }
  return errors;
}

/// Validates a withdrawal note (optional, ≤ 200).
List<ValidationError> validatePromiseNote(String? note) {
  final text = note?.trim() ?? '';
  return text.length > maxPromiseText
      ? const <ValidationError>[
          ValidationError(
            LedgerFields.note,
            'Keep the note within $maxPromiseText characters.',
          ),
        ]
      : const <ValidationError>[];
}

/// Most extra numbers a borrower can have.
const int maxOtherPhones = 3;

/// Longest label of an extra number.
const int maxOtherPhoneLabel = 30;

/// Same copy as `IndianPhone.invalidMessage` (core, which the domain cannot
/// import because it depends on Flutter).
const String invalidIndianMobileMessage =
    'Enter a 10-digit Indian mobile number (starts with 6–9).';

final RegExp _indianMobileE164 = RegExp(r'^\+91[6-9][0-9]{9}$');

/// [list] with each label trimmed (blank → null); null when [list] is null
/// or empty, so an empty list is never written. Numbers are kept as given
/// (the repository normalises them to E.164 first).
List<BorrowerPhone>? normaliseOtherPhones(List<BorrowerPhone>? list) {
  if (list == null || list.isEmpty) return null;
  return <BorrowerPhone>[
    for (final p in list)
      BorrowerPhone(e164: p.e164.trim(), label: _blankToNull(p.label)),
  ];
}

String? _blankToNull(String? v) {
  final t = v?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

/// Validates a borrower's extra numbers against its main number
/// [primaryE164]. Numbers must already be normalised to E.164 (an entry
/// that could not be normalised is passed as typed, and fails here).
///
/// - at most [maxOtherPhones] ([LedgerFields.otherPhones]);
/// - each a valid `+91` mobile, not the main number and not repeated, with
///   a trimmed label of at most [maxOtherPhoneLabel] characters
///   ([LedgerFields.otherPhone], one error per row, the number first).
List<ValidationError> validateOtherPhones(
  String primaryE164,
  List<BorrowerPhone> list,
) {
  final errors = <ValidationError>[];
  if (list.length > maxOtherPhones) {
    errors.add(
      const ValidationError(
        LedgerFields.otherPhones,
        'Add at most $maxOtherPhones other numbers.',
      ),
    );
  }
  final seen = <String>{};
  for (var i = 0; i < list.length; i++) {
    final e164 = list[i].e164.trim();
    final label = list[i].label?.trim() ?? '';
    final String? message;
    if (!_indianMobileE164.hasMatch(e164)) {
      message = invalidIndianMobileMessage;
    } else if (e164 == primaryE164) {
      message = 'Same as the main number';
    } else if (!seen.add(e164)) {
      message = 'Already added';
    } else if (label.length > maxOtherPhoneLabel) {
      message = 'Keep the label within $maxOtherPhoneLabel characters.';
    } else {
      message = null;
    }
    if (message != null) {
      errors.add(ValidationError(LedgerFields.otherPhone(i), message));
    }
  }
  return errors;
}
