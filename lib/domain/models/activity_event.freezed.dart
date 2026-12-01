// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'activity_event.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ActivityChange {

 String get field; String? get before; String? get after;
/// Create a copy of ActivityChange
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ActivityChangeCopyWith<ActivityChange> get copyWith => _$ActivityChangeCopyWithImpl<ActivityChange>(this as ActivityChange, _$identity);

  /// Serializes this ActivityChange to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ActivityChange&&(identical(other.field, field) || other.field == field)&&(identical(other.before, before) || other.before == before)&&(identical(other.after, after) || other.after == after));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,field,before,after);

@override
String toString() {
  return 'ActivityChange(field: $field, before: $before, after: $after)';
}


}

/// @nodoc
abstract mixin class $ActivityChangeCopyWith<$Res>  {
  factory $ActivityChangeCopyWith(ActivityChange value, $Res Function(ActivityChange) _then) = _$ActivityChangeCopyWithImpl;
@useResult
$Res call({
 String field, String? before, String? after
});




}
/// @nodoc
class _$ActivityChangeCopyWithImpl<$Res>
    implements $ActivityChangeCopyWith<$Res> {
  _$ActivityChangeCopyWithImpl(this._self, this._then);

  final ActivityChange _self;
  final $Res Function(ActivityChange) _then;

/// Create a copy of ActivityChange
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? field = null,Object? before = freezed,Object? after = freezed,}) {
  return _then(_self.copyWith(
field: null == field ? _self.field : field // ignore: cast_nullable_to_non_nullable
as String,before: freezed == before ? _self.before : before // ignore: cast_nullable_to_non_nullable
as String?,after: freezed == after ? _self.after : after // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [ActivityChange].
extension ActivityChangePatterns on ActivityChange {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ActivityChange value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ActivityChange() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ActivityChange value)  $default,){
final _that = this;
switch (_that) {
case _ActivityChange():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ActivityChange value)?  $default,){
final _that = this;
switch (_that) {
case _ActivityChange() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String field,  String? before,  String? after)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ActivityChange() when $default != null:
return $default(_that.field,_that.before,_that.after);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String field,  String? before,  String? after)  $default,) {final _that = this;
switch (_that) {
case _ActivityChange():
return $default(_that.field,_that.before,_that.after);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String field,  String? before,  String? after)?  $default,) {final _that = this;
switch (_that) {
case _ActivityChange() when $default != null:
return $default(_that.field,_that.before,_that.after);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ActivityChange implements ActivityChange {
  const _ActivityChange({required this.field, this.before, this.after});
  factory _ActivityChange.fromJson(Map<String, dynamic> json) => _$ActivityChangeFromJson(json);

@override final  String field;
@override final  String? before;
@override final  String? after;

/// Create a copy of ActivityChange
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ActivityChangeCopyWith<_ActivityChange> get copyWith => __$ActivityChangeCopyWithImpl<_ActivityChange>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ActivityChangeToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ActivityChange&&(identical(other.field, field) || other.field == field)&&(identical(other.before, before) || other.before == before)&&(identical(other.after, after) || other.after == after));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,field,before,after);

@override
String toString() {
  return 'ActivityChange(field: $field, before: $before, after: $after)';
}


}

/// @nodoc
abstract mixin class _$ActivityChangeCopyWith<$Res> implements $ActivityChangeCopyWith<$Res> {
  factory _$ActivityChangeCopyWith(_ActivityChange value, $Res Function(_ActivityChange) _then) = __$ActivityChangeCopyWithImpl;
@override @useResult
$Res call({
 String field, String? before, String? after
});




}
/// @nodoc
class __$ActivityChangeCopyWithImpl<$Res>
    implements _$ActivityChangeCopyWith<$Res> {
  __$ActivityChangeCopyWithImpl(this._self, this._then);

  final _ActivityChange _self;
  final $Res Function(_ActivityChange) _then;

/// Create a copy of ActivityChange
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? field = null,Object? before = freezed,Object? after = freezed,}) {
  return _then(_ActivityChange(
field: null == field ? _self.field : field // ignore: cast_nullable_to_non_nullable
as String,before: freezed == before ? _self.before : before // ignore: cast_nullable_to_non_nullable
as String?,after: freezed == after ? _self.after : after // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}


/// @nodoc
mixin _$ActivityEvent {

@JsonKey(includeToJson: false) String get id; ActivityType get type;/// 1–2 items; the first is [ActivityType.primaryCategory].
 List<ActivityCategory> get categories; String get actorUid; String get actorName; Role get actorRole;/// Client time of the action (the feed orders by it).
 DateTime get occurredAt;/// Server time (`serverTimestamp()`); null while the write is pending.
 DateTime? get recordedAt; String get deviceId; ActivitySubjectKind get subjectKind; String get subjectId; String get subjectLabel; String? get contractId; String? get borrowerId; int? get loanNo;@NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise') Money? get amount; PaymentMode? get mode; String? get reason; List<ActivityChange>? get changes;/// Type-specific scalar extras (≤ 12 keys).
 Map<String, dynamic>? get meta; int get schemaVersion;
/// Create a copy of ActivityEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ActivityEventCopyWith<ActivityEvent> get copyWith => _$ActivityEventCopyWithImpl<ActivityEvent>(this as ActivityEvent, _$identity);

  /// Serializes this ActivityEvent to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ActivityEvent&&(identical(other.id, id) || other.id == id)&&(identical(other.type, type) || other.type == type)&&const DeepCollectionEquality().equals(other.categories, categories)&&(identical(other.actorUid, actorUid) || other.actorUid == actorUid)&&(identical(other.actorName, actorName) || other.actorName == actorName)&&(identical(other.actorRole, actorRole) || other.actorRole == actorRole)&&(identical(other.occurredAt, occurredAt) || other.occurredAt == occurredAt)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.subjectKind, subjectKind) || other.subjectKind == subjectKind)&&(identical(other.subjectId, subjectId) || other.subjectId == subjectId)&&(identical(other.subjectLabel, subjectLabel) || other.subjectLabel == subjectLabel)&&(identical(other.contractId, contractId) || other.contractId == contractId)&&(identical(other.borrowerId, borrowerId) || other.borrowerId == borrowerId)&&(identical(other.loanNo, loanNo) || other.loanNo == loanNo)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.mode, mode) || other.mode == mode)&&(identical(other.reason, reason) || other.reason == reason)&&const DeepCollectionEquality().equals(other.changes, changes)&&const DeepCollectionEquality().equals(other.meta, meta)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hashAll([runtimeType,id,type,const DeepCollectionEquality().hash(categories),actorUid,actorName,actorRole,occurredAt,recordedAt,deviceId,subjectKind,subjectId,subjectLabel,contractId,borrowerId,loanNo,amount,mode,reason,const DeepCollectionEquality().hash(changes),const DeepCollectionEquality().hash(meta),schemaVersion]);

@override
String toString() {
  return 'ActivityEvent(id: $id, type: $type, categories: $categories, actorUid: $actorUid, actorName: $actorName, actorRole: $actorRole, occurredAt: $occurredAt, recordedAt: $recordedAt, deviceId: $deviceId, subjectKind: $subjectKind, subjectId: $subjectId, subjectLabel: $subjectLabel, contractId: $contractId, borrowerId: $borrowerId, loanNo: $loanNo, amount: $amount, mode: $mode, reason: $reason, changes: $changes, meta: $meta, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class $ActivityEventCopyWith<$Res>  {
  factory $ActivityEventCopyWith(ActivityEvent value, $Res Function(ActivityEvent) _then) = _$ActivityEventCopyWithImpl;
@useResult
$Res call({
@JsonKey(includeToJson: false) String id, ActivityType type, List<ActivityCategory> categories, String actorUid, String actorName, Role actorRole, DateTime occurredAt, DateTime? recordedAt, String deviceId, ActivitySubjectKind subjectKind, String subjectId, String subjectLabel, String? contractId, String? borrowerId, int? loanNo,@NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise') Money? amount, PaymentMode? mode, String? reason, List<ActivityChange>? changes, Map<String, dynamic>? meta, int schemaVersion
});




}
/// @nodoc
class _$ActivityEventCopyWithImpl<$Res>
    implements $ActivityEventCopyWith<$Res> {
  _$ActivityEventCopyWithImpl(this._self, this._then);

  final ActivityEvent _self;
  final $Res Function(ActivityEvent) _then;

/// Create a copy of ActivityEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? type = null,Object? categories = null,Object? actorUid = null,Object? actorName = null,Object? actorRole = null,Object? occurredAt = null,Object? recordedAt = freezed,Object? deviceId = null,Object? subjectKind = null,Object? subjectId = null,Object? subjectLabel = null,Object? contractId = freezed,Object? borrowerId = freezed,Object? loanNo = freezed,Object? amount = freezed,Object? mode = freezed,Object? reason = freezed,Object? changes = freezed,Object? meta = freezed,Object? schemaVersion = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ActivityType,categories: null == categories ? _self.categories : categories // ignore: cast_nullable_to_non_nullable
as List<ActivityCategory>,actorUid: null == actorUid ? _self.actorUid : actorUid // ignore: cast_nullable_to_non_nullable
as String,actorName: null == actorName ? _self.actorName : actorName // ignore: cast_nullable_to_non_nullable
as String,actorRole: null == actorRole ? _self.actorRole : actorRole // ignore: cast_nullable_to_non_nullable
as Role,occurredAt: null == occurredAt ? _self.occurredAt : occurredAt // ignore: cast_nullable_to_non_nullable
as DateTime,recordedAt: freezed == recordedAt ? _self.recordedAt : recordedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,deviceId: null == deviceId ? _self.deviceId : deviceId // ignore: cast_nullable_to_non_nullable
as String,subjectKind: null == subjectKind ? _self.subjectKind : subjectKind // ignore: cast_nullable_to_non_nullable
as ActivitySubjectKind,subjectId: null == subjectId ? _self.subjectId : subjectId // ignore: cast_nullable_to_non_nullable
as String,subjectLabel: null == subjectLabel ? _self.subjectLabel : subjectLabel // ignore: cast_nullable_to_non_nullable
as String,contractId: freezed == contractId ? _self.contractId : contractId // ignore: cast_nullable_to_non_nullable
as String?,borrowerId: freezed == borrowerId ? _self.borrowerId : borrowerId // ignore: cast_nullable_to_non_nullable
as String?,loanNo: freezed == loanNo ? _self.loanNo : loanNo // ignore: cast_nullable_to_non_nullable
as int?,amount: freezed == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as Money?,mode: freezed == mode ? _self.mode : mode // ignore: cast_nullable_to_non_nullable
as PaymentMode?,reason: freezed == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String?,changes: freezed == changes ? _self.changes : changes // ignore: cast_nullable_to_non_nullable
as List<ActivityChange>?,meta: freezed == meta ? _self.meta : meta // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [ActivityEvent].
extension ActivityEventPatterns on ActivityEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ActivityEvent value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ActivityEvent() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ActivityEvent value)  $default,){
final _that = this;
switch (_that) {
case _ActivityEvent():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ActivityEvent value)?  $default,){
final _that = this;
switch (_that) {
case _ActivityEvent() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  ActivityType type,  List<ActivityCategory> categories,  String actorUid,  String actorName,  Role actorRole,  DateTime occurredAt,  DateTime? recordedAt,  String deviceId,  ActivitySubjectKind subjectKind,  String subjectId,  String subjectLabel,  String? contractId,  String? borrowerId,  int? loanNo, @NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise')  Money? amount,  PaymentMode? mode,  String? reason,  List<ActivityChange>? changes,  Map<String, dynamic>? meta,  int schemaVersion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ActivityEvent() when $default != null:
return $default(_that.id,_that.type,_that.categories,_that.actorUid,_that.actorName,_that.actorRole,_that.occurredAt,_that.recordedAt,_that.deviceId,_that.subjectKind,_that.subjectId,_that.subjectLabel,_that.contractId,_that.borrowerId,_that.loanNo,_that.amount,_that.mode,_that.reason,_that.changes,_that.meta,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  ActivityType type,  List<ActivityCategory> categories,  String actorUid,  String actorName,  Role actorRole,  DateTime occurredAt,  DateTime? recordedAt,  String deviceId,  ActivitySubjectKind subjectKind,  String subjectId,  String subjectLabel,  String? contractId,  String? borrowerId,  int? loanNo, @NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise')  Money? amount,  PaymentMode? mode,  String? reason,  List<ActivityChange>? changes,  Map<String, dynamic>? meta,  int schemaVersion)  $default,) {final _that = this;
switch (_that) {
case _ActivityEvent():
return $default(_that.id,_that.type,_that.categories,_that.actorUid,_that.actorName,_that.actorRole,_that.occurredAt,_that.recordedAt,_that.deviceId,_that.subjectKind,_that.subjectId,_that.subjectLabel,_that.contractId,_that.borrowerId,_that.loanNo,_that.amount,_that.mode,_that.reason,_that.changes,_that.meta,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(includeToJson: false)  String id,  ActivityType type,  List<ActivityCategory> categories,  String actorUid,  String actorName,  Role actorRole,  DateTime occurredAt,  DateTime? recordedAt,  String deviceId,  ActivitySubjectKind subjectKind,  String subjectId,  String subjectLabel,  String? contractId,  String? borrowerId,  int? loanNo, @NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise')  Money? amount,  PaymentMode? mode,  String? reason,  List<ActivityChange>? changes,  Map<String, dynamic>? meta,  int schemaVersion)?  $default,) {final _that = this;
switch (_that) {
case _ActivityEvent() when $default != null:
return $default(_that.id,_that.type,_that.categories,_that.actorUid,_that.actorName,_that.actorRole,_that.occurredAt,_that.recordedAt,_that.deviceId,_that.subjectKind,_that.subjectId,_that.subjectLabel,_that.contractId,_that.borrowerId,_that.loanNo,_that.amount,_that.mode,_that.reason,_that.changes,_that.meta,_that.schemaVersion);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _ActivityEvent implements ActivityEvent {
  const _ActivityEvent({@JsonKey(includeToJson: false) required this.id, required this.type, required final  List<ActivityCategory> categories, required this.actorUid, required this.actorName, required this.actorRole, required this.occurredAt, this.recordedAt, required this.deviceId, required this.subjectKind, required this.subjectId, required this.subjectLabel, this.contractId, this.borrowerId, this.loanNo, @NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise') this.amount, this.mode, this.reason, final  List<ActivityChange>? changes, final  Map<String, dynamic>? meta, this.schemaVersion = 1}): _categories = categories,_changes = changes,_meta = meta;
  factory _ActivityEvent.fromJson(Map<String, dynamic> json) => _$ActivityEventFromJson(json);

@override@JsonKey(includeToJson: false) final  String id;
@override final  ActivityType type;
/// 1–2 items; the first is [ActivityType.primaryCategory].
 final  List<ActivityCategory> _categories;
/// 1–2 items; the first is [ActivityType.primaryCategory].
@override List<ActivityCategory> get categories {
  if (_categories is EqualUnmodifiableListView) return _categories;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(_categories);
}

@override final  String actorUid;
@override final  String actorName;
@override final  Role actorRole;
/// Client time of the action (the feed orders by it).
@override final  DateTime occurredAt;
/// Server time (`serverTimestamp()`); null while the write is pending.
@override final  DateTime? recordedAt;
@override final  String deviceId;
@override final  ActivitySubjectKind subjectKind;
@override final  String subjectId;
@override final  String subjectLabel;
@override final  String? contractId;
@override final  String? borrowerId;
@override final  int? loanNo;
@override@NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise') final  Money? amount;
@override final  PaymentMode? mode;
@override final  String? reason;
 final  List<ActivityChange>? _changes;
@override List<ActivityChange>? get changes {
  final value = _changes;
  if (value == null) return null;
  if (_changes is EqualUnmodifiableListView) return _changes;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableListView(value);
}

/// Type-specific scalar extras (≤ 12 keys).
 final  Map<String, dynamic>? _meta;
/// Type-specific scalar extras (≤ 12 keys).
@override Map<String, dynamic>? get meta {
  final value = _meta;
  if (value == null) return null;
  if (_meta is EqualUnmodifiableMapView) return _meta;
  // ignore: implicit_dynamic_type
  return EqualUnmodifiableMapView(value);
}

@override@JsonKey() final  int schemaVersion;

/// Create a copy of ActivityEvent
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ActivityEventCopyWith<_ActivityEvent> get copyWith => __$ActivityEventCopyWithImpl<_ActivityEvent>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ActivityEventToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ActivityEvent&&(identical(other.id, id) || other.id == id)&&(identical(other.type, type) || other.type == type)&&const DeepCollectionEquality().equals(other._categories, _categories)&&(identical(other.actorUid, actorUid) || other.actorUid == actorUid)&&(identical(other.actorName, actorName) || other.actorName == actorName)&&(identical(other.actorRole, actorRole) || other.actorRole == actorRole)&&(identical(other.occurredAt, occurredAt) || other.occurredAt == occurredAt)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.subjectKind, subjectKind) || other.subjectKind == subjectKind)&&(identical(other.subjectId, subjectId) || other.subjectId == subjectId)&&(identical(other.subjectLabel, subjectLabel) || other.subjectLabel == subjectLabel)&&(identical(other.contractId, contractId) || other.contractId == contractId)&&(identical(other.borrowerId, borrowerId) || other.borrowerId == borrowerId)&&(identical(other.loanNo, loanNo) || other.loanNo == loanNo)&&(identical(other.amount, amount) || other.amount == amount)&&(identical(other.mode, mode) || other.mode == mode)&&(identical(other.reason, reason) || other.reason == reason)&&const DeepCollectionEquality().equals(other._changes, _changes)&&const DeepCollectionEquality().equals(other._meta, _meta)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hashAll([runtimeType,id,type,const DeepCollectionEquality().hash(_categories),actorUid,actorName,actorRole,occurredAt,recordedAt,deviceId,subjectKind,subjectId,subjectLabel,contractId,borrowerId,loanNo,amount,mode,reason,const DeepCollectionEquality().hash(_changes),const DeepCollectionEquality().hash(_meta),schemaVersion]);

@override
String toString() {
  return 'ActivityEvent(id: $id, type: $type, categories: $categories, actorUid: $actorUid, actorName: $actorName, actorRole: $actorRole, occurredAt: $occurredAt, recordedAt: $recordedAt, deviceId: $deviceId, subjectKind: $subjectKind, subjectId: $subjectId, subjectLabel: $subjectLabel, contractId: $contractId, borrowerId: $borrowerId, loanNo: $loanNo, amount: $amount, mode: $mode, reason: $reason, changes: $changes, meta: $meta, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class _$ActivityEventCopyWith<$Res> implements $ActivityEventCopyWith<$Res> {
  factory _$ActivityEventCopyWith(_ActivityEvent value, $Res Function(_ActivityEvent) _then) = __$ActivityEventCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(includeToJson: false) String id, ActivityType type, List<ActivityCategory> categories, String actorUid, String actorName, Role actorRole, DateTime occurredAt, DateTime? recordedAt, String deviceId, ActivitySubjectKind subjectKind, String subjectId, String subjectLabel, String? contractId, String? borrowerId, int? loanNo,@NullableMoneyPaiseConverter()@JsonKey(name: 'amountPaise') Money? amount, PaymentMode? mode, String? reason, List<ActivityChange>? changes, Map<String, dynamic>? meta, int schemaVersion
});




}
/// @nodoc
class __$ActivityEventCopyWithImpl<$Res>
    implements _$ActivityEventCopyWith<$Res> {
  __$ActivityEventCopyWithImpl(this._self, this._then);

  final _ActivityEvent _self;
  final $Res Function(_ActivityEvent) _then;

/// Create a copy of ActivityEvent
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? type = null,Object? categories = null,Object? actorUid = null,Object? actorName = null,Object? actorRole = null,Object? occurredAt = null,Object? recordedAt = freezed,Object? deviceId = null,Object? subjectKind = null,Object? subjectId = null,Object? subjectLabel = null,Object? contractId = freezed,Object? borrowerId = freezed,Object? loanNo = freezed,Object? amount = freezed,Object? mode = freezed,Object? reason = freezed,Object? changes = freezed,Object? meta = freezed,Object? schemaVersion = null,}) {
  return _then(_ActivityEvent(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ActivityType,categories: null == categories ? _self._categories : categories // ignore: cast_nullable_to_non_nullable
as List<ActivityCategory>,actorUid: null == actorUid ? _self.actorUid : actorUid // ignore: cast_nullable_to_non_nullable
as String,actorName: null == actorName ? _self.actorName : actorName // ignore: cast_nullable_to_non_nullable
as String,actorRole: null == actorRole ? _self.actorRole : actorRole // ignore: cast_nullable_to_non_nullable
as Role,occurredAt: null == occurredAt ? _self.occurredAt : occurredAt // ignore: cast_nullable_to_non_nullable
as DateTime,recordedAt: freezed == recordedAt ? _self.recordedAt : recordedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,deviceId: null == deviceId ? _self.deviceId : deviceId // ignore: cast_nullable_to_non_nullable
as String,subjectKind: null == subjectKind ? _self.subjectKind : subjectKind // ignore: cast_nullable_to_non_nullable
as ActivitySubjectKind,subjectId: null == subjectId ? _self.subjectId : subjectId // ignore: cast_nullable_to_non_nullable
as String,subjectLabel: null == subjectLabel ? _self.subjectLabel : subjectLabel // ignore: cast_nullable_to_non_nullable
as String,contractId: freezed == contractId ? _self.contractId : contractId // ignore: cast_nullable_to_non_nullable
as String?,borrowerId: freezed == borrowerId ? _self.borrowerId : borrowerId // ignore: cast_nullable_to_non_nullable
as String?,loanNo: freezed == loanNo ? _self.loanNo : loanNo // ignore: cast_nullable_to_non_nullable
as int?,amount: freezed == amount ? _self.amount : amount // ignore: cast_nullable_to_non_nullable
as Money?,mode: freezed == mode ? _self.mode : mode // ignore: cast_nullable_to_non_nullable
as PaymentMode?,reason: freezed == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String?,changes: freezed == changes ? _self._changes : changes // ignore: cast_nullable_to_non_nullable
as List<ActivityChange>?,meta: freezed == meta ? _self._meta : meta // ignore: cast_nullable_to_non_nullable
as Map<String, dynamic>?,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
