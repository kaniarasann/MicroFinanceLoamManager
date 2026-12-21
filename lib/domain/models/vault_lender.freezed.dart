// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'vault_lender.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$LenderRate {

@CivilDateConverter() CivilDate get from; int get rateBps;
/// Create a copy of LenderRate
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$LenderRateCopyWith<LenderRate> get copyWith => _$LenderRateCopyWithImpl<LenderRate>(this as LenderRate, _$identity);

  /// Serializes this LenderRate to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is LenderRate&&(identical(other.from, from) || other.from == from)&&(identical(other.rateBps, rateBps) || other.rateBps == rateBps));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,from,rateBps);

@override
String toString() {
  return 'LenderRate(from: $from, rateBps: $rateBps)';
}


}

/// @nodoc
abstract mixin class $LenderRateCopyWith<$Res>  {
  factory $LenderRateCopyWith(LenderRate value, $Res Function(LenderRate) _then) = _$LenderRateCopyWithImpl;
@useResult
$Res call({
@CivilDateConverter() CivilDate from, int rateBps
});




}
/// @nodoc
class _$LenderRateCopyWithImpl<$Res>
    implements $LenderRateCopyWith<$Res> {
  _$LenderRateCopyWithImpl(this._self, this._then);

  final LenderRate _self;
  final $Res Function(LenderRate) _then;

/// Create a copy of LenderRate
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? from = null,Object? rateBps = null,}) {
  return _then(_self.copyWith(
from: null == from ? _self.from : from // ignore: cast_nullable_to_non_nullable
as CivilDate,rateBps: null == rateBps ? _self.rateBps : rateBps // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [LenderRate].
extension LenderRatePatterns on LenderRate {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _LenderRate value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _LenderRate() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _LenderRate value)  $default,){
final _that = this;
switch (_that) {
case _LenderRate():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _LenderRate value)?  $default,){
final _that = this;
switch (_that) {
case _LenderRate() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@CivilDateConverter()  CivilDate from,  int rateBps)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _LenderRate() when $default != null:
return $default(_that.from,_that.rateBps);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@CivilDateConverter()  CivilDate from,  int rateBps)  $default,) {final _that = this;
switch (_that) {
case _LenderRate():
return $default(_that.from,_that.rateBps);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@CivilDateConverter()  CivilDate from,  int rateBps)?  $default,) {final _that = this;
switch (_that) {
case _LenderRate() when $default != null:
return $default(_that.from,_that.rateBps);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _LenderRate implements LenderRate {
  const _LenderRate({@CivilDateConverter() required this.from, required this.rateBps});
  factory _LenderRate.fromJson(Map<String, dynamic> json) => _$LenderRateFromJson(json);

@override@CivilDateConverter() final  CivilDate from;
@override final  int rateBps;

/// Create a copy of LenderRate
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$LenderRateCopyWith<_LenderRate> get copyWith => __$LenderRateCopyWithImpl<_LenderRate>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$LenderRateToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _LenderRate&&(identical(other.from, from) || other.from == from)&&(identical(other.rateBps, rateBps) || other.rateBps == rateBps));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,from,rateBps);

@override
String toString() {
  return 'LenderRate(from: $from, rateBps: $rateBps)';
}


}

/// @nodoc
abstract mixin class _$LenderRateCopyWith<$Res> implements $LenderRateCopyWith<$Res> {
  factory _$LenderRateCopyWith(_LenderRate value, $Res Function(_LenderRate) _then) = __$LenderRateCopyWithImpl;
@override @useResult
$Res call({
@CivilDateConverter() CivilDate from, int rateBps
});




}
/// @nodoc
class __$LenderRateCopyWithImpl<$Res>
    implements _$LenderRateCopyWith<$Res> {
  __$LenderRateCopyWithImpl(this._self, this._then);

  final _LenderRate _self;
  final $Res Function(_LenderRate) _then;

/// Create a copy of LenderRate
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? from = null,Object? rateBps = null,}) {
  return _then(_LenderRate(
from: null == from ? _self.from : from // ignore: cast_nullable_to_non_nullable
as CivilDate,rateBps: null == rateBps ? _self.rateBps : rateBps // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}


/// @nodoc
mixin _$VaultLender {

@JsonKey(includeToJson: false) String get id;/// 1–60 characters.
 String get name; String get nameLower;/// `+91` E.164.
 String? get phoneE164; LenderInterestType get interestType;/// 1–31, clamped to the month length.
 int get dueDay;/// 1–60 steps, oldest first.
 List<LenderRate> get rates;/// Outstanding principal as at the Vault start (no cash effect).
@MoneyPaiseConverter()@JsonKey(name: 'openingPrincipalPaise') Money get openingPrincipal;/// Flat lenders: the original amount behind [openingPrincipal]
/// (≥ it).
@MoneyPaiseConverter()@JsonKey(name: 'openingOriginalPaise') Money get openingOriginal; String get activityId; String get recordedBy; String get recordedByName;/// Server timestamp; `null` while the write is pending (offline).
 DateTime? get recordedAt; DateTime get clientRecordedAt; String get deviceId; DateTime? get updatedAt; String? get updatedBy; int get schemaVersion;
/// Create a copy of VaultLender
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VaultLenderCopyWith<VaultLender> get copyWith => _$VaultLenderCopyWithImpl<VaultLender>(this as VaultLender, _$identity);

  /// Serializes this VaultLender to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VaultLender&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.nameLower, nameLower) || other.nameLower == nameLower)&&(identical(other.phoneE164, phoneE164) || other.phoneE164 == phoneE164)&&(identical(other.interestType, interestType) || other.interestType == interestType)&&(identical(other.dueDay, dueDay) || other.dueDay == dueDay)&&const DeepCollectionEquality().equals(other.rates, rates)&&(identical(other.openingPrincipal, openingPrincipal) || other.openingPrincipal == openingPrincipal)&&(identical(other.openingOriginal, openingOriginal) || other.openingOriginal == openingOriginal)&&(identical(other.activityId, activityId) || other.activityId == activityId)&&(identical(other.recordedBy, recordedBy) || other.recordedBy == recordedBy)&&(identical(other.recordedByName, recordedByName) || other.recordedByName == recordedByName)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.clientRecordedAt, clientRecordedAt) || other.clientRecordedAt == clientRecordedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.updatedBy, updatedBy) || other.updatedBy == updatedBy)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,name,nameLower,phoneE164,interestType,dueDay,const DeepCollectionEquality().hash(rates),openingPrincipal,openingOriginal,activityId,recordedBy,recordedByName,recordedAt,clientRecordedAt,deviceId,updatedAt,updatedBy,schemaVersion);

@override
String toString() {
  return 'VaultLender(id: $id, name: $name, nameLower: $nameLower, phoneE164: $phoneE164, interestType: $interestType, dueDay: $dueDay, rates: $rates, openingPrincipal: $openingPrincipal, openingOriginal: $openingOriginal, activityId: $activityId, recordedBy: $recordedBy, recordedByName: $recordedByName, recordedAt: $recordedAt, clientRecordedAt: $clientRecordedAt, deviceId: $deviceId, updatedAt: $updatedAt, updatedBy: $updatedBy, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class $VaultLenderCopyWith<$Res>  {
  factory $VaultLenderCopyWith(VaultLender value, $Res Function(VaultLender) _then) = _$VaultLenderCopyWithImpl;
@useResult
$Res call({
@JsonKey(includeToJson: false) String id, String name, String nameLower, String? phoneE164, LenderInterestType interestType, int dueDay, List<LenderRate> rates,@MoneyPaiseConverter()@JsonKey(name: 'openingPrincipalPaise') Money openingPrincipal,@MoneyPaiseConverter()@JsonKey(name: 'openingOriginalPaise') Money openingOriginal, String activityId, String recordedBy, String recordedByName, DateTime? recordedAt, DateTime clientRecordedAt, String deviceId, DateTime? updatedAt, String? updatedBy, int schemaVersion
});




}
/// @nodoc
class _$VaultLenderCopyWithImpl<$Res>
    implements $VaultLenderCopyWith<$Res> {
  _$VaultLenderCopyWithImpl(this._self, this._then);

  final VaultLender _self;
  final $Res Function(VaultLender) _then;

/// Create a copy of VaultLender
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? name = null,Object? nameLower = null,Object? phoneE164 = freezed,Object? interestType = null,Object? dueDay = null,Object? rates = null,Object? openingPrincipal = null,Object? openingOriginal = null,Object? activityId = null,Object? recordedBy = null,Object? recordedByName = null,Object? recordedAt = freezed,Object? clientRecordedAt = null,Object? deviceId = null,Object? updatedAt = freezed,Object? updatedBy = freezed,Object? schemaVersion = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,nameLower: null == nameLower ? _self.nameLower : nameLower // ignore: cast_nullable_to_non_nullable
as String,phoneE164: freezed == phoneE164 ? _self.phoneE164 : phoneE164 // ignore: cast_nullable_to_non_nullable
as String?,interestType: null == interestType ? _self.interestType : interestType // ignore: cast_nullable_to_non_nullable
as LenderInterestType,dueDay: null == dueDay ? _self.dueDay : dueDay // ignore: cast_nullable_to_non_nullable
as int,rates: null == rates ? _self.rates : rates // ignore: cast_nullable_to_non_nullable
as List<LenderRate>,openingPrincipal: null == openingPrincipal ? _self.openingPrincipal : openingPrincipal // ignore: cast_nullable_to_non_nullable
as Money,openingOriginal: null == openingOriginal ? _self.openingOriginal : openingOriginal // ignore: cast_nullable_to_non_nullable
as Money,activityId: null == activityId ? _self.activityId : activityId // ignore: cast_nullable_to_non_nullable
as String,recordedBy: null == recordedBy ? _self.recordedBy : recordedBy // ignore: cast_nullable_to_non_nullable
as String,recordedByName: null == recordedByName ? _self.recordedByName : recordedByName // ignore: cast_nullable_to_non_nullable
as String,recordedAt: freezed == recordedAt ? _self.recordedAt : recordedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,clientRecordedAt: null == clientRecordedAt ? _self.clientRecordedAt : clientRecordedAt // ignore: cast_nullable_to_non_nullable
as DateTime,deviceId: null == deviceId ? _self.deviceId : deviceId // ignore: cast_nullable_to_non_nullable
as String,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,updatedBy: freezed == updatedBy ? _self.updatedBy : updatedBy // ignore: cast_nullable_to_non_nullable
as String?,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [VaultLender].
extension VaultLenderPatterns on VaultLender {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _VaultLender value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _VaultLender() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _VaultLender value)  $default,){
final _that = this;
switch (_that) {
case _VaultLender():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _VaultLender value)?  $default,){
final _that = this;
switch (_that) {
case _VaultLender() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  String name,  String nameLower,  String? phoneE164,  LenderInterestType interestType,  int dueDay,  List<LenderRate> rates, @MoneyPaiseConverter()@JsonKey(name: 'openingPrincipalPaise')  Money openingPrincipal, @MoneyPaiseConverter()@JsonKey(name: 'openingOriginalPaise')  Money openingOriginal,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  DateTime? updatedAt,  String? updatedBy,  int schemaVersion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _VaultLender() when $default != null:
return $default(_that.id,_that.name,_that.nameLower,_that.phoneE164,_that.interestType,_that.dueDay,_that.rates,_that.openingPrincipal,_that.openingOriginal,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.updatedAt,_that.updatedBy,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  String name,  String nameLower,  String? phoneE164,  LenderInterestType interestType,  int dueDay,  List<LenderRate> rates, @MoneyPaiseConverter()@JsonKey(name: 'openingPrincipalPaise')  Money openingPrincipal, @MoneyPaiseConverter()@JsonKey(name: 'openingOriginalPaise')  Money openingOriginal,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  DateTime? updatedAt,  String? updatedBy,  int schemaVersion)  $default,) {final _that = this;
switch (_that) {
case _VaultLender():
return $default(_that.id,_that.name,_that.nameLower,_that.phoneE164,_that.interestType,_that.dueDay,_that.rates,_that.openingPrincipal,_that.openingOriginal,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.updatedAt,_that.updatedBy,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(includeToJson: false)  String id,  String name,  String nameLower,  String? phoneE164,  LenderInterestType interestType,  int dueDay,  List<LenderRate> rates, @MoneyPaiseConverter()@JsonKey(name: 'openingPrincipalPaise')  Money openingPrincipal, @MoneyPaiseConverter()@JsonKey(name: 'openingOriginalPaise')  Money openingOriginal,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  DateTime? updatedAt,  String? updatedBy,  int schemaVersion)?  $default,) {final _that = this;
switch (_that) {
case _VaultLender() when $default != null:
return $default(_that.id,_that.name,_that.nameLower,_that.phoneE164,_that.interestType,_that.dueDay,_that.rates,_that.openingPrincipal,_that.openingOriginal,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.updatedAt,_that.updatedBy,_that.schemaVersion);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(includeIfNull: false)
class _VaultLender implements VaultLender {
  const _VaultLender({@JsonKey(includeToJson: false) required this.id, required this.name, required this.nameLower, this.phoneE164, required this.interestType, required this.dueDay, required final  List<LenderRate> rates, @MoneyPaiseConverter()@JsonKey(name: 'openingPrincipalPaise') this.openingPrincipal = Money.zero, @MoneyPaiseConverter()@JsonKey(name: 'openingOriginalPaise') this.openingOriginal = Money.zero, required this.activityId, required this.recordedBy, required this.recordedByName, this.recordedAt, required this.clientRecordedAt, required this.deviceId, this.updatedAt, this.updatedBy, this.schemaVersion = 1}): _rates = rates;
  factory _VaultLender.fromJson(Map<String, dynamic> json) => _$VaultLenderFromJson(json);

@override@JsonKey(includeToJson: false) final  String id;
/// 1–60 characters.
@override final  String name;
@override final  String nameLower;
/// `+91` E.164.
@override final  String? phoneE164;
@override final  LenderInterestType interestType;
/// 1–31, clamped to the month length.
@override final  int dueDay;
/// 1–60 steps, oldest first.
 final  List<LenderRate> _rates;
/// 1–60 steps, oldest first.
@override List<LenderRate> get rates {
  if (_rates is EqualUnmodifiableListView) return _rates;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_rates);
}

/// Outstanding principal as at the Vault start (no cash effect).
@override@MoneyPaiseConverter()@JsonKey(name: 'openingPrincipalPaise') final  Money openingPrincipal;
/// Flat lenders: the original amount behind [openingPrincipal]
/// (≥ it).
@override@MoneyPaiseConverter()@JsonKey(name: 'openingOriginalPaise') final  Money openingOriginal;
@override final  String activityId;
@override final  String recordedBy;
@override final  String recordedByName;
/// Server timestamp; `null` while the write is pending (offline).
@override final  DateTime? recordedAt;
@override final  DateTime clientRecordedAt;
@override final  String deviceId;
@override final  DateTime? updatedAt;
@override final  String? updatedBy;
@override@JsonKey() final  int schemaVersion;

/// Create a copy of VaultLender
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$VaultLenderCopyWith<_VaultLender> get copyWith => __$VaultLenderCopyWithImpl<_VaultLender>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$VaultLenderToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _VaultLender&&(identical(other.id, id) || other.id == id)&&(identical(other.name, name) || other.name == name)&&(identical(other.nameLower, nameLower) || other.nameLower == nameLower)&&(identical(other.phoneE164, phoneE164) || other.phoneE164 == phoneE164)&&(identical(other.interestType, interestType) || other.interestType == interestType)&&(identical(other.dueDay, dueDay) || other.dueDay == dueDay)&&const DeepCollectionEquality().equals(other._rates, _rates)&&(identical(other.openingPrincipal, openingPrincipal) || other.openingPrincipal == openingPrincipal)&&(identical(other.openingOriginal, openingOriginal) || other.openingOriginal == openingOriginal)&&(identical(other.activityId, activityId) || other.activityId == activityId)&&(identical(other.recordedBy, recordedBy) || other.recordedBy == recordedBy)&&(identical(other.recordedByName, recordedByName) || other.recordedByName == recordedByName)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.clientRecordedAt, clientRecordedAt) || other.clientRecordedAt == clientRecordedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.updatedBy, updatedBy) || other.updatedBy == updatedBy)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,name,nameLower,phoneE164,interestType,dueDay,const DeepCollectionEquality().hash(_rates),openingPrincipal,openingOriginal,activityId,recordedBy,recordedByName,recordedAt,clientRecordedAt,deviceId,updatedAt,updatedBy,schemaVersion);

@override
String toString() {
  return 'VaultLender(id: $id, name: $name, nameLower: $nameLower, phoneE164: $phoneE164, interestType: $interestType, dueDay: $dueDay, rates: $rates, openingPrincipal: $openingPrincipal, openingOriginal: $openingOriginal, activityId: $activityId, recordedBy: $recordedBy, recordedByName: $recordedByName, recordedAt: $recordedAt, clientRecordedAt: $clientRecordedAt, deviceId: $deviceId, updatedAt: $updatedAt, updatedBy: $updatedBy, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class _$VaultLenderCopyWith<$Res> implements $VaultLenderCopyWith<$Res> {
  factory _$VaultLenderCopyWith(_VaultLender value, $Res Function(_VaultLender) _then) = __$VaultLenderCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(includeToJson: false) String id, String name, String nameLower, String? phoneE164, LenderInterestType interestType, int dueDay, List<LenderRate> rates,@MoneyPaiseConverter()@JsonKey(name: 'openingPrincipalPaise') Money openingPrincipal,@MoneyPaiseConverter()@JsonKey(name: 'openingOriginalPaise') Money openingOriginal, String activityId, String recordedBy, String recordedByName, DateTime? recordedAt, DateTime clientRecordedAt, String deviceId, DateTime? updatedAt, String? updatedBy, int schemaVersion
});




}
/// @nodoc
class __$VaultLenderCopyWithImpl<$Res>
    implements _$VaultLenderCopyWith<$Res> {
  __$VaultLenderCopyWithImpl(this._self, this._then);

  final _VaultLender _self;
  final $Res Function(_VaultLender) _then;

/// Create a copy of VaultLender
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? name = null,Object? nameLower = null,Object? phoneE164 = freezed,Object? interestType = null,Object? dueDay = null,Object? rates = null,Object? openingPrincipal = null,Object? openingOriginal = null,Object? activityId = null,Object? recordedBy = null,Object? recordedByName = null,Object? recordedAt = freezed,Object? clientRecordedAt = null,Object? deviceId = null,Object? updatedAt = freezed,Object? updatedBy = freezed,Object? schemaVersion = null,}) {
  return _then(_VaultLender(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,nameLower: null == nameLower ? _self.nameLower : nameLower // ignore: cast_nullable_to_non_nullable
as String,phoneE164: freezed == phoneE164 ? _self.phoneE164 : phoneE164 // ignore: cast_nullable_to_non_nullable
as String?,interestType: null == interestType ? _self.interestType : interestType // ignore: cast_nullable_to_non_nullable
as LenderInterestType,dueDay: null == dueDay ? _self.dueDay : dueDay // ignore: cast_nullable_to_non_nullable
as int,rates: null == rates ? _self._rates : rates // ignore: cast_nullable_to_non_nullable
as List<LenderRate>,openingPrincipal: null == openingPrincipal ? _self.openingPrincipal : openingPrincipal // ignore: cast_nullable_to_non_nullable
as Money,openingOriginal: null == openingOriginal ? _self.openingOriginal : openingOriginal // ignore: cast_nullable_to_non_nullable
as Money,activityId: null == activityId ? _self.activityId : activityId // ignore: cast_nullable_to_non_nullable
as String,recordedBy: null == recordedBy ? _self.recordedBy : recordedBy // ignore: cast_nullable_to_non_nullable
as String,recordedByName: null == recordedByName ? _self.recordedByName : recordedByName // ignore: cast_nullable_to_non_nullable
as String,recordedAt: freezed == recordedAt ? _self.recordedAt : recordedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,clientRecordedAt: null == clientRecordedAt ? _self.clientRecordedAt : clientRecordedAt // ignore: cast_nullable_to_non_nullable
as DateTime,deviceId: null == deviceId ? _self.deviceId : deviceId // ignore: cast_nullable_to_non_nullable
as String,updatedAt: freezed == updatedAt ? _self.updatedAt : updatedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,updatedBy: freezed == updatedBy ? _self.updatedBy : updatedBy // ignore: cast_nullable_to_non_nullable
as String?,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
