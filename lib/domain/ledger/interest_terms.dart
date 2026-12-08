/// New interest-loan terms (Sprint 11b, Task 47): validation and the
/// informational figures stored on the contract. Pure.
library;

import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/enums.dart';
import 'interest_projection.dart' show interestForPeriodPaise;
import 'schedule_generator.dart';
import 'upfront.dart';
import 'validators.dart';

/// Most periods of a fixed-principal interest loan (as `maxInstallmentCount`
/// for upfront loans; the rules cap `baseInstallmentCount` at 366).
const int maxInterestPeriods = maxInstallmentCount;

/// The figures an interest loan stores beside its terms (informational
/// only: the replay is the source of truth).
final class InterestLoanFigures {
  const InterestLoanFigures({
    required this.fee,
    required this.netDisbursed,
    required this.firstDue,
    required this.periodCount,
  });

  /// The processing fee (stored in the `upfront*` fields).
  final Money fee;

  /// sanctioned − fee.
  final Money netDisbursed;

  /// I_1 + Q_1: the first period's interest plus (fixed style) its
  /// principal part. Stored as `installmentPaise`.
  final Money firstDue;

  /// Fixed style: ⌈principal ÷ principal per period⌉; open-ended: 0.
  /// Stored as `baseInstallmentCount`.
  final int periodCount;
}

/// The stored figures of valid terms (call [validateInterestLoanTerms]
/// first).
InterestLoanFigures interestLoanFigures({
  required Money sanctioned,
  required UpfrontMode feeMode,
  required int feeInput,
  required int interestRateBps,
  required RepaymentStyle repaymentStyle,
  Money? principalPerPeriod,
}) {
  final fee = computeUpfront(sanctioned, feeMode, feeInput);
  final ppp = repaymentStyle == RepaymentStyle.fixedPrincipal
      ? principalPerPeriod
      : null;
  final interest = interestForPeriodPaise(interestRateBps, sanctioned.paise);
  final part = ppp == null ? 0 : (ppp < sanctioned ? ppp : sanctioned).paise;
  return InterestLoanFigures(
    fee: fee,
    netDisbursed: computeNetDisbursed(sanctioned, fee),
    firstDue: Money(interest + part),
    periodCount: ppp == null ? 0 : installmentCount(sanctioned, ppp),
  );
}

/// Validates new interest-loan terms. Returns every failure (empty =
/// valid). Only the anchors [frequency] uses are checked.
List<ValidationError> validateInterestLoanTerms({
  required Money sanctioned,
  required UpfrontMode feeMode,
  required int feeInput,
  required int? interestRateBps,
  required RepaymentStyle repaymentStyle,
  Money? principalPerPeriod,
  required Frequency frequency,
  int? preferredWeekday,
  int? preferredMonthDay,
  List<int>? scheduleMonthDays,
  int? everyNWeeks,
  required CivilDate firstDueDate,
  required CivilDate disbursedOn,
}) {
  final errors = <ValidationError>[];
  final sanctionedOk = sanctioned.isPositive;
  if (!sanctionedOk) {
    errors.add(
      const ValidationError(
        LedgerFields.sanctioned,
        'Principal must be more than ₹0.',
      ),
    );
  }

  final feeOk = switch (feeMode) {
    UpfrontMode.flat => feeInput >= 0,
    UpfrontMode.percent => feeInput >= 0 && feeInput <= bpsScale,
  };
  if (!feeOk) {
    errors.add(
      ValidationError(
        LedgerFields.upfrontInput,
        feeMode == UpfrontMode.flat
            ? 'Processing fee cannot be negative.'
            : 'Processing fee must be between 0% and 100%.',
      ),
    );
  } else if (sanctionedOk &&
      computeUpfront(sanctioned, feeMode, feeInput) >= sanctioned) {
    errors.add(
      const ValidationError(
        LedgerFields.upfrontInput,
        'Processing fee must be less than the principal.',
      ),
    );
  }

  final rateErrors = validateInterestRateBps(interestRateBps);
  errors.addAll(rateErrors);

  final fixed = repaymentStyle == RepaymentStyle.fixedPrincipal;
  if (fixed) {
    final pppErrors = validatePrincipalPerPeriod(
      principalPerPeriod,
      sanctioned,
    );
    errors.addAll(pppErrors);
    if (pppErrors.isEmpty && sanctionedOk) {
      final n = installmentCount(sanctioned, principalPerPeriod!);
      if (n > maxInterestPeriods) {
        errors.add(
          ValidationError(
            LedgerFields.principalPerPeriod,
            'This makes $n periods; the maximum is $maxInterestPeriods. '
            'Increase the principal per period.',
          ),
        );
      }
    }
  } else if (rateErrors.isEmpty &&
      sanctionedOk &&
      interestForPeriodPaise(interestRateBps!, sanctioned.paise) == 0) {
    errors.add(
      const ValidationError(
        LedgerFields.interestRateBps,
        'At this rate the interest per period rounds to ₹0. Increase the '
        'rate or the principal.',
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
