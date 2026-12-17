// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'contract.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Contract {

@JsonKey(includeToJson: false) String get id;// Identity.
 String get borrowerId; String get borrowerName; String get borrowerPhoneE164; int get loanNo; String? get purpose;/// Optional name the owner gives the loan (≤ 40 characters). Absent or
/// blank = the default name, "Loan #04 · ₹1,50,000" (`loanName`).
@JsonKey(includeIfNull: false) String? get name;/// The latest rename (the loan timeline shows it; the full history is
/// in the activity feed): when, and the owner's display name.
@JsonKey(includeIfNull: false) DateTime? get renamedAt;@JsonKey(includeIfNull: false) String? get renamedByName;// Lifecycle.
 ContractStatus get status;// Loan type (Sprint 11, immutable after create).
/// Which engine projects this loan. A missing field reads as upfront.
/// For `interest`, the `upfront*` fields hold the processing fee,
/// [installmentAmount] is the first period's due and
/// [baseInstallmentCount] is the fixed-style period count (0 =
/// open-ended); both are informational only. Written only for
/// interest loans, so upfront docs keep their pre-Sprint 11 shape.
@JsonKey(unknownEnumValue: ContractKind.upfront, includeIfNull: false, toJson: contractKindToJson) ContractKind get kind;/// Interest loans: the initial rate per period in basis points
/// (1–5000 = 0.01%–50.00%). Later changes are `rateChange` events.
@JsonKey(includeIfNull: false) int? get interestRateBps;/// Interest loans only.
@JsonKey(includeIfNull: false) RepaymentStyle? get repaymentStyle;/// Interest loans, fixed style only: the principal part per period.
@NullableMoneyPaiseConverter()@JsonKey(name: 'principalPerPeriodPaise', includeIfNull: false) Money? get principalPerPeriod;// Origin (immutable after create).
/// `onboarded` for an existing loan entered with its original dates.
@JsonKey(unknownEnumValue: ContractOrigin.standard) ContractOrigin get origin;/// IST date of the onboarding save (set only when onboarded).
@NullableCivilDateConverter() CivilDate? get onboardedOn;/// The paper / old-system loan number (at most 40 characters).
 String? get previousRef;/// How many past payments the onboarding wrote (set only when
/// onboarded; immutable). Lets the detail screen spot a partly synced
/// onboarding ("Onboarding incomplete: X of Y payments synced").
 int? get onboardedPaymentCount;/// Σ of the past payments the onboarding wrote (set only when
/// onboarded; immutable).
@NullableMoneyPaiseConverter()@JsonKey(name: 'onboardedTotalPaise') Money? get onboardedTotal;// Amounts.
/// Repayable principal.
@MoneyPaiseConverter()@JsonKey(name: 'sanctionedPaise') Money get sanctioned; UpfrontMode get upfrontMode;/// Paise when [upfrontMode] is flat; basis points (700 = 7.00%) when
/// percent.
 int get upfrontInput;/// Amount actually deducted up front.
@MoneyPaiseConverter()@JsonKey(name: 'upfrontPaise') Money get upfront;/// sanctioned − upfront (for a rollover: − settled old outstanding too).
@MoneyPaiseConverter()@JsonKey(name: 'netDisbursedPaise') Money get netDisbursed;// Schedule terms.
 Frequency get frequency;/// 1 = Mon … 7 = Sun (weekly).
 int? get preferredWeekday;/// 1–31, clamped to month length (monthly).
 int? get preferredMonthDay;/// Exactly 2 distinct days, each 1–31, ascending (semi-monthly). Each
/// is clamped to the month length. Omitted from the doc when unset.
@JsonKey(includeIfNull: false) List<int>? get scheduleMonthDays;/// 1–8 (custom: every N weeks on [preferredWeekday]). Omitted from the
/// doc when unset.
@JsonKey(includeIfNull: false) int? get everyNWeeks;@MoneyPaiseConverter()@JsonKey(name: 'installmentPaise') Money get installmentAmount; int get baseInstallmentCount;@CivilDateConverter() CivilDate get firstDueDate;@CivilDateConverter() CivilDate get disbursedOn;// Optional details.
 String? get guarantor; String? get notes;// Running total (cache; the projection is the source of truth).
@MoneyPaiseConverter()@JsonKey(name: 'totalPaidPaise') Money get totalPaid;/// Running total of early-closure waivers (cache; not cash).
@MoneyPaiseConverter()@JsonKey(name: 'totalWaivedPaise') Money get totalWaived;// Lifecycle dates.
@NullableCivilDateConverter() CivilDate? get lastPaymentOn; DateTime? get closedAt;// Rollover links.
 String? get rolledOverFromContractId; String? get rolledOverToContractId;@NullableMoneyPaiseConverter()@JsonKey(name: 'rolloverSettledPaise') Money? get rolloverSettled;// Cancellation (set only when status is cancelled; Sprint 9 Task 17b).
/// uid of the owner who cancelled the loan.
 String? get cancelledBy;/// Display name of that owner, for the cancelled-loan detail page.
 String? get cancelledByName;/// Why it was cancelled (required on cancel, e.g. "Entered by mistake").
 String? get cancelledReason;// Audit.
 String get createdBy; DateTime get createdAt; DateTime get updatedAt; int get schemaVersion;
/// Create a copy of Contract
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ContractCopyWith<Contract> get copyWith => _$ContractCopyWithImpl<Contract>(this as Contract, _$identity);

  /// Serializes this Contract to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Contract&&(identical(other.id, id) || other.id == id)&&(identical(other.borrowerId, borrowerId) || other.borrowerId == borrowerId)&&(identical(other.borrowerName, borrowerName) || other.borrowerName == borrowerName)&&(identical(other.borrowerPhoneE164, borrowerPhoneE164) || other.borrowerPhoneE164 == borrowerPhoneE164)&&(identical(other.loanNo, loanNo) || other.loanNo == loanNo)&&(identical(other.purpose, purpose) || other.purpose == purpose)&&(identical(other.name, name) || other.name == name)&&(identical(other.renamedAt, renamedAt) || other.renamedAt == renamedAt)&&(identical(other.renamedByName, renamedByName) || other.renamedByName == renamedByName)&&(identical(other.status, status) || other.status == status)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.interestRateBps, interestRateBps) || other.interestRateBps == interestRateBps)&&(identical(other.repaymentStyle, repaymentStyle) || other.repaymentStyle == repaymentStyle)&&(identical(other.principalPerPeriod, principalPerPeriod) || other.principalPerPeriod == principalPerPeriod)&&(identical(other.origin, origin) || other.origin == origin)&&(identical(other.onboardedOn, onboardedOn) || other.onboardedOn == onboardedOn)&&(identical(other.previousRef, previousRef) || other.previousRef == previousRef)&&(identical(other.onboardedPaymentCount, onboardedPaymentCount) || other.onboardedPaymentCount == onboardedPaymentCount)&&(identical(other.onboardedTotal, onboardedTotal) || other.onboardedTotal == onboardedTotal)&&(identical(other.sanctioned, sanctioned) || other.sanctioned == sanctioned)&&(identical(other.upfrontMode, upfrontMode) || other.upfrontMode == upfrontMode)&&(identical(other.upfrontInput, upfrontInput) || other.upfrontInput == upfrontInput)&&(identical(other.upfront, upfront) || other.upfront == upfront)&&(identical(other.netDisbursed, netDisbursed) || other.netDisbursed == netDisbursed)&&(identical(other.frequency, frequency) || other.frequency == frequency)&&(identical(other.preferredWeekday, preferredWeekday) || other.preferredWeekday == preferredWeekday)&&(identical(other.preferredMonthDay, preferredMonthDay) || other.preferredMonthDay == preferredMonthDay)&&const DeepCollectionEquality().equals(other.scheduleMonthDays, scheduleMonthDays)&&(identical(other.everyNWeeks, everyNWeeks) || other.everyNWeeks == everyNWeeks)&&(identical(other.installmentAmount, installmentAmount) || other.installmentAmount == installmentAmount)&&(identical(other.baseInstallmentCount, baseInstallmentCount) || other.baseInstallmentCount == baseInstallmentCount)&&(identical(other.firstDueDate, firstDueDate) || other.firstDueDate == firstDueDate)&&(identical(other.disbursedOn, disbursedOn) || other.disbursedOn == disbursedOn)&&(identical(other.guarantor, guarantor) || other.guarantor == guarantor)&&(identical(other.notes, notes) || other.notes == notes)&&(identical(other.totalPaid, totalPaid) || other.totalPaid == totalPaid)&&(identical(other.totalWaived, totalWaived) || other.totalWaived == totalWaived)&&(identical(other.lastPaymentOn, lastPaymentOn) || other.lastPaymentOn == lastPaymentOn)&&(identical(other.closedAt, closedAt) || other.closedAt == closedAt)&&(identical(other.rolledOverFromContractId, rolledOverFromContractId) || other.rolledOverFromContractId == rolledOverFromContractId)&&(identical(other.rolledOverToContractId, rolledOverToContractId) || other.rolledOverToContractId == rolledOverToContractId)&&(identical(other.rolloverSettled, rolloverSettled) || other.rolloverSettled == rolloverSettled)&&(identical(other.cancelledBy, cancelledBy) || other.cancelledBy == cancelledBy)&&(identical(other.cancelledByName, cancelledByName) || other.cancelledByName == cancelledByName)&&(identical(other.cancelledReason, cancelledReason) || other.cancelledReason == cancelledReason)&&(identical(other.createdBy, createdBy) || other.createdBy == createdBy)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hashAll([runtimeType,id,borrowerId,borrowerName,borrowerPhoneE164,loanNo,purpose,name,renamedAt,renamedByName,status,kind,interestRateBps,repaymentStyle,principalPerPeriod,origin,onboardedOn,previousRef,onboardedPaymentCount,onboardedTotal,sanctioned,upfrontMode,upfrontInput,upfront,netDisbursed,frequency,preferredWeekday,preferredMonthDay,const DeepCollectionEquality().hash(scheduleMonthDays),everyNWeeks,installmentAmount,baseInstallmentCount,firstDueDate,disbursedOn,guarantor,notes,totalPaid,totalWaived,lastPaymentOn,closedAt,rolledOverFromContractId,rolledOverToContractId,rolloverSettled,cancelledBy,cancelledByName,cancelledReason,createdBy,createdAt,updatedAt,schemaVersion]);

@override
String toString() {
  return 'Contract(id: $id, borrowerId: $borrowerId, borrowerName: $borrowerName, borrowerPhoneE164: $borrowerPhoneE164, loanNo: $loanNo, purpose: $purpose, name: $name, renamedAt: $renamedAt, renamedByName: $renamedByName, status: $status, kind: $kind, interestRateBps: $interestRateBps, repaymentStyle: $repaymentStyle, principalPerPeriod: $principalPerPeriod, origin: $origin, onboardedOn: $onboardedOn, previousRef: $previousRef, onboardedPaymentCount: $onboardedPaymentCount, onboardedTotal: $onboardedTotal, sanctioned: $sanctioned, upfrontMode: $upfrontMode, upfrontInput: $upfrontInput, upfront: $upfront, netDisbursed: $netDisbursed, frequency: $frequency, preferredWeekday: $preferredWeekday, preferredMonthDay: $preferredMonthDay, scheduleMonthDays: $scheduleMonthDays, everyNWeeks: $everyNWeeks, installmentAmount: $installmentAmount, baseInstallmentCount: $baseInstallmentCount, firstDueDate: $firstDueDate, disbursedOn: $disbursedOn, guarantor: $guarantor, notes: $notes, totalPaid: $totalPaid, totalWaived: $totalWaived, lastPaymentOn: $lastPaymentOn, closedAt: $closedAt, rolledOverFromContractId: $rolledOverFromContractId, rolledOverToContractId: $rolledOverToContractId, rolloverSettled: $rolloverSettled, cancelledBy: $cancelledBy, cancelledByName: $cancelledByName, cancelledReason: $cancelledReason, createdBy: $createdBy, createdAt: $createdAt, updatedAt: $updatedAt, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class $ContractCopyWith<$Res>  {
  factory $ContractCopyWith(Contract value, $Res Function(Contract) _then) = _$ContractCopyWithImpl;
@useResult
$Res call({
@JsonKey(includeToJson: false) String id, String borrowerId, String borrowerName, String borrowerPhoneE164, int loanNo, String? purpose,@JsonKey(includeIfNull: false) String? name,@JsonKey(includeIfNull: false) DateTime? renamedAt,@JsonKey(includeIfNull: false) String? renamedByName, ContractStatus status,@JsonKey(unknownEnumValue: ContractKind.upfront, includeIfNull: false, toJson: contractKindToJson) ContractKind kind,@JsonKey(includeIfNull: false) int? interestRateBps,@JsonKey(includeIfNull: false) RepaymentStyle? repaymentStyle,@NullableMoneyPaiseConverter()@JsonKey(name: 'principalPerPeriodPaise', includeIfNull: false) Money? principalPerPeriod,@JsonKey(unknownEnumValue: ContractOrigin.standard) ContractOrigin origin,@NullableCivilDateConverter() CivilDate? onboardedOn, String? previousRef, int? onboardedPaymentCount,@NullableMoneyPaiseConverter()@JsonKey(name: 'onboardedTotalPaise') Money? onboardedTotal,@MoneyPaiseConverter()@JsonKey(name: 'sanctionedPaise') Money sanctioned, UpfrontMode upfrontMode, int upfrontInput,@MoneyPaiseConverter()@JsonKey(name: 'upfrontPaise') Money upfront,@MoneyPaiseConverter()@JsonKey(name: 'netDisbursedPaise') Money netDisbursed, Frequency frequency, int? preferredWeekday, int? preferredMonthDay,@JsonKey(includeIfNull: false) List<int>? scheduleMonthDays,@JsonKey(includeIfNull: false) int? everyNWeeks,@MoneyPaiseConverter()@JsonKey(name: 'installmentPaise') Money installmentAmount, int baseInstallmentCount,@CivilDateConverter() CivilDate firstDueDate,@CivilDateConverter() CivilDate disbursedOn, String? guarantor, String? notes,@MoneyPaiseConverter()@JsonKey(name: 'totalPaidPaise') Money totalPaid,@MoneyPaiseConverter()@JsonKey(name: 'totalWaivedPaise') Money totalWaived,@NullableCivilDateConverter() CivilDate? lastPaymentOn, DateTime? closedAt, String? rolledOverFromContractId, String? rolledOverToContractId,@NullableMoneyPaiseConverter()@JsonKey(name: 'rolloverSettledPaise') Money? rolloverSettled, String? cancelledBy, String? cancelledByName, String? cancelledReason, String createdBy, DateTime createdAt, DateTime updatedAt, int schemaVersion
});




}
/// @nodoc
class _$ContractCopyWithImpl<$Res>
    implements $ContractCopyWith<$Res> {
  _$ContractCopyWithImpl(this._self, this._then);

  final Contract _self;
  final $Res Function(Contract) _then;

/// Create a copy of Contract
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? borrowerId = null,Object? borrowerName = null,Object? borrowerPhoneE164 = null,Object? loanNo = null,Object? purpose = freezed,Object? name = freezed,Object? renamedAt = freezed,Object? renamedByName = freezed,Object? status = null,Object? kind = null,Object? interestRateBps = freezed,Object? repaymentStyle = freezed,Object? principalPerPeriod = freezed,Object? origin = null,Object? onboardedOn = freezed,Object? previousRef = freezed,Object? onboardedPaymentCount = freezed,Object? onboardedTotal = freezed,Object? sanctioned = null,Object? upfrontMode = null,Object? upfrontInput = null,Object? upfront = null,Object? netDisbursed = null,Object? frequency = null,Object? preferredWeekday = freezed,Object? preferredMonthDay = freezed,Object? scheduleMonthDays = freezed,Object? everyNWeeks = freezed,Object? installmentAmount = null,Object? baseInstallmentCount = null,Object? firstDueDate = null,Object? disbursedOn = null,Object? guarantor = freezed,Object? notes = freezed,Object? totalPaid = null,Object? totalWaived = null,Object? lastPaymentOn = freezed,Object? closedAt = freezed,Object? rolledOverFromContractId = freezed,Object? rolledOverToContractId = freezed,Object? rolloverSettled = freezed,Object? cancelledBy = freezed,Object? cancelledByName = freezed,Object? cancelledReason = freezed,Object? createdBy = null,Object? createdAt = null,Object? updatedAt = null,Object? schemaVersion = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,borrowerId: null == borrowerId ? _self.borrowerId : borrowerId // ignore: cast_nullable_to_non_nullable
as String,borrowerName: null == borrowerName ? _self.borrowerName : borrowerName // ignore: cast_nullable_to_non_nullable
as String,borrowerPhoneE164: null == borrowerPhoneE164 ? _self.borrowerPhoneE164 : borrowerPhoneE164 // ignore: cast_nullable_to_non_nullable
as String,loanNo: null == loanNo ? _self.loanNo : loanNo // ignore: cast_nullable_to_non_nullable
as int,purpose: freezed == purpose ? _self.purpose : purpose // ignore: cast_nullable_to_non_nullable
as String?,name: freezed == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String?,renamedAt: freezed == renamedAt ? _self.renamedAt : renamedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,renamedByName: freezed == renamedByName ? _self.renamedByName : renamedByName // ignore: cast_nullable_to_non_nullable
as String?,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as ContractStatus,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as ContractKind,interestRateBps: freezed == interestRateBps ? _self.interestRateBps : interestRateBps // ignore: cast_nullable_to_non_nullable
as int?,repaymentStyle: freezed == repaymentStyle ? _self.repaymentStyle : repaymentStyle // ignore: cast_nullable_to_non_nullable
as RepaymentStyle?,principalPerPeriod: freezed == principalPerPeriod ? _self.principalPerPeriod : principalPerPeriod // ignore: cast_nullable_to_non_nullable
as Money?,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as ContractOrigin,onboardedOn: freezed == onboardedOn ? _self.onboardedOn : onboardedOn // ignore: cast_nullable_to_non_nullable
as CivilDate?,previousRef: freezed == previousRef ? _self.previousRef : previousRef // ignore: cast_nullable_to_non_nullable
as String?,onboardedPaymentCount: freezed == onboardedPaymentCount ? _self.onboardedPaymentCount : onboardedPaymentCount // ignore: cast_nullable_to_non_nullable
as int?,onboardedTotal: freezed == onboardedTotal ? _self.onboardedTotal : onboardedTotal // ignore: cast_nullable_to_non_nullable
as Money?,sanctioned: null == sanctioned ? _self.sanctioned : sanctioned // ignore: cast_nullable_to_non_nullable
as Money,upfrontMode: null == upfrontMode ? _self.upfrontMode : upfrontMode // ignore: cast_nullable_to_non_nullable
as UpfrontMode,upfrontInput: null == upfrontInput ? _self.upfrontInput : upfrontInput // ignore: cast_nullable_to_non_nullable
as int,upfront: null == upfront ? _self.upfront : upfront // ignore: cast_nullable_to_non_nullable
as Money,netDisbursed: null == netDisbursed ? _self.netDisbursed : netDisbursed // ignore: cast_nullable_to_non_nullable
as Money,frequency: null == frequency ? _self.frequency : frequency // ignore: cast_nullable_to_non_nullable
as Frequency,preferredWeekday: freezed == preferredWeekday ? _self.preferredWeekday : preferredWeekday // ignore: cast_nullable_to_non_nullable
as int?,preferredMonthDay: freezed == preferredMonthDay ? _self.preferredMonthDay : preferredMonthDay // ignore: cast_nullable_to_non_nullable
as int?,scheduleMonthDays: freezed == scheduleMonthDays ? _self.scheduleMonthDays : scheduleMonthDays // ignore: cast_nullable_to_non_nullable
as List<int>?,everyNWeeks: freezed == everyNWeeks ? _self.everyNWeeks : everyNWeeks // ignore: cast_nullable_to_non_nullable
as int?,installmentAmount: null == installmentAmount ? _self.installmentAmount : installmentAmount // ignore: cast_nullable_to_non_nullable
as Money,baseInstallmentCount: null == baseInstallmentCount ? _self.baseInstallmentCount : baseInstallmentCount // ignore: cast_nullable_to_non_nullable
as int,firstDueDate: null == firstDueDate ? _self.firstDueDate : firstDueDate // ignore: cast_nullable_to_non_nullable
as CivilDate,disbursedOn: null == disbursedOn ? _self.disbursedOn : disbursedOn // ignore: cast_nullable_to_non_nullable
as CivilDate,guarantor: freezed == guarantor ? _self.guarantor : guarantor // ignore: cast_nullable_to_non_nullable
as String?,notes: freezed == notes ? _self.notes : notes // ignore: cast_nullable_to_non_nullable
as String?,totalPaid: null == totalPaid ? _self.totalPaid : totalPaid // ignore: cast_nullable_to_non_nullable
as Money,totalWaived: null == totalWaived ? _self.totalWaived : totalWaived // ignore: cast_nullable_to_non_nullable
as Money,lastPaymentOn: freezed == lastPaymentOn ? _self.lastPaymentOn : lastPaymentOn // ignore: cast_nullable_to_non_nullable
as CivilDate?,closedAt: freezed == closedAt ? _self.closedAt : closedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,rolledOverFromContractId: freezed == rolledOverFromContractId ? _self.rolledOverFromContractId : rolledOverFromContractId // ignore: cast_nullable_to_non_nullable
as String?,rolledOverToContractId: freezed == rolledOverToContractId ? _self.rolledOverToContractId : rolledOverToContractId // ignore: cast_nullable_to_non_nullable
as String?,rolloverSettled: freezed == rolloverSettled ? _self.rolloverSettled : rolloverSettled // ignore: cast_nullable_to_non_nullable
as Money?,cancelledBy: freezed == cancelledBy ? _self.cancelledBy : cancelledBy // ignore: cast_nullable_to_non_nullable
as String?,cancelledByName: freezed == cancelledByName ? _self.cancelledByName : cancelledByName // ignore: cast_nullable_to_non_nullable
as String?,cancelledReason: freezed == cancelledReason ? _self.cancelledReason : cancelledReason // ignore: cast_nullable_to_non_nullable
as String?,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [Contract].
extension ContractPatterns on Contract {
/// A variant of `map` that fallback to returning `orElse`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Contract value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Contract() when $default != null:
return $default(_that);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// Callbacks receives the raw object, upcasted.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case final Subclass2 value:
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Contract value)  $default,){
final _that = this;
switch (_that) {
case _Contract():
return $default(_that);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `map` that fallback to returning `null`.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case final Subclass value:
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Contract value)?  $default,){
final _that = this;
switch (_that) {
case _Contract() when $default != null:
return $default(_that);case _:
  return null;

}
}
/// A variant of `when` that fallback to an `orElse` callback.
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return orElse();
/// }
/// ```

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  String borrowerId,  String borrowerName,  String borrowerPhoneE164,  int loanNo,  String? purpose, @JsonKey(includeIfNull: false)  String? name, @JsonKey(includeIfNull: false)  DateTime? renamedAt, @JsonKey(includeIfNull: false)  String? renamedByName,  ContractStatus status, @JsonKey(unknownEnumValue: ContractKind.upfront, includeIfNull: false, toJson: contractKindToJson)  ContractKind kind, @JsonKey(includeIfNull: false)  int? interestRateBps, @JsonKey(includeIfNull: false)  RepaymentStyle? repaymentStyle, @NullableMoneyPaiseConverter()@JsonKey(name: 'principalPerPeriodPaise', includeIfNull: false)  Money? principalPerPeriod, @JsonKey(unknownEnumValue: ContractOrigin.standard)  ContractOrigin origin, @NullableCivilDateConverter()  CivilDate? onboardedOn,  String? previousRef,  int? onboardedPaymentCount, @NullableMoneyPaiseConverter()@JsonKey(name: 'onboardedTotalPaise')  Money? onboardedTotal, @MoneyPaiseConverter()@JsonKey(name: 'sanctionedPaise')  Money sanctioned,  UpfrontMode upfrontMode,  int upfrontInput, @MoneyPaiseConverter()@JsonKey(name: 'upfrontPaise')  Money upfront, @MoneyPaiseConverter()@JsonKey(name: 'netDisbursedPaise')  Money netDisbursed,  Frequency frequency,  int? preferredWeekday,  int? preferredMonthDay, @JsonKey(includeIfNull: false)  List<int>? scheduleMonthDays, @JsonKey(includeIfNull: false)  int? everyNWeeks, @MoneyPaiseConverter()@JsonKey(name: 'installmentPaise')  Money installmentAmount,  int baseInstallmentCount, @CivilDateConverter()  CivilDate firstDueDate, @CivilDateConverter()  CivilDate disbursedOn,  String? guarantor,  String? notes, @MoneyPaiseConverter()@JsonKey(name: 'totalPaidPaise')  Money totalPaid, @MoneyPaiseConverter()@JsonKey(name: 'totalWaivedPaise')  Money totalWaived, @NullableCivilDateConverter()  CivilDate? lastPaymentOn,  DateTime? closedAt,  String? rolledOverFromContractId,  String? rolledOverToContractId, @NullableMoneyPaiseConverter()@JsonKey(name: 'rolloverSettledPaise')  Money? rolloverSettled,  String? cancelledBy,  String? cancelledByName,  String? cancelledReason,  String createdBy,  DateTime createdAt,  DateTime updatedAt,  int schemaVersion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Contract() when $default != null:
return $default(_that.id,_that.borrowerId,_that.borrowerName,_that.borrowerPhoneE164,_that.loanNo,_that.purpose,_that.name,_that.renamedAt,_that.renamedByName,_that.status,_that.kind,_that.interestRateBps,_that.repaymentStyle,_that.principalPerPeriod,_that.origin,_that.onboardedOn,_that.previousRef,_that.onboardedPaymentCount,_that.onboardedTotal,_that.sanctioned,_that.upfrontMode,_that.upfrontInput,_that.upfront,_that.netDisbursed,_that.frequency,_that.preferredWeekday,_that.preferredMonthDay,_that.scheduleMonthDays,_that.everyNWeeks,_that.installmentAmount,_that.baseInstallmentCount,_that.firstDueDate,_that.disbursedOn,_that.guarantor,_that.notes,_that.totalPaid,_that.totalWaived,_that.lastPaymentOn,_that.closedAt,_that.rolledOverFromContractId,_that.rolledOverToContractId,_that.rolloverSettled,_that.cancelledBy,_that.cancelledByName,_that.cancelledReason,_that.createdBy,_that.createdAt,_that.updatedAt,_that.schemaVersion);case _:
  return orElse();

}
}
/// A `switch`-like method, using callbacks.
///
/// As opposed to `map`, this offers destructuring.
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case Subclass2(:final field2):
///     return ...;
/// }
/// ```

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  String borrowerId,  String borrowerName,  String borrowerPhoneE164,  int loanNo,  String? purpose, @JsonKey(includeIfNull: false)  String? name, @JsonKey(includeIfNull: false)  DateTime? renamedAt, @JsonKey(includeIfNull: false)  String? renamedByName,  ContractStatus status, @JsonKey(unknownEnumValue: ContractKind.upfront, includeIfNull: false, toJson: contractKindToJson)  ContractKind kind, @JsonKey(includeIfNull: false)  int? interestRateBps, @JsonKey(includeIfNull: false)  RepaymentStyle? repaymentStyle, @NullableMoneyPaiseConverter()@JsonKey(name: 'principalPerPeriodPaise', includeIfNull: false)  Money? principalPerPeriod, @JsonKey(unknownEnumValue: ContractOrigin.standard)  ContractOrigin origin, @NullableCivilDateConverter()  CivilDate? onboardedOn,  String? previousRef,  int? onboardedPaymentCount, @NullableMoneyPaiseConverter()@JsonKey(name: 'onboardedTotalPaise')  Money? onboardedTotal, @MoneyPaiseConverter()@JsonKey(name: 'sanctionedPaise')  Money sanctioned,  UpfrontMode upfrontMode,  int upfrontInput, @MoneyPaiseConverter()@JsonKey(name: 'upfrontPaise')  Money upfront, @MoneyPaiseConverter()@JsonKey(name: 'netDisbursedPaise')  Money netDisbursed,  Frequency frequency,  int? preferredWeekday,  int? preferredMonthDay, @JsonKey(includeIfNull: false)  List<int>? scheduleMonthDays, @JsonKey(includeIfNull: false)  int? everyNWeeks, @MoneyPaiseConverter()@JsonKey(name: 'installmentPaise')  Money installmentAmount,  int baseInstallmentCount, @CivilDateConverter()  CivilDate firstDueDate, @CivilDateConverter()  CivilDate disbursedOn,  String? guarantor,  String? notes, @MoneyPaiseConverter()@JsonKey(name: 'totalPaidPaise')  Money totalPaid, @MoneyPaiseConverter()@JsonKey(name: 'totalWaivedPaise')  Money totalWaived, @NullableCivilDateConverter()  CivilDate? lastPaymentOn,  DateTime? closedAt,  String? rolledOverFromContractId,  String? rolledOverToContractId, @NullableMoneyPaiseConverter()@JsonKey(name: 'rolloverSettledPaise')  Money? rolloverSettled,  String? cancelledBy,  String? cancelledByName,  String? cancelledReason,  String createdBy,  DateTime createdAt,  DateTime updatedAt,  int schemaVersion)  $default,) {final _that = this;
switch (_that) {
case _Contract():
return $default(_that.id,_that.borrowerId,_that.borrowerName,_that.borrowerPhoneE164,_that.loanNo,_that.purpose,_that.name,_that.renamedAt,_that.renamedByName,_that.status,_that.kind,_that.interestRateBps,_that.repaymentStyle,_that.principalPerPeriod,_that.origin,_that.onboardedOn,_that.previousRef,_that.onboardedPaymentCount,_that.onboardedTotal,_that.sanctioned,_that.upfrontMode,_that.upfrontInput,_that.upfront,_that.netDisbursed,_that.frequency,_that.preferredWeekday,_that.preferredMonthDay,_that.scheduleMonthDays,_that.everyNWeeks,_that.installmentAmount,_that.baseInstallmentCount,_that.firstDueDate,_that.disbursedOn,_that.guarantor,_that.notes,_that.totalPaid,_that.totalWaived,_that.lastPaymentOn,_that.closedAt,_that.rolledOverFromContractId,_that.rolledOverToContractId,_that.rolloverSettled,_that.cancelledBy,_that.cancelledByName,_that.cancelledReason,_that.createdBy,_that.createdAt,_that.updatedAt,_that.schemaVersion);case _:
  throw StateError('Unexpected subclass');

}
}
/// A variant of `when` that fallback to returning `null`
///
/// It is equivalent to doing:
/// ```dart
/// switch (sealedClass) {
///   case Subclass(:final field):
///     return ...;
///   case _:
///     return null;
/// }
/// ```

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(includeToJson: false)  String id,  String borrowerId,  String borrowerName,  String borrowerPhoneE164,  int loanNo,  String? purpose, @JsonKey(includeIfNull: false)  String? name, @JsonKey(includeIfNull: false)  DateTime? renamedAt, @JsonKey(includeIfNull: false)  String? renamedByName,  ContractStatus status, @JsonKey(unknownEnumValue: ContractKind.upfront, includeIfNull: false, toJson: contractKindToJson)  ContractKind kind, @JsonKey(includeIfNull: false)  int? interestRateBps, @JsonKey(includeIfNull: false)  RepaymentStyle? repaymentStyle, @NullableMoneyPaiseConverter()@JsonKey(name: 'principalPerPeriodPaise', includeIfNull: false)  Money? principalPerPeriod, @JsonKey(unknownEnumValue: ContractOrigin.standard)  ContractOrigin origin, @NullableCivilDateConverter()  CivilDate? onboardedOn,  String? previousRef,  int? onboardedPaymentCount, @NullableMoneyPaiseConverter()@JsonKey(name: 'onboardedTotalPaise')  Money? onboardedTotal, @MoneyPaiseConverter()@JsonKey(name: 'sanctionedPaise')  Money sanctioned,  UpfrontMode upfrontMode,  int upfrontInput, @MoneyPaiseConverter()@JsonKey(name: 'upfrontPaise')  Money upfront, @MoneyPaiseConverter()@JsonKey(name: 'netDisbursedPaise')  Money netDisbursed,  Frequency frequency,  int? preferredWeekday,  int? preferredMonthDay, @JsonKey(includeIfNull: false)  List<int>? scheduleMonthDays, @JsonKey(includeIfNull: false)  int? everyNWeeks, @MoneyPaiseConverter()@JsonKey(name: 'installmentPaise')  Money installmentAmount,  int baseInstallmentCount, @CivilDateConverter()  CivilDate firstDueDate, @CivilDateConverter()  CivilDate disbursedOn,  String? guarantor,  String? notes, @MoneyPaiseConverter()@JsonKey(name: 'totalPaidPaise')  Money totalPaid, @MoneyPaiseConverter()@JsonKey(name: 'totalWaivedPaise')  Money totalWaived, @NullableCivilDateConverter()  CivilDate? lastPaymentOn,  DateTime? closedAt,  String? rolledOverFromContractId,  String? rolledOverToContractId, @NullableMoneyPaiseConverter()@JsonKey(name: 'rolloverSettledPaise')  Money? rolloverSettled,  String? cancelledBy,  String? cancelledByName,  String? cancelledReason,  String createdBy,  DateTime createdAt,  DateTime updatedAt,  int schemaVersion)?  $default,) {final _that = this;
switch (_that) {
case _Contract() when $default != null:
return $default(_that.id,_that.borrowerId,_that.borrowerName,_that.borrowerPhoneE164,_that.loanNo,_that.purpose,_that.name,_that.renamedAt,_that.renamedByName,_that.status,_that.kind,_that.interestRateBps,_that.repaymentStyle,_that.principalPerPeriod,_that.origin,_that.onboardedOn,_that.previousRef,_that.onboardedPaymentCount,_that.onboardedTotal,_that.sanctioned,_that.upfrontMode,_that.upfrontInput,_that.upfront,_that.netDisbursed,_that.frequency,_that.preferredWeekday,_that.preferredMonthDay,_that.scheduleMonthDays,_that.everyNWeeks,_that.installmentAmount,_that.baseInstallmentCount,_that.firstDueDate,_that.disbursedOn,_that.guarantor,_that.notes,_that.totalPaid,_that.totalWaived,_that.lastPaymentOn,_that.closedAt,_that.rolledOverFromContractId,_that.rolledOverToContractId,_that.rolloverSettled,_that.cancelledBy,_that.cancelledByName,_that.cancelledReason,_that.createdBy,_that.createdAt,_that.updatedAt,_that.schemaVersion);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _Contract extends Contract {
  const _Contract({@JsonKey(includeToJson: false) required this.id, required this.borrowerId, required this.borrowerName, required this.borrowerPhoneE164, required this.loanNo, this.purpose, @JsonKey(includeIfNull: false) this.name, @JsonKey(includeIfNull: false) this.renamedAt, @JsonKey(includeIfNull: false) this.renamedByName, this.status = ContractStatus.active, @JsonKey(unknownEnumValue: ContractKind.upfront, includeIfNull: false, toJson: contractKindToJson) this.kind = ContractKind.upfront, @JsonKey(includeIfNull: false) this.interestRateBps, @JsonKey(includeIfNull: false) this.repaymentStyle, @NullableMoneyPaiseConverter()@JsonKey(name: 'principalPerPeriodPaise', includeIfNull: false) this.principalPerPeriod, @JsonKey(unknownEnumValue: ContractOrigin.standard) this.origin = ContractOrigin.standard, @NullableCivilDateConverter() this.onboardedOn, this.previousRef, this.onboardedPaymentCount, @NullableMoneyPaiseConverter()@JsonKey(name: 'onboardedTotalPaise') this.onboardedTotal, @MoneyPaiseConverter()@JsonKey(name: 'sanctionedPaise') required this.sanctioned, required this.upfrontMode, required this.upfrontInput, @MoneyPaiseConverter()@JsonKey(name: 'upfrontPaise') required this.upfront, @MoneyPaiseConverter()@JsonKey(name: 'netDisbursedPaise') required this.netDisbursed, required this.frequency, this.preferredWeekday, this.preferredMonthDay, @JsonKey(includeIfNull: false) final  List<int>? scheduleMonthDays, @JsonKey(includeIfNull: false) this.everyNWeeks, @MoneyPaiseConverter()@JsonKey(name: 'installmentPaise') required this.installmentAmount, required this.baseInstallmentCount, @CivilDateConverter() required this.firstDueDate, @CivilDateConverter() required this.disbursedOn, this.guarantor, this.notes, @MoneyPaiseConverter()@JsonKey(name: 'totalPaidPaise') this.totalPaid = Money.zero, @MoneyPaiseConverter()@JsonKey(name: 'totalWaivedPaise') this.totalWaived = Money.zero, @NullableCivilDateConverter() this.lastPaymentOn, this.closedAt, this.rolledOverFromContractId, this.rolledOverToContractId, @NullableMoneyPaiseConverter()@JsonKey(name: 'rolloverSettledPaise') this.rolloverSettled, this.cancelledBy, this.cancelledByName, this.cancelledReason, required this.createdBy, required this.createdAt, required this.updatedAt, this.schemaVersion = 1}): _scheduleMonthDays = scheduleMonthDays,super._();
  factory _Contract.fromJson(Map<String, dynamic> json) => _$ContractFromJson(json);

@override@JsonKey(includeToJson: false) final  String id;
// Identity.
@override final  String borrowerId;
@override final  String borrowerName;
@override final  String borrowerPhoneE164;
@override final  int loanNo;
@override final  String? purpose;
/// Optional name the owner gives the loan (≤ 40 characters). Absent or
/// blank = the default name, "Loan #04 · ₹1,50,000" (`loanName`).
@override@JsonKey(includeIfNull: false) final  String? name;
/// The latest rename (the loan timeline shows it; the full history is
/// in the activity feed): when, and the owner's display name.
@override@JsonKey(includeIfNull: false) final  DateTime? renamedAt;
@override@JsonKey(includeIfNull: false) final  String? renamedByName;
// Lifecycle.
@override@JsonKey() final  ContractStatus status;
// Loan type (Sprint 11, immutable after create).
/// Which engine projects this loan. A missing field reads as upfront.
/// For `interest`, the `upfront*` fields hold the processing fee,
/// [installmentAmount] is the first period's due and
/// [baseInstallmentCount] is the fixed-style period count (0 =
/// open-ended); both are informational only. Written only for
/// interest loans, so upfront docs keep their pre-Sprint 11 shape.
@override@JsonKey(unknownEnumValue: ContractKind.upfront, includeIfNull: false, toJson: contractKindToJson) final  ContractKind kind;
/// Interest loans: the initial rate per period in basis points
/// (1–5000 = 0.01%–50.00%). Later changes are `rateChange` events.
@override@JsonKey(includeIfNull: false) final  int? interestRateBps;
/// Interest loans only.
@override@JsonKey(includeIfNull: false) final  RepaymentStyle? repaymentStyle;
/// Interest loans, fixed style only: the principal part per period.
@override@NullableMoneyPaiseConverter()@JsonKey(name: 'principalPerPeriodPaise', includeIfNull: false) final  Money? principalPerPeriod;
// Origin (immutable after create).
/// `onboarded` for an existing loan entered with its original dates.
@override@JsonKey(unknownEnumValue: ContractOrigin.standard) final  ContractOrigin origin;
/// IST date of the onboarding save (set only when onboarded).
@override@NullableCivilDateConverter() final  CivilDate? onboardedOn;
/// The paper / old-system loan number (at most 40 characters).
@override final  String? previousRef;
/// How many past payments the onboarding wrote (set only when
/// onboarded; immutable). Lets the detail screen spot a partly synced
/// onboarding ("Onboarding incomplete: X of Y payments synced").
@override final  int? onboardedPaymentCount;
/// Σ of the past payments the onboarding wrote (set only when
/// onboarded; immutable).
@override@NullableMoneyPaiseConverter()@JsonKey(name: 'onboardedTotalPaise') final  Money? onboardedTotal;
// Amounts.
/// Repayable principal.
@override@MoneyPaiseConverter()@JsonKey(name: 'sanctionedPaise') final  Money sanctioned;
@override final  UpfrontMode upfrontMode;
/// Paise when [upfrontMode] is flat; basis points (700 = 7.00%) when
/// percent.
@override final  int upfrontInput;
/// Amount actually deducted up front.
@override@MoneyPaiseConverter()@JsonKey(name: 'upfrontPaise') final  Money upfront;
/// sanctioned − upfront (for a rollover: − settled old outstanding too).
@override@MoneyPaiseConverter()@JsonKey(name: 'netDisbursedPaise') final  Money netDisbursed;
// Schedule terms.
@override final  Frequency frequency;
/// 1 = Mon … 7 = Sun (weekly).
@override final  int? preferredWeekday;
/// 1–31, clamped to month length (monthly).
@override final  int? preferredMonthDay;
/// Exactly 2 distinct days, each 1–31, ascending (semi-monthly). Each
/// is clamped to the month length. Omitted from the doc when unset.
 final  List<int>? _scheduleMonthDays;
/// Exactly 2 distinct days, each 1–31, ascending (semi-monthly). Each
/// is clamped to the month length. Omitted from the doc when unset.
@override@JsonKey(includeIfNull: false) List<int>? get scheduleMonthDays {
  final value = _scheduleMonthDays;
  if (value == null) return null;
  if (_scheduleMonthDays is EqualUnmodifiableListView) return _scheduleMonthDays;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

/// 1–8 (custom: every N weeks on [preferredWeekday]). Omitted from the
/// doc when unset.
@override@JsonKey(includeIfNull: false) final  int? everyNWeeks;
@override@MoneyPaiseConverter()@JsonKey(name: 'installmentPaise') final  Money installmentAmount;
@override final  int baseInstallmentCount;
@override@CivilDateConverter() final  CivilDate firstDueDate;
@override@CivilDateConverter() final  CivilDate disbursedOn;
// Optional details.
@override final  String? guarantor;
@override final  String? notes;
// Running total (cache; the projection is the source of truth).
@override@MoneyPaiseConverter()@JsonKey(name: 'totalPaidPaise') final  Money totalPaid;
/// Running total of early-closure waivers (cache; not cash).
@override@MoneyPaiseConverter()@JsonKey(name: 'totalWaivedPaise') final  Money totalWaived;
// Lifecycle dates.
@override@NullableCivilDateConverter() final  CivilDate? lastPaymentOn;
@override final  DateTime? closedAt;
// Rollover links.
@override final  String? rolledOverFromContractId;
@override final  String? rolledOverToContractId;
@override@NullableMoneyPaiseConverter()@JsonKey(name: 'rolloverSettledPaise') final  Money? rolloverSettled;
// Cancellation (set only when status is cancelled; Sprint 9 Task 17b).
/// uid of the owner who cancelled the loan.
@override final  String? cancelledBy;
/// Display name of that owner, for the cancelled-loan detail page.
@override final  String? cancelledByName;
/// Why it was cancelled (required on cancel, e.g. "Entered by mistake").
@override final  String? cancelledReason;
// Audit.
@override final  String createdBy;
@override final  DateTime createdAt;
@override final  DateTime updatedAt;
@override@JsonKey() final  int schemaVersion;

/// Create a copy of Contract
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ContractCopyWith<_Contract> get copyWith => __$ContractCopyWithImpl<_Contract>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ContractToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _Contract&&(identical(other.id, id) || other.id == id)&&(identical(other.borrowerId, borrowerId) || other.borrowerId == borrowerId)&&(identical(other.borrowerName, borrowerName) || other.borrowerName == borrowerName)&&(identical(other.borrowerPhoneE164, borrowerPhoneE164) || other.borrowerPhoneE164 == borrowerPhoneE164)&&(identical(other.loanNo, loanNo) || other.loanNo == loanNo)&&(identical(other.purpose, purpose) || other.purpose == purpose)&&(identical(other.name, name) || other.name == name)&&(identical(other.renamedAt, renamedAt) || other.renamedAt == renamedAt)&&(identical(other.renamedByName, renamedByName) || other.renamedByName == renamedByName)&&(identical(other.status, status) || other.status == status)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.interestRateBps, interestRateBps) || other.interestRateBps == interestRateBps)&&(identical(other.repaymentStyle, repaymentStyle) || other.repaymentStyle == repaymentStyle)&&(identical(other.principalPerPeriod, principalPerPeriod) || other.principalPerPeriod == principalPerPeriod)&&(identical(other.origin, origin) || other.origin == origin)&&(identical(other.onboardedOn, onboardedOn) || other.onboardedOn == onboardedOn)&&(identical(other.previousRef, previousRef) || other.previousRef == previousRef)&&(identical(other.onboardedPaymentCount, onboardedPaymentCount) || other.onboardedPaymentCount == onboardedPaymentCount)&&(identical(other.onboardedTotal, onboardedTotal) || other.onboardedTotal == onboardedTotal)&&(identical(other.sanctioned, sanctioned) || other.sanctioned == sanctioned)&&(identical(other.upfrontMode, upfrontMode) || other.upfrontMode == upfrontMode)&&(identical(other.upfrontInput, upfrontInput) || other.upfrontInput == upfrontInput)&&(identical(other.upfront, upfront) || other.upfront == upfront)&&(identical(other.netDisbursed, netDisbursed) || other.netDisbursed == netDisbursed)&&(identical(other.frequency, frequency) || other.frequency == frequency)&&(identical(other.preferredWeekday, preferredWeekday) || other.preferredWeekday == preferredWeekday)&&(identical(other.preferredMonthDay, preferredMonthDay) || other.preferredMonthDay == preferredMonthDay)&&const DeepCollectionEquality().equals(other._scheduleMonthDays, _scheduleMonthDays)&&(identical(other.everyNWeeks, everyNWeeks) || other.everyNWeeks == everyNWeeks)&&(identical(other.installmentAmount, installmentAmount) || other.installmentAmount == installmentAmount)&&(identical(other.baseInstallmentCount, baseInstallmentCount) || other.baseInstallmentCount == baseInstallmentCount)&&(identical(other.firstDueDate, firstDueDate) || other.firstDueDate == firstDueDate)&&(identical(other.disbursedOn, disbursedOn) || other.disbursedOn == disbursedOn)&&(identical(other.guarantor, guarantor) || other.guarantor == guarantor)&&(identical(other.notes, notes) || other.notes == notes)&&(identical(other.totalPaid, totalPaid) || other.totalPaid == totalPaid)&&(identical(other.totalWaived, totalWaived) || other.totalWaived == totalWaived)&&(identical(other.lastPaymentOn, lastPaymentOn) || other.lastPaymentOn == lastPaymentOn)&&(identical(other.closedAt, closedAt) || other.closedAt == closedAt)&&(identical(other.rolledOverFromContractId, rolledOverFromContractId) || other.rolledOverFromContractId == rolledOverFromContractId)&&(identical(other.rolledOverToContractId, rolledOverToContractId) || other.rolledOverToContractId == rolledOverToContractId)&&(identical(other.rolloverSettled, rolloverSettled) || other.rolloverSettled == rolloverSettled)&&(identical(other.cancelledBy, cancelledBy) || other.cancelledBy == cancelledBy)&&(identical(other.cancelledByName, cancelledByName) || other.cancelledByName == cancelledByName)&&(identical(other.cancelledReason, cancelledReason) || other.cancelledReason == cancelledReason)&&(identical(other.createdBy, createdBy) || other.createdBy == createdBy)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hashAll([runtimeType,id,borrowerId,borrowerName,borrowerPhoneE164,loanNo,purpose,name,renamedAt,renamedByName,status,kind,interestRateBps,repaymentStyle,principalPerPeriod,origin,onboardedOn,previousRef,onboardedPaymentCount,onboardedTotal,sanctioned,upfrontMode,upfrontInput,upfront,netDisbursed,frequency,preferredWeekday,preferredMonthDay,const DeepCollectionEquality().hash(_scheduleMonthDays),everyNWeeks,installmentAmount,baseInstallmentCount,firstDueDate,disbursedOn,guarantor,notes,totalPaid,totalWaived,lastPaymentOn,closedAt,rolledOverFromContractId,rolledOverToContractId,rolloverSettled,cancelledBy,cancelledByName,cancelledReason,createdBy,createdAt,updatedAt,schemaVersion]);

@override
String toString() {
  return 'Contract(id: $id, borrowerId: $borrowerId, borrowerName: $borrowerName, borrowerPhoneE164: $borrowerPhoneE164, loanNo: $loanNo, purpose: $purpose, name: $name, renamedAt: $renamedAt, renamedByName: $renamedByName, status: $status, kind: $kind, interestRateBps: $interestRateBps, repaymentStyle: $repaymentStyle, principalPerPeriod: $principalPerPeriod, origin: $origin, onboardedOn: $onboardedOn, previousRef: $previousRef, onboardedPaymentCount: $onboardedPaymentCount, onboardedTotal: $onboardedTotal, sanctioned: $sanctioned, upfrontMode: $upfrontMode, upfrontInput: $upfrontInput, upfront: $upfront, netDisbursed: $netDisbursed, frequency: $frequency, preferredWeekday: $preferredWeekday, preferredMonthDay: $preferredMonthDay, scheduleMonthDays: $scheduleMonthDays, everyNWeeks: $everyNWeeks, installmentAmount: $installmentAmount, baseInstallmentCount: $baseInstallmentCount, firstDueDate: $firstDueDate, disbursedOn: $disbursedOn, guarantor: $guarantor, notes: $notes, totalPaid: $totalPaid, totalWaived: $totalWaived, lastPaymentOn: $lastPaymentOn, closedAt: $closedAt, rolledOverFromContractId: $rolledOverFromContractId, rolledOverToContractId: $rolledOverToContractId, rolloverSettled: $rolloverSettled, cancelledBy: $cancelledBy, cancelledByName: $cancelledByName, cancelledReason: $cancelledReason, createdBy: $createdBy, createdAt: $createdAt, updatedAt: $updatedAt, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class _$ContractCopyWith<$Res> implements $ContractCopyWith<$Res> {
  factory _$ContractCopyWith(_Contract value, $Res Function(_Contract) _then) = __$ContractCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(includeToJson: false) String id, String borrowerId, String borrowerName, String borrowerPhoneE164, int loanNo, String? purpose,@JsonKey(includeIfNull: false) String? name,@JsonKey(includeIfNull: false) DateTime? renamedAt,@JsonKey(includeIfNull: false) String? renamedByName, ContractStatus status,@JsonKey(unknownEnumValue: ContractKind.upfront, includeIfNull: false, toJson: contractKindToJson) ContractKind kind,@JsonKey(includeIfNull: false) int? interestRateBps,@JsonKey(includeIfNull: false) RepaymentStyle? repaymentStyle,@NullableMoneyPaiseConverter()@JsonKey(name: 'principalPerPeriodPaise', includeIfNull: false) Money? principalPerPeriod,@JsonKey(unknownEnumValue: ContractOrigin.standard) ContractOrigin origin,@NullableCivilDateConverter() CivilDate? onboardedOn, String? previousRef, int? onboardedPaymentCount,@NullableMoneyPaiseConverter()@JsonKey(name: 'onboardedTotalPaise') Money? onboardedTotal,@MoneyPaiseConverter()@JsonKey(name: 'sanctionedPaise') Money sanctioned, UpfrontMode upfrontMode, int upfrontInput,@MoneyPaiseConverter()@JsonKey(name: 'upfrontPaise') Money upfront,@MoneyPaiseConverter()@JsonKey(name: 'netDisbursedPaise') Money netDisbursed, Frequency frequency, int? preferredWeekday, int? preferredMonthDay,@JsonKey(includeIfNull: false) List<int>? scheduleMonthDays,@JsonKey(includeIfNull: false) int? everyNWeeks,@MoneyPaiseConverter()@JsonKey(name: 'installmentPaise') Money installmentAmount, int baseInstallmentCount,@CivilDateConverter() CivilDate firstDueDate,@CivilDateConverter() CivilDate disbursedOn, String? guarantor, String? notes,@MoneyPaiseConverter()@JsonKey(name: 'totalPaidPaise') Money totalPaid,@MoneyPaiseConverter()@JsonKey(name: 'totalWaivedPaise') Money totalWaived,@NullableCivilDateConverter() CivilDate? lastPaymentOn, DateTime? closedAt, String? rolledOverFromContractId, String? rolledOverToContractId,@NullableMoneyPaiseConverter()@JsonKey(name: 'rolloverSettledPaise') Money? rolloverSettled, String? cancelledBy, String? cancelledByName, String? cancelledReason, String createdBy, DateTime createdAt, DateTime updatedAt, int schemaVersion
});




}
/// @nodoc
class __$ContractCopyWithImpl<$Res>
    implements _$ContractCopyWith<$Res> {
  __$ContractCopyWithImpl(this._self, this._then);

  final _Contract _self;
  final $Res Function(_Contract) _then;

/// Create a copy of Contract
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? borrowerId = null,Object? borrowerName = null,Object? borrowerPhoneE164 = null,Object? loanNo = null,Object? purpose = freezed,Object? name = freezed,Object? renamedAt = freezed,Object? renamedByName = freezed,Object? status = null,Object? kind = null,Object? interestRateBps = freezed,Object? repaymentStyle = freezed,Object? principalPerPeriod = freezed,Object? origin = null,Object? onboardedOn = freezed,Object? previousRef = freezed,Object? onboardedPaymentCount = freezed,Object? onboardedTotal = freezed,Object? sanctioned = null,Object? upfrontMode = null,Object? upfrontInput = null,Object? upfront = null,Object? netDisbursed = null,Object? frequency = null,Object? preferredWeekday = freezed,Object? preferredMonthDay = freezed,Object? scheduleMonthDays = freezed,Object? everyNWeeks = freezed,Object? installmentAmount = null,Object? baseInstallmentCount = null,Object? firstDueDate = null,Object? disbursedOn = null,Object? guarantor = freezed,Object? notes = freezed,Object? totalPaid = null,Object? totalWaived = null,Object? lastPaymentOn = freezed,Object? closedAt = freezed,Object? rolledOverFromContractId = freezed,Object? rolledOverToContractId = freezed,Object? rolloverSettled = freezed,Object? cancelledBy = freezed,Object? cancelledByName = freezed,Object? cancelledReason = freezed,Object? createdBy = null,Object? createdAt = null,Object? updatedAt = null,Object? schemaVersion = null,}) {
  return _then(_Contract(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,borrowerId: null == borrowerId ? _self.borrowerId : borrowerId // ignore: cast_nullable_to_non_nullable
as String,borrowerName: null == borrowerName ? _self.borrowerName : borrowerName // ignore: cast_nullable_to_non_nullable
as String,borrowerPhoneE164: null == borrowerPhoneE164 ? _self.borrowerPhoneE164 : borrowerPhoneE164 // ignore: cast_nullable_to_non_nullable
as String,loanNo: null == loanNo ? _self.loanNo : loanNo // ignore: cast_nullable_to_non_nullable
as int,purpose: freezed == purpose ? _self.purpose : purpose // ignore: cast_nullable_to_non_nullable
as String?,name: freezed == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String?,renamedAt: freezed == renamedAt ? _self.renamedAt : renamedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,renamedByName: freezed == renamedByName ? _self.renamedByName : renamedByName // ignore: cast_nullable_to_non_nullable
as String?,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as ContractStatus,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as ContractKind,interestRateBps: freezed == interestRateBps ? _self.interestRateBps : interestRateBps // ignore: cast_nullable_to_non_nullable
as int?,repaymentStyle: freezed == repaymentStyle ? _self.repaymentStyle : repaymentStyle // ignore: cast_nullable_to_non_nullable
as RepaymentStyle?,principalPerPeriod: freezed == principalPerPeriod ? _self.principalPerPeriod : principalPerPeriod // ignore: cast_nullable_to_non_nullable
as Money?,origin: null == origin ? _self.origin : origin // ignore: cast_nullable_to_non_nullable
as ContractOrigin,onboardedOn: freezed == onboardedOn ? _self.onboardedOn : onboardedOn // ignore: cast_nullable_to_non_nullable
as CivilDate?,previousRef: freezed == previousRef ? _self.previousRef : previousRef // ignore: cast_nullable_to_non_nullable
as String?,onboardedPaymentCount: freezed == onboardedPaymentCount ? _self.onboardedPaymentCount : onboardedPaymentCount // ignore: cast_nullable_to_non_nullable
as int?,onboardedTotal: freezed == onboardedTotal ? _self.onboardedTotal : onboardedTotal // ignore: cast_nullable_to_non_nullable
as Money?,sanctioned: null == sanctioned ? _self.sanctioned : sanctioned // ignore: cast_nullable_to_non_nullable
as Money,upfrontMode: null == upfrontMode ? _self.upfrontMode : upfrontMode // ignore: cast_nullable_to_non_nullable
as UpfrontMode,upfrontInput: null == upfrontInput ? _self.upfrontInput : upfrontInput // ignore: cast_nullable_to_non_nullable
as int,upfront: null == upfront ? _self.upfront : upfront // ignore: cast_nullable_to_non_nullable
as Money,netDisbursed: null == netDisbursed ? _self.netDisbursed : netDisbursed // ignore: cast_nullable_to_non_nullable
as Money,frequency: null == frequency ? _self.frequency : frequency // ignore: cast_nullable_to_non_nullable
as Frequency,preferredWeekday: freezed == preferredWeekday ? _self.preferredWeekday : preferredWeekday // ignore: cast_nullable_to_non_nullable
as int?,preferredMonthDay: freezed == preferredMonthDay ? _self.preferredMonthDay : preferredMonthDay // ignore: cast_nullable_to_non_nullable
as int?,scheduleMonthDays: freezed == scheduleMonthDays ? _self._scheduleMonthDays : scheduleMonthDays // ignore: cast_nullable_to_non_nullable
as List<int>?,everyNWeeks: freezed == everyNWeeks ? _self.everyNWeeks : everyNWeeks // ignore: cast_nullable_to_non_nullable
as int?,installmentAmount: null == installmentAmount ? _self.installmentAmount : installmentAmount // ignore: cast_nullable_to_non_nullable
as Money,baseInstallmentCount: null == baseInstallmentCount ? _self.baseInstallmentCount : baseInstallmentCount // ignore: cast_nullable_to_non_nullable
as int,firstDueDate: null == firstDueDate ? _self.firstDueDate : firstDueDate // ignore: cast_nullable_to_non_nullable
as CivilDate,disbursedOn: null == disbursedOn ? _self.disbursedOn : disbursedOn // ignore: cast_nullable_to_non_nullable
as CivilDate,guarantor: freezed == guarantor ? _self.guarantor : guarantor // ignore: cast_nullable_to_non_nullable
as String?,notes: freezed == notes ? _self.notes : notes // ignore: cast_nullable_to_non_nullable
as String?,totalPaid: null == totalPaid ? _self.totalPaid : totalPaid // ignore: cast_nullable_to_non_nullable
as Money,totalWaived: null == totalWaived ? _self.totalWaived : totalWaived // ignore: cast_nullable_to_non_nullable
as Money,lastPaymentOn: freezed == lastPaymentOn ? _self.lastPaymentOn : lastPaymentOn // ignore: cast_nullable_to_non_nullable
as CivilDate?,closedAt: freezed == closedAt ? _self.closedAt : closedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,rolledOverFromContractId: freezed == rolledOverFromContractId ? _self.rolledOverFromContractId : rolledOverFromContractId // ignore: cast_nullable_to_non_nullable
as String?,rolledOverToContractId: freezed == rolledOverToContractId ? _self.rolledOverToContractId : rolledOverToContractId // ignore: cast_nullable_to_non_nullable
as String?,rolloverSettled: freezed == rolloverSettled ? _self.rolloverSettled : rolloverSettled // ignore: cast_nullable_to_non_nullable
as Money?,cancelledBy: freezed == cancelledBy ? _self.cancelledBy : cancelledBy // ignore: cast_nullable_to_non_nullable
as String?,cancelledByName: freezed == cancelledByName ? _self.cancelledByName : cancelledByName // ignore: cast_nullable_to_non_nullable
as String?,cancelledReason: freezed == cancelledReason ? _self.cancelledReason : cancelledReason // ignore: cast_nullable_to_non_nullable
as String?,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,createdAt: null == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime,updatedAt: null == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
