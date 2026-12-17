import 'package:freezed_annotation/freezed_annotation.dart';

import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import 'enums.dart';
import 'json_converters.dart';

part 'contract.freezed.dart';
part 'contract.g.dart';

/// `companies/{cid}/contracts/{contractId}`.
///
/// Money fields are [Money] in Dart and `int` paise in the document (key
/// names keep the `...Paise` suffix). Civil dates are [CivilDate] in Dart and
/// `'yyyy-MM-dd'` strings in the document.
@freezed
abstract class Contract with _$Contract {
  const factory Contract({
    @JsonKey(includeToJson: false) required String id,

    // Identity.
    required String borrowerId,
    required String borrowerName,
    required String borrowerPhoneE164,
    required int loanNo,
    String? purpose,

    /// Optional name the owner gives the loan (≤ 40 characters). Absent or
    /// blank = the default name, "Loan #04 · ₹1,50,000" (`loanName`).
    @JsonKey(includeIfNull: false) String? name,

    /// The latest rename (the loan timeline shows it; the full history is
    /// in the activity feed): when, and the owner's display name.
    @JsonKey(includeIfNull: false) DateTime? renamedAt,
    @JsonKey(includeIfNull: false) String? renamedByName,

    // Lifecycle.
    @Default(ContractStatus.active) ContractStatus status,

    // Loan type (Sprint 11, immutable after create).
    /// Which engine projects this loan. A missing field reads as upfront.
    /// For `interest`, the `upfront*` fields hold the processing fee,
    /// [installmentAmount] is the first period's due and
    /// [baseInstallmentCount] is the fixed-style period count (0 =
    /// open-ended); both are informational only. Written only for
    /// interest loans, so upfront docs keep their pre-Sprint 11 shape.
    @JsonKey(
      unknownEnumValue: ContractKind.upfront,
      includeIfNull: false,
      toJson: contractKindToJson,
    )
    @Default(ContractKind.upfront)
    ContractKind kind,

    /// Interest loans: the initial rate per period in basis points
    /// (1–5000 = 0.01%–50.00%). Later changes are `rateChange` events.
    @JsonKey(includeIfNull: false) int? interestRateBps,

    /// Interest loans only.
    @JsonKey(includeIfNull: false) RepaymentStyle? repaymentStyle,

    /// Interest loans, fixed style only: the principal part per period.
    @NullableMoneyPaiseConverter()
    @JsonKey(name: 'principalPerPeriodPaise', includeIfNull: false)
    Money? principalPerPeriod,

    // Origin (immutable after create).
    /// `onboarded` for an existing loan entered with its original dates.
    @JsonKey(unknownEnumValue: ContractOrigin.standard)
    @Default(ContractOrigin.standard)
    ContractOrigin origin,

    /// IST date of the onboarding save (set only when onboarded).
    @NullableCivilDateConverter() CivilDate? onboardedOn,

    /// The paper / old-system loan number (at most 40 characters).
    String? previousRef,

    /// How many past payments the onboarding wrote (set only when
    /// onboarded; immutable). Lets the detail screen spot a partly synced
    /// onboarding ("Onboarding incomplete: X of Y payments synced").
    int? onboardedPaymentCount,

    /// Σ of the past payments the onboarding wrote (set only when
    /// onboarded; immutable).
    @NullableMoneyPaiseConverter()
    @JsonKey(name: 'onboardedTotalPaise')
    Money? onboardedTotal,

    // Amounts.
    /// Repayable principal.
    @MoneyPaiseConverter()
    @JsonKey(name: 'sanctionedPaise')
    required Money sanctioned,
    required UpfrontMode upfrontMode,

    /// Paise when [upfrontMode] is flat; basis points (700 = 7.00%) when
    /// percent.
    required int upfrontInput,

    /// Amount actually deducted up front.
    @MoneyPaiseConverter()
    @JsonKey(name: 'upfrontPaise')
    required Money upfront,

    /// sanctioned − upfront (for a rollover: − settled old outstanding too).
    @MoneyPaiseConverter()
    @JsonKey(name: 'netDisbursedPaise')
    required Money netDisbursed,

    // Schedule terms.
    required Frequency frequency,

    /// 1 = Mon … 7 = Sun (weekly).
    int? preferredWeekday,

    /// 1–31, clamped to month length (monthly).
    int? preferredMonthDay,

    /// Exactly 2 distinct days, each 1–31, ascending (semi-monthly). Each
    /// is clamped to the month length. Omitted from the doc when unset.
    @JsonKey(includeIfNull: false) List<int>? scheduleMonthDays,

    /// 1–8 (custom: every N weeks on [preferredWeekday]). Omitted from the
    /// doc when unset.
    @JsonKey(includeIfNull: false) int? everyNWeeks,
    @MoneyPaiseConverter()
    @JsonKey(name: 'installmentPaise')
    required Money installmentAmount,
    required int baseInstallmentCount,
    @CivilDateConverter() required CivilDate firstDueDate,
    @CivilDateConverter() required CivilDate disbursedOn,

    // Optional details.
    String? guarantor,
    String? notes,

    // Running total (cache; the projection is the source of truth).
    @MoneyPaiseConverter()
    @JsonKey(name: 'totalPaidPaise')
    @Default(Money.zero)
    Money totalPaid,

    /// Running total of early-closure waivers (cache; not cash).
    @MoneyPaiseConverter()
    @JsonKey(name: 'totalWaivedPaise')
    @Default(Money.zero)
    Money totalWaived,

    // Lifecycle dates.
    @NullableCivilDateConverter() CivilDate? lastPaymentOn,
    DateTime? closedAt,

    // Rollover links.
    String? rolledOverFromContractId,
    String? rolledOverToContractId,
    @NullableMoneyPaiseConverter()
    @JsonKey(name: 'rolloverSettledPaise')
    Money? rolloverSettled,

    // Cancellation (set only when status is cancelled; Sprint 9 Task 17b).
    /// uid of the owner who cancelled the loan.
    String? cancelledBy,

    /// Display name of that owner, for the cancelled-loan detail page.
    String? cancelledByName,

    /// Why it was cancelled (required on cancel, e.g. "Entered by mistake").
    String? cancelledReason,

    // Audit.
    required String createdBy,
    required DateTime createdAt,
    required DateTime updatedAt,
    @Default(1) int schemaVersion,
  }) = _Contract;

  const Contract._();

  bool get isActive => status == ContractStatus.active;

  bool get isOnboarded => origin == ContractOrigin.onboarded;

  /// True for an interest-per-period loan.
  bool get isInterest => kind == ContractKind.interest;

  factory Contract.fromJson(Map<String, dynamic> json) =>
      _$ContractFromJson(json);
}

/// `kind` as stored: omitted (null) for upfront, so upfront docs keep their
/// pre-Sprint 11 shape; `'interest'` otherwise.
String? contractKindToJson(ContractKind kind) =>
    kind == ContractKind.upfront ? null : kind.name;
