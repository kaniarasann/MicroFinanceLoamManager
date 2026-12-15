// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'promise.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Promise {

@JsonKey(includeToJson: false) String get id; PromiseType get type; String get contractId; String get borrowerId; int get loanNo;/// Promise only: the last day of the payment window (IST).
@NullableCivilDateConverter() CivilDate? get promisedOn;/// Promise only: > 0.
@NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise') Money? get amount;/// Promise only.
 PromiseReason? get reasonCode;/// ≤ 200 characters. Required when [reasonCode] is
/// [PromiseReason.other].
 String? get reasonText;/// IST date it was recorded (from `ist_clock`): the first day of the
/// "kept" payment window.
@CivilDateConverter() CivilDate get recordedOnDate;/// Withdrawal only: the promise it withdraws.
 String? get withdrawsId;/// Withdrawal only, ≤ 200 characters.
 String? get note;/// The `activity` entry written in the same batch.
 String get activityId; String get recordedBy; String get recordedByName;/// Server timestamp; `null` while the write is pending (offline).
 DateTime? get recordedAt; DateTime get clientRecordedAt; int get schemaVersion;
/// Create a copy of Promise
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$PromiseCopyWith<Promise> get copyWith => _$PromiseCopyWithImpl<Promise>(this as Promise, _$identity);

  /// Serializes this Promise to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Promise&&(identical(other.id, id) || other.id == id)&&(identical(other.type, type) || other.type == type)&&(identical(other.contractId, contractId) || other.contractId == contractId)&&(identical(other.borrowerId, borrowerId) || other.borrowerId == borrowerId)&&(identical(other.loanNo, loanNo) || other.loanNo == loanNo)&&(identical(other.promisedOn, promisedOn) || other.promisedOn == promisedOn)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.reasonCode, reasonCode) || other.reasonCode == reasonCode)&&(identical(other.reasonText, reasonText) || other.reasonText == reasonText)&&(identical(other.recordedOnDate, recordedOnDate) || other.recordedOnDate == recordedOnDate)&&(identical(other.withdrawsId, withdrawsId) || other.withdrawsId == withdrawsId)&&(identical(other.note, note) || other.note == note)&&(identical(other.activityId, activityId) || other.activityId == activityId)&&(identical(other.recordedBy, recordedBy) || other.recordedBy == recordedBy)&&(identical(other.recordedByName, recordedByName) || other.recordedByName == recordedByName)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.clientRecordedAt, clientRecordedAt) || other.clientRecordedAt == clientRecordedAt)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,type,contractId,borrowerId,loanNo,promisedOn,amount,reasonCode,reasonText,recordedOnDate,withdrawsId,note,activityId,recordedBy,recordedByName,recordedAt,clientRecordedAt,schemaVersion);

@override
String toString() {
  return 'Promise(id: $id, type: $type, contractId: $contractId, borrowerId: $borrowerId, loanNo: $loanNo, promisedOn: $promisedOn, amount: $amount, reasonCode: $reasonCode, reasonText: $reasonText, recordedOnDate: $recordedOnDate, withdrawsId: $withdrawsId, note: $note, activityId: $activityId, recordedBy: $recordedBy, recordedByName: $recordedByName, recordedAt: $recordedAt, clientRecordedAt: $clientRecordedAt, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class $PromiseCopyWith<$Res>  {
  factory $PromiseCopyWith(Promise value, $Res Function(Promise) _then) = _$PromiseCopyWithImpl;
@useResult
$Res call({
@JsonKey(includeToJson: false) String id, PromiseType type, String contractId, String borrowerId, int loanNo,@NullableCivilDateConverter() CivilDate? promisedOn,@NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise') Money? amount, PromiseReason? reasonCode, String? reasonText,@CivilDateConverter() CivilDate recordedOnDate, String? withdrawsId, String? note, String activityId, String recordedBy, String recordedByName, DateTime? recordedAt, DateTime clientRecordedAt, int schemaVersion
});




}
/// @nodoc
class _$PromiseCopyWithImpl<$Res>
    implements $PromiseCopyWith<$Res> {
  _$PromiseCopyWithImpl(this._self, this._then);

  final Promise _self;
  final $Res Function(Promise) _then;

/// Create a copy of Promise
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? type = null,Object? contractId = null,Object? borrowerId = null,Object? loanNo = null,Object? promisedOn = freezed,Object? amount = freezed,Object? reasonCode = freezed,Object? reasonText = freezed,Object? recordedOnDate = null,Object? withdrawsId = freezed,Object? note = freezed,Object? activityId = null,Object? recordedBy = null,Object? recordedByName = null,Object? recordedAt = freezed,Object? clientRecordedAt = null,Object? schemaVersion = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as PromiseType,contractId: null == contractId ? _self.contractId : contractId // ignore: cast_nullable_to_non_nullable
as String,borrowerId: null == borrowerId ? _self.borrowerId : borrowerId // ignore: cast_nullable_to_non_nullable
as String,loanNo: null == loanNo ? _self.loanNo : loanNo // ignore: cast_nullable_to_non_nullable
as int,promisedOn: freezed == promisedOn ? _self.promisedOn : promisedOn // ignore: cast_nullable_to_non_nullable
as CivilDate?,amount: freezed == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as Money?,reasonCode: freezed == reasonCode ? _self.reasonCode : reasonCode // ignore: cast_nullable_to_non_nullable
as PromiseReason?,reasonText: freezed == reasonText ? _self.reasonText : reasonText // ignore: cast_nullable_to_non_nullable
as String?,recordedOnDate: null == recordedOnDate ? _self.recordedOnDate : recordedOnDate // ignore: cast_nullable_to_non_nullable
as CivilDate,withdrawsId: freezed == withdrawsId ? _self.withdrawsId : withdrawsId // ignore: cast_nullable_to_non_nullable
as String?,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,activityId: null == activityId ? _self.activityId : activityId // ignore: cast_nullable_to_non_nullable
as String,recordedBy: null == recordedBy ? _self.recordedBy : recordedBy // ignore: cast_nullable_to_non_nullable
as String,recordedByName: null == recordedByName ? _self.recordedByName : recordedByName // ignore: cast_nullable_to_non_nullable
as String,recordedAt: freezed == recordedAt ? _self.recordedAt : recordedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,clientRecordedAt: null == clientRecordedAt ? _self.clientRecordedAt : clientRecordedAt // ignore: cast_nullable_to_non_nullable
as DateTime,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [Promise].
extension PromisePatterns on Promise {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Promise value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Promise() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Promise value)  $default,){
final _that = this;
switch (_that) {
case _Promise():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Promise value)?  $default,){
final _that = this;
switch (_that) {
case _Promise() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  PromiseType type,  String contractId,  String borrowerId,  int loanNo, @NullableCivilDateConverter()  CivilDate? promisedOn, @NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise')  Money? amount,  PromiseReason? reasonCode,  String? reasonText, @CivilDateConverter()  CivilDate recordedOnDate,  String? withdrawsId,  String? note,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  int schemaVersion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Promise() when $default != null:
return $default(_that.id,_that.type,_that.contractId,_that.borrowerId,_that.loanNo,_that.promisedOn,_that.amount,_that.reasonCode,_that.reasonText,_that.recordedOnDate,_that.withdrawsId,_that.note,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  PromiseType type,  String contractId,  String borrowerId,  int loanNo, @NullableCivilDateConverter()  CivilDate? promisedOn, @NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise')  Money? amount,  PromiseReason? reasonCode,  String? reasonText, @CivilDateConverter()  CivilDate recordedOnDate,  String? withdrawsId,  String? note,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  int schemaVersion)  $default,) {final _that = this;
switch (_that) {
case _Promise():
return $default(_that.id,_that.type,_that.contractId,_that.borrowerId,_that.loanNo,_that.promisedOn,_that.amount,_that.reasonCode,_that.reasonText,_that.recordedOnDate,_that.withdrawsId,_that.note,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(includeToJson: false)  String id,  PromiseType type,  String contractId,  String borrowerId,  int loanNo, @NullableCivilDateConverter()  CivilDate? promisedOn, @NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise')  Money? amount,  PromiseReason? reasonCode,  String? reasonText, @CivilDateConverter()  CivilDate recordedOnDate,  String? withdrawsId,  String? note,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  int schemaVersion)?  $default,) {final _that = this;
switch (_that) {
case _Promise() when $default != null:
return $default(_that.id,_that.type,_that.contractId,_that.borrowerId,_that.loanNo,_that.promisedOn,_that.amount,_that.reasonCode,_that.reasonText,_that.recordedOnDate,_that.withdrawsId,_that.note,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.schemaVersion);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(includeIfNull: false)
class _Promise extends Promise {
  const _Promise({@JsonKey(includeToJson: false) required this.id, required this.type, required this.contractId, required this.borrowerId, required this.loanNo, @NullableCivilDateConverter() this.promisedOn, @NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise') this.amount, this.reasonCode, this.reasonText, @CivilDateConverter() required this.recordedOnDate, this.withdrawsId, this.note, required this.activityId, required this.recordedBy, required this.recordedByName, this.recordedAt, required this.clientRecordedAt, this.schemaVersion = 1}): super._();
  factory _Promise.fromJson(Map<String, dynamic> json) => _$PromiseFromJson(json);

@override@JsonKey(includeToJson: false) final  String id;
@override final  PromiseType type;
@override final  String contractId;
@override final  String borrowerId;
@override final  int loanNo;
/// Promise only: the last day of the payment window (IST).
@override@NullableCivilDateConverter() final  CivilDate? promisedOn;
/// Promise only: > 0.
@override@NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise') final  Money? amount;
/// Promise only.
@override final  PromiseReason? reasonCode;
/// ≤ 200 characters. Required when [reasonCode] is
/// [PromiseReason.other].
@override final  String? reasonText;
/// IST date it was recorded (from `ist_clock`): the first day of the
/// "kept" payment window.
@override@CivilDateConverter() final  CivilDate recordedOnDate;
/// Withdrawal only: the promise it withdraws.
@override final  String? withdrawsId;
/// Withdrawal only, ≤ 200 characters.
@override final  String? note;
/// The `activity` entry written in the same batch.
@override final  String activityId;
@override final  String recordedBy;
@override final  String recordedByName;
/// Server timestamp; `null` while the write is pending (offline).
@override final  DateTime? recordedAt;
@override final  DateTime clientRecordedAt;
@override@JsonKey() final  int schemaVersion;

/// Create a copy of Promise
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$PromiseCopyWith<_Promise> get copyWith => __$PromiseCopyWithImpl<_Promise>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$PromiseToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _Promise&&(identical(other.id, id) || other.id == id)&&(identical(other.type, type) || other.type == type)&&(identical(other.contractId, contractId) || other.contractId == contractId)&&(identical(other.borrowerId, borrowerId) || other.borrowerId == borrowerId)&&(identical(other.loanNo, loanNo) || other.loanNo == loanNo)&&(identical(other.promisedOn, promisedOn) || other.promisedOn == promisedOn)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.reasonCode, reasonCode) || other.reasonCode == reasonCode)&&(identical(other.reasonText, reasonText) || other.reasonText == reasonText)&&(identical(other.recordedOnDate, recordedOnDate) || other.recordedOnDate == recordedOnDate)&&(identical(other.withdrawsId, withdrawsId) || other.withdrawsId == withdrawsId)&&(identical(other.note, note) || other.note == note)&&(identical(other.activityId, activityId) || other.activityId == activityId)&&(identical(other.recordedBy, recordedBy) || other.recordedBy == recordedBy)&&(identical(other.recordedByName, recordedByName) || other.recordedByName == recordedByName)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.clientRecordedAt, clientRecordedAt) || other.clientRecordedAt == clientRecordedAt)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,type,contractId,borrowerId,loanNo,promisedOn,amount,reasonCode,reasonText,recordedOnDate,withdrawsId,note,activityId,recordedBy,recordedByName,recordedAt,clientRecordedAt,schemaVersion);

@override
String toString() {
  return 'Promise(id: $id, type: $type, contractId: $contractId, borrowerId: $borrowerId, loanNo: $loanNo, promisedOn: $promisedOn, amount: $amount, reasonCode: $reasonCode, reasonText: $reasonText, recordedOnDate: $recordedOnDate, withdrawsId: $withdrawsId, note: $note, activityId: $activityId, recordedBy: $recordedBy, recordedByName: $recordedByName, recordedAt: $recordedAt, clientRecordedAt: $clientRecordedAt, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class _$PromiseCopyWith<$Res> implements $PromiseCopyWith<$Res> {
  factory _$PromiseCopyWith(_Promise value, $Res Function(_Promise) _then) = __$PromiseCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(includeToJson: false) String id, PromiseType type, String contractId, String borrowerId, int loanNo,@NullableCivilDateConverter() CivilDate? promisedOn,@NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise') Money? amount, PromiseReason? reasonCode, String? reasonText,@CivilDateConverter() CivilDate recordedOnDate, String? withdrawsId, String? note, String activityId, String recordedBy, String recordedByName, DateTime? recordedAt, DateTime clientRecordedAt, int schemaVersion
});




}
/// @nodoc
class __$PromiseCopyWithImpl<$Res>
    implements _$PromiseCopyWith<$Res> {
  __$PromiseCopyWithImpl(this._self, this._then);

  final _Promise _self;
  final $Res Function(_Promise) _then;

/// Create a copy of Promise
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? type = null,Object? contractId = null,Object? borrowerId = null,Object? loanNo = null,Object? promisedOn = freezed,Object? amount = freezed,Object? reasonCode = freezed,Object? reasonText = freezed,Object? recordedOnDate = null,Object? withdrawsId = freezed,Object? note = freezed,Object? activityId = null,Object? recordedBy = null,Object? recordedByName = null,Object? recordedAt = freezed,Object? clientRecordedAt = null,Object? schemaVersion = null,}) {
  return _then(_Promise(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as PromiseType,contractId: null == contractId ? _self.contractId : contractId // ignore: cast_nullable_to_non_nullable
as String,borrowerId: null == borrowerId ? _self.borrowerId : borrowerId // ignore: cast_nullable_to_non_nullable
as String,loanNo: null == loanNo ? _self.loanNo : loanNo // ignore: cast_nullable_to_non_nullable
as int,promisedOn: freezed == promisedOn ? _self.promisedOn : promisedOn // ignore: cast_nullable_to_non_nullable
as CivilDate?,amount: freezed == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as Money?,reasonCode: freezed == reasonCode ? _self.reasonCode : reasonCode // ignore: cast_nullable_to_non_nullable
as PromiseReason?,reasonText: freezed == reasonText ? _self.reasonText : reasonText // ignore: cast_nullable_to_non_nullable
as String?,recordedOnDate: null == recordedOnDate ? _self.recordedOnDate : recordedOnDate // ignore: cast_nullable_to_non_nullable
as CivilDate,withdrawsId: freezed == withdrawsId ? _self.withdrawsId : withdrawsId // ignore: cast_nullable_to_non_nullable
as String?,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,activityId: null == activityId ? _self.activityId : activityId // ignore: cast_nullable_to_non_nullable
as String,recordedBy: null == recordedBy ? _self.recordedBy : recordedBy // ignore: cast_nullable_to_non_nullable
as String,recordedByName: null == recordedByName ? _self.recordedByName : recordedByName // ignore: cast_nullable_to_non_nullable
as String,recordedAt: freezed == recordedAt ? _self.recordedAt : recordedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,clientRecordedAt: null == clientRecordedAt ? _self.clientRecordedAt : clientRecordedAt // ignore: cast_nullable_to_non_nullable
as DateTime,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
