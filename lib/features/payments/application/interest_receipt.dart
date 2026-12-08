import '../../../core/money/inr_format.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../contracts/application/loan_label.dart';

/// The receipt text for a payment on an interest loan, with its split and
/// the principal left:
///
/// "Received ₹400 (₹200 interest, ₹200 principal) from Ravi Kumar for
/// Loan #04 on 14 Dec 2026 via Cash. Principal outstanding ₹9,800.
/// — Company"
///
/// [split] is the engine's `previewAllocation` for this payment. When it
/// closes the loan the tail reads "Loan #04 closed.".
String interestReceiptMessage({
  required Money amount,
  required InterestPaymentPreview split,
  required String borrowerName,
  required int loanNo,
  required CivilDate paidOn,
  required PaymentMode? mode,
  required String? companyName,
}) {
  final company = companyName == null || companyName.isEmpty
      ? ''
      : ' — $companyName';
  final via = mode == null ? '' : ' via ${paymentModeLabel(mode)}';
  final parts = <String>[
    '${formatInr(split.interest)} interest',
    if (split.deferred.isPositive)
      '${formatInr(split.deferred)} deferred interest',
    '${formatInr(split.principal)} principal',
  ];
  final tail = split.closesLoan
      ? '${loanLabel(loanNo)} closed.'
      : 'Principal outstanding ${formatInr(split.principalAfter)}.';
  return 'Received ${formatInr(amount)} (${parts.join(', ')}) from '
      '$borrowerName for ${loanLabel(loanNo)} on ${formatCivilDate(paidOn)}'
      '$via. $tail$company';
}
