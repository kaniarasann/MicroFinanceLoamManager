// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'vault_account.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$VaultAccount {

@JsonKey(includeToJson: false) String get id; VaultAccountKind get kind;/// 1–40 characters, unique within the company ignoring case.
 String get name; String get nameLower;/// Optional last 4 digits of the bank account number.
 String? get last4;/// Banks only: hidden from pickers, never deleted.
 bool get archived; String get activityId; String get recordedBy; String get recordedByName;/// Server timestamp; `null` while the write is pending (offline).
 DateTime? get recordedAt; DateTime get clientRecordedAt; String get deviceId; DateTime? get updatedAt; String? get updatedBy; int get schemaVersion;
/// Create a copy of VaultAccount
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$VaultAccountCopyWith<VaultAccount> get copyWith => _$VaultAccountCopyWithImpl<VaultAccount>(this as VaultAccount, _$identity);

  /// Serializes this VaultAccount to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is VaultAccount&&(identical(other.id, id) || other.id == id)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.name, name) || other.name == name)&&(identical(other.nameLower, nameLower) || other.nameLower == nameLower)&&(identical(other.last4, last4) || other.last4 == last4)&&(identical(other.archived, archived) || other.archived == archived)&&(identical(other.activityId, activityId) || other.activityId == activityId)&&(identical(other.recordedBy, recordedBy) || other.recordedBy == recordedBy)&&(identical(other.recordedByName, recordedByName) || other.recordedByName == recordedByName)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.clientRecordedAt, clientRecordedAt) || other.clientRecordedAt == clientRecordedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.updatedBy, updatedBy) || other.updatedBy == updatedBy)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,kind,name,nameLower,last4,archived,activityId,recordedBy,recordedByName,recordedAt,clientRecordedAt,deviceId,updatedAt,updatedBy,schemaVersion);

@override
String toString() {
  return 'VaultAccount(id: $id, kind: $kind, name: $name, nameLower: $nameLower, last4: $last4, archived: $archived, activityId: $activityId, recordedBy: $recordedBy, recordedByName: $recordedByName, recordedAt: $recordedAt, clientRecordedAt: $clientRecordedAt, deviceId: $deviceId, updatedAt: $updatedAt, updatedBy: $updatedBy, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class $VaultAccountCopyWith<$Res>  {
  factory $VaultAccountCopyWith(VaultAccount value, $Res Function(VaultAccount) _then) = _$VaultAccountCopyWithImpl;
@useResult
$Res call({
@JsonKey(includeToJson: false) String id, VaultAccountKind kind, String name, String nameLower, String? last4, bool archived, String activityId, String recordedBy, String recordedByName, DateTime? recordedAt, DateTime clientRecordedAt, String deviceId, DateTime? updatedAt, String? updatedBy, int schemaVersion
});




}
/// @nodoc
class _$VaultAccountCopyWithImpl<$Res>
    implements $VaultAccountCopyWith<$Res> {
  _$VaultAccountCopyWithImpl(this._self, this._then);

  final VaultAccount _self;
  final $Res Function(VaultAccount) _then;

/// Create a copy of VaultAccount
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? kind = null,Object? name = null,Object? nameLower = null,Object? last4 = freezed,Object? archived = null,Object? activityId = null,Object? recordedBy = null,Object? recordedByName = null,Object? recordedAt = freezed,Object? clientRecordedAt = null,Object? deviceId = null,Object? updatedAt = freezed,Object? updatedBy = freezed,Object? schemaVersion = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as VaultAccountKind,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,nameLower: null == nameLower ? _self.nameLower : nameLower // ignore: cast_nullable_to_non_nullable
as String,last4: freezed == last4 ? _self.last4 : last4 // ignore: cast_nullable_to_non_nullable
as String?,archived: null == archived ? _self.archived : archived // ignore: cast_nullable_to_non_nullable
as bool,activityId: null == activityId ? _self.activityId : activityId // ignore: cast_nullable_to_non_nullable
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


/// Adds pattern-matching-related methods to [VaultAccount].
extension VaultAccountPatterns on VaultAccount {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _VaultAccount value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _VaultAccount() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _VaultAccount value)  $default,){
final _that = this;
switch (_that) {
case _VaultAccount():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _VaultAccount value)?  $default,){
final _that = this;
switch (_that) {
case _VaultAccount() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  VaultAccountKind kind,  String name,  String nameLower,  String? last4,  bool archived,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  DateTime? updatedAt,  String? updatedBy,  int schemaVersion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _VaultAccount() when $default != null:
return $default(_that.id,_that.kind,_that.name,_that.nameLower,_that.last4,_that.archived,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.updatedAt,_that.updatedBy,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  VaultAccountKind kind,  String name,  String nameLower,  String? last4,  bool archived,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  DateTime? updatedAt,  String? updatedBy,  int schemaVersion)  $default,) {final _that = this;
switch (_that) {
case _VaultAccount():
return $default(_that.id,_that.kind,_that.name,_that.nameLower,_that.last4,_that.archived,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.updatedAt,_that.updatedBy,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(includeToJson: false)  String id,  VaultAccountKind kind,  String name,  String nameLower,  String? last4,  bool archived,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  DateTime? updatedAt,  String? updatedBy,  int schemaVersion)?  $default,) {final _that = this;
switch (_that) {
case _VaultAccount() when $default != null:
return $default(_that.id,_that.kind,_that.name,_that.nameLower,_that.last4,_that.archived,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.updatedAt,_that.updatedBy,_that.schemaVersion);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(includeIfNull: false)
class _VaultAccount extends VaultAccount {
  const _VaultAccount({@JsonKey(includeToJson: false) required this.id, required this.kind, required this.name, required this.nameLower, this.last4, this.archived = false, required this.activityId, required this.recordedBy, required this.recordedByName, this.recordedAt, required this.clientRecordedAt, required this.deviceId, this.updatedAt, this.updatedBy, this.schemaVersion = 1}): super._();
  factory _VaultAccount.fromJson(Map<String, dynamic> json) => _$VaultAccountFromJson(json);

@override@JsonKey(includeToJson: false) final  String id;
@override final  VaultAccountKind kind;
/// 1–40 characters, unique within the company ignoring case.
@override final  String name;
@override final  String nameLower;
/// Optional last 4 digits of the bank account number.
@override final  String? last4;
/// Banks only: hidden from pickers, never deleted.
@override@JsonKey() final  bool archived;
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

/// Create a copy of VaultAccount
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$VaultAccountCopyWith<_VaultAccount> get copyWith => __$VaultAccountCopyWithImpl<_VaultAccount>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$VaultAccountToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _VaultAccount&&(identical(other.id, id) || other.id == id)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.name, name) || other.name == name)&&(identical(other.nameLower, nameLower) || other.nameLower == nameLower)&&(identical(other.last4, last4) || other.last4 == last4)&&(identical(other.archived, archived) || other.archived == archived)&&(identical(other.activityId, activityId) || other.activityId == activityId)&&(identical(other.recordedBy, recordedBy) || other.recordedBy == recordedBy)&&(identical(other.recordedByName, recordedByName) || other.recordedByName == recordedByName)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.clientRecordedAt, clientRecordedAt) || other.clientRecordedAt == clientRecordedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.updatedAt, updatedAt) || other.updatedAt == updatedAt)&&(identical(other.updatedBy, updatedBy) || other.updatedBy == updatedBy)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,kind,name,nameLower,last4,archived,activityId,recordedBy,recordedByName,recordedAt,clientRecordedAt,deviceId,updatedAt,updatedBy,schemaVersion);

@override
String toString() {
  return 'VaultAccount(id: $id, kind: $kind, name: $name, nameLower: $nameLower, last4: $last4, archived: $archived, activityId: $activityId, recordedBy: $recordedBy, recordedByName: $recordedByName, recordedAt: $recordedAt, clientRecordedAt: $clientRecordedAt, deviceId: $deviceId, updatedAt: $updatedAt, updatedBy: $updatedBy, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class _$VaultAccountCopyWith<$Res> implements $VaultAccountCopyWith<$Res> {
  factory _$VaultAccountCopyWith(_VaultAccount value, $Res Function(_VaultAccount) _then) = __$VaultAccountCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(includeToJson: false) String id, VaultAccountKind kind, String name, String nameLower, String? last4, bool archived, String activityId, String recordedBy, String recordedByName, DateTime? recordedAt, DateTime clientRecordedAt, String deviceId, DateTime? updatedAt, String? updatedBy, int schemaVersion
});




}
/// @nodoc
class __$VaultAccountCopyWithImpl<$Res>
    implements _$VaultAccountCopyWith<$Res> {
  __$VaultAccountCopyWithImpl(this._self, this._then);

  final _VaultAccount _self;
  final $Res Function(_VaultAccount) _then;

/// Create a copy of VaultAccount
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? kind = null,Object? name = null,Object? nameLower = null,Object? last4 = freezed,Object? archived = null,Object? activityId = null,Object? recordedBy = null,Object? recordedByName = null,Object? recordedAt = freezed,Object? clientRecordedAt = null,Object? deviceId = null,Object? updatedAt = freezed,Object? updatedBy = freezed,Object? schemaVersion = null,}) {
  return _then(_VaultAccount(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as VaultAccountKind,name: null == name ? _self.name : name // ignore: cast_nullable_to_non_nullable
as String,nameLower: null == nameLower ? _self.nameLower : nameLower // ignore: cast_nullable_to_non_nullable
as String,last4: freezed == last4 ? _self.last4 : last4 // ignore: cast_nullable_to_non_nullable
as String?,archived: null == archived ? _self.archived : archived // ignore: cast_nullable_to_non_nullable
as bool,activityId: null == activityId ? _self.activityId : activityId // ignore: cast_nullable_to_non_nullable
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
