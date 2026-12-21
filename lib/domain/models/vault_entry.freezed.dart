// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'vault_entry.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$VaultEntry {

@JsonKey(includeToJson: false) String get id; VaultEntryType get type;/// > 0.
@MoneyPaiseConverter()@JsonKey(name: 'amountPaise') Money get amount;/// IST civil date (≥ the Vault start).
@CivilDateConverter() CivilDate get on;/// The account the money moves in; a transfer's source.
 String get accountId;/// Transfer only: the destination account.
 String? get toAccountId;/// Required for the three lender types.
 String? get lenderId;/// Required for an expense: a preset id or a `vaultCategories` id.
 String? get categoryId;/// ≤ 200 characters.
 String? get note;/// Reversal only: the entry it cancels.
 String? get reversesEntryId;/// Reversal only, 1–200 characters.
 String? get reason;/// The `activity` entry written in the same batch.
 String get activityId; String get recordedBy; String get recordedByName;/// Server timestamp; `null` while the write is pending (offline).
 DateTime? get recordedAt; DateTime get clientRecordedAt; String get deviceId; int get schemaVersion;
/// Create a copy of VaultEntry
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VaultEntryCopyWith<VaultEntry> get copyWith => _$VaultEntryCopyWithImpl<VaultEntry>(this as VaultEntry, _$identity);

  /// Serializes this VaultEntry to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VaultEntry&&(identical(other.id, id) || other.id == id)&&(identical(other.type, type) || other.type == type)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.on, on) || other.on == on)&&(identical(other.accountId, accountId) || other.accountId == accountId)&&(identical(other.toAccountId, toAccountId) || other.toAccountId == toAccountId)&&(identical(other.lenderId, lenderId) || other.lenderId == lenderId)&&(identical(other.categoryId, categoryId) || other.categoryId == categoryId)&&(identical(other.note, note) || other.note == note)&&(identical(other.reversesEntryId, reversesEntryId) || other.reversesEntryId == reversesEntryId)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.activityId, activityId) || other.activityId == activityId)&&(identical(other.recordedBy, recordedBy) || other.recordedBy == recordedBy)&&(identical(other.recordedByName, recordedByName) || other.recordedByName == recordedByName)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.clientRecordedAt, clientRecordedAt) || other.clientRecordedAt == clientRecordedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,type,amount,on,accountId,toAccountId,lenderId,categoryId,note,reversesEntryId,reason,activityId,recordedBy,recordedByName,recordedAt,clientRecordedAt,deviceId,schemaVersion);

@override
String toString() {
  return 'VaultEntry(id: $id, type: $type, amount: $amount, on: $on, accountId: $accountId, toAccountId: $toAccountId, lenderId: $lenderId, categoryId: $categoryId, note: $note, reversesEntryId: $reversesEntryId, reason: $reason, activityId: $activityId, recordedBy: $recordedBy, recordedByName: $recordedByName, recordedAt: $recordedAt, clientRecordedAt: $clientRecordedAt, deviceId: $deviceId, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class $VaultEntryCopyWith<$Res>  {
  factory $VaultEntryCopyWith(VaultEntry value, $Res Function(VaultEntry) _then) = _$VaultEntryCopyWithImpl;
@useResult
$Res call({
@JsonKey(includeToJson: false) String id, VaultEntryType type,@MoneyPaiseConverter()@JsonKey(name: 'amountPaise') Money amount,@CivilDateConverter() CivilDate on, String accountId, String? toAccountId, String? lenderId, String? categoryId, String? note, String? reversesEntryId, String? reason, String activityId, String recordedBy, String recordedByName, DateTime? recordedAt, DateTime clientRecordedAt, String deviceId, int schemaVersion
});




}
/// @nodoc
class _$VaultEntryCopyWithImpl<$Res>
    implements $VaultEntryCopyWith<$Res> {
  _$VaultEntryCopyWithImpl(this._self, this._then);

  final VaultEntry _self;
  final $Res Function(VaultEntry) _then;

/// Create a copy of VaultEntry
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? type = null,Object? amount = null,Object? on = null,Object? accountId = null,Object? toAccountId = freezed,Object? lenderId = freezed,Object? categoryId = freezed,Object? note = freezed,Object? reversesEntryId = freezed,Object? reason = freezed,Object? activityId = null,Object? recordedBy = null,Object? recordedByName = null,Object? recordedAt = freezed,Object? clientRecordedAt = null,Object? deviceId = null,Object? schemaVersion = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as VaultEntryType,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as Money,on: null == on ? _self.on : on // ignore: cast_nullable_to_non_nullable
as CivilDate,accountId: null == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String,toAccountId: freezed == toAccountId ? _self.toAccountId : toAccountId // ignore: cast_nullable_to_non_nullable
as String?,lenderId: freezed == lenderId ? _self.lenderId : lenderId // ignore: cast_nullable_to_non_nullable
as String?,categoryId: freezed == categoryId ? _self.categoryId : categoryId // ignore: cast_nullable_to_non_nullable
as String?,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,reversesEntryId: freezed == reversesEntryId ? _self.reversesEntryId : reversesEntryId // ignore: cast_nullable_to_non_nullable
as String?,reason: freezed == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String?,activityId: null == activityId ? _self.activityId : activityId // ignore: cast_nullable_to_non_nullable
as String,recordedBy: null == recordedBy ? _self.recordedBy : recordedBy // ignore: cast_nullable_to_non_nullable
as String,recordedByName: null == recordedByName ? _self.recordedByName : recordedByName // ignore: cast_nullable_to_non_nullable
as String,recordedAt: freezed == recordedAt ? _self.recordedAt : recordedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,clientRecordedAt: null == clientRecordedAt ? _self.clientRecordedAt : clientRecordedAt // ignore: cast_nullable_to_non_nullable
as DateTime,deviceId: null == deviceId ? _self.deviceId : deviceId // ignore: cast_nullable_to_non_nullable
as String,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [VaultEntry].
extension VaultEntryPatterns on VaultEntry {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _VaultEntry value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _VaultEntry() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _VaultEntry value)  $default,){
final _that = this;
switch (_that) {
case _VaultEntry():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _VaultEntry value)?  $default,){
final _that = this;
switch (_that) {
case _VaultEntry() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  VaultEntryType type, @MoneyPaiseConverter()@JsonKey(name: 'amountPaise')  Money amount, @CivilDateConverter()  CivilDate on,  String accountId,  String? toAccountId,  String? lenderId,  String? categoryId,  String? note,  String? reversesEntryId,  String? reason,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  int schemaVersion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _VaultEntry() when $default != null:
return $default(_that.id,_that.type,_that.amount,_that.on,_that.accountId,_that.toAccountId,_that.lenderId,_that.categoryId,_that.note,_that.reversesEntryId,_that.reason,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  VaultEntryType type, @MoneyPaiseConverter()@JsonKey(name: 'amountPaise')  Money amount, @CivilDateConverter()  CivilDate on,  String accountId,  String? toAccountId,  String? lenderId,  String? categoryId,  String? note,  String? reversesEntryId,  String? reason,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  int schemaVersion)  $default,) {final _that = this;
switch (_that) {
case _VaultEntry():
return $default(_that.id,_that.type,_that.amount,_that.on,_that.accountId,_that.toAccountId,_that.lenderId,_that.categoryId,_that.note,_that.reversesEntryId,_that.reason,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(includeToJson: false)  String id,  VaultEntryType type, @MoneyPaiseConverter()@JsonKey(name: 'amountPaise')  Money amount, @CivilDateConverter()  CivilDate on,  String accountId,  String? toAccountId,  String? lenderId,  String? categoryId,  String? note,  String? reversesEntryId,  String? reason,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  int schemaVersion)?  $default,) {final _that = this;
switch (_that) {
case _VaultEntry() when $default != null:
return $default(_that.id,_that.type,_that.amount,_that.on,_that.accountId,_that.toAccountId,_that.lenderId,_that.categoryId,_that.note,_that.reversesEntryId,_that.reason,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.schemaVersion);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(includeIfNull: false)
class _VaultEntry extends VaultEntry {
  const _VaultEntry({@JsonKey(includeToJson: false) required this.id, required this.type, @MoneyPaiseConverter()@JsonKey(name: 'amountPaise') required this.amount, @CivilDateConverter() required this.on, required this.accountId, this.toAccountId, this.lenderId, this.categoryId, this.note, this.reversesEntryId, this.reason, required this.activityId, required this.recordedBy, required this.recordedByName, this.recordedAt, required this.clientRecordedAt, required this.deviceId, this.schemaVersion = 1}): super._();
  factory _VaultEntry.fromJson(Map<String, dynamic> json) => _$VaultEntryFromJson(json);

@override@JsonKey(includeToJson: false) final  String id;
@override final  VaultEntryType type;
/// > 0.
@override@MoneyPaiseConverter()@JsonKey(name: 'amountPaise') final  Money amount;
/// IST civil date (≥ the Vault start).
@override@CivilDateConverter() final  CivilDate on;
/// The account the money moves in; a transfer's source.
@override final  String accountId;
/// Transfer only: the destination account.
@override final  String? toAccountId;
/// Required for the three lender types.
@override final  String? lenderId;
/// Required for an expense: a preset id or a `vaultCategories` id.
@override final  String? categoryId;
/// ≤ 200 characters.
@override final  String? note;
/// Reversal only: the entry it cancels.
@override final  String? reversesEntryId;
/// Reversal only, 1–200 characters.
@override final  String? reason;
/// The `activity` entry written in the same batch.
@override final  String activityId;
@override final  String recordedBy;
@override final  String recordedByName;
/// Server timestamp; `null` while the write is pending (offline).
@override final  DateTime? recordedAt;
@override final  DateTime clientRecordedAt;
@override final  String deviceId;
@override@JsonKey() final  int schemaVersion;

/// Create a copy of VaultEntry
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$VaultEntryCopyWith<_VaultEntry> get copyWith => __$VaultEntryCopyWithImpl<_VaultEntry>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$VaultEntryToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _VaultEntry&&(identical(other.id, id) || other.id == id)&&(identical(other.type, type) || other.type == type)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.on, on) || other.on == on)&&(identical(other.accountId, accountId) || other.accountId == accountId)&&(identical(other.toAccountId, toAccountId) || other.toAccountId == toAccountId)&&(identical(other.lenderId, lenderId) || other.lenderId == lenderId)&&(identical(other.categoryId, categoryId) || other.categoryId == categoryId)&&(identical(other.note, note) || other.note == note)&&(identical(other.reversesEntryId, reversesEntryId) || other.reversesEntryId == reversesEntryId)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.activityId, activityId) || other.activityId == activityId)&&(identical(other.recordedBy, recordedBy) || other.recordedBy == recordedBy)&&(identical(other.recordedByName, recordedByName) || other.recordedByName == recordedByName)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.clientRecordedAt, clientRecordedAt) || other.clientRecordedAt == clientRecordedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,type,amount,on,accountId,toAccountId,lenderId,categoryId,note,reversesEntryId,reason,activityId,recordedBy,recordedByName,recordedAt,clientRecordedAt,deviceId,schemaVersion);

@override
String toString() {
  return 'VaultEntry(id: $id, type: $type, amount: $amount, on: $on, accountId: $accountId, toAccountId: $toAccountId, lenderId: $lenderId, categoryId: $categoryId, note: $note, reversesEntryId: $reversesEntryId, reason: $reason, activityId: $activityId, recordedBy: $recordedBy, recordedByName: $recordedByName, recordedAt: $recordedAt, clientRecordedAt: $clientRecordedAt, deviceId: $deviceId, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class _$VaultEntryCopyWith<$Res> implements $VaultEntryCopyWith<$Res> {
  factory _$VaultEntryCopyWith(_VaultEntry value, $Res Function(_VaultEntry) _then) = __$VaultEntryCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(includeToJson: false) String id, VaultEntryType type,@MoneyPaiseConverter()@JsonKey(name: 'amountPaise') Money amount,@CivilDateConverter() CivilDate on, String accountId, String? toAccountId, String? lenderId, String? categoryId, String? note, String? reversesEntryId, String? reason, String activityId, String recordedBy, String recordedByName, DateTime? recordedAt, DateTime clientRecordedAt, String deviceId, int schemaVersion
});




}
/// @nodoc
class __$VaultEntryCopyWithImpl<$Res>
    implements _$VaultEntryCopyWith<$Res> {
  __$VaultEntryCopyWithImpl(this._self, this._then);

  final _VaultEntry _self;
  final $Res Function(_VaultEntry) _then;

/// Create a copy of VaultEntry
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? type = null,Object? amount = null,Object? on = null,Object? accountId = null,Object? toAccountId = freezed,Object? lenderId = freezed,Object? categoryId = freezed,Object? note = freezed,Object? reversesEntryId = freezed,Object? reason = freezed,Object? activityId = null,Object? recordedBy = null,Object? recordedByName = null,Object? recordedAt = freezed,Object? clientRecordedAt = null,Object? deviceId = null,Object? schemaVersion = null,}) {
  return _then(_VaultEntry(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as VaultEntryType,amount: null == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as Money,on: null == on ? _self.on : on // ignore: cast_nullable_to_non_nullable
as CivilDate,accountId: null == accountId ? _self.accountId : accountId // ignore: cast_nullable_to_non_nullable
as String,toAccountId: freezed == toAccountId ? _self.toAccountId : toAccountId // ignore: cast_nullable_to_non_nullable
as String?,lenderId: freezed == lenderId ? _self.lenderId : lenderId // ignore: cast_nullable_to_non_nullable
as String?,categoryId: freezed == categoryId ? _self.categoryId : categoryId // ignore: cast_nullable_to_non_nullable
as String?,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
as String?,reversesEntryId: freezed == reversesEntryId ? _self.reversesEntryId : reversesEntryId // ignore: cast_nullable_to_non_nullable
as String?,reason: freezed == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String?,activityId: null == activityId ? _self.activityId : activityId // ignore: cast_nullable_to_non_nullable
as String,recordedBy: null == recordedBy ? _self.recordedBy : recordedBy // ignore: cast_nullable_to_non_nullable
as String,recordedByName: null == recordedByName ? _self.recordedByName : recordedByName // ignore: cast_nullable_to_non_nullable
as String,recordedAt: freezed == recordedAt ? _self.recordedAt : recordedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,clientRecordedAt: null == clientRecordedAt ? _self.clientRecordedAt : clientRecordedAt // ignore: cast_nullable_to_non_nullable
as DateTime,deviceId: null == deviceId ? _self.deviceId : deviceId // ignore: cast_nullable_to_non_nullable
as String,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
