// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'contract_event.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$ContractEvent {

@JsonKey(includeToJson: false) String get id; String get contractId; String get borrowerId; ContractEventType get type;/// The period acted on (waive, capitalise, defer).
@NullableCivilDateConverter() CivilDate? get periodDueDate;/// First period due date the new rate applies to (rateChange).
@NullableCivilDateConverter() CivilDate? get effectiveFrom;/// rateChange: the rate before and after, in basis points.
 int? get rateBpsBefore; int? get rateBpsAfter;/// eventReversal: the id of the event it cancels.
 String? get reversesEventId;/// ≤ 200 characters. Required for waive and for reversal.
 String? get reason;/// ≤ 200 characters, optional.
 String? get note;/// The `activity` entry written in the same batch (the rules check it
/// exists after the batch with the matching type).
 String get activityId; String get recordedBy; String get recordedByName;/// Server timestamp; `null` while the write is pending (offline).
 DateTime? get recordedAt; DateTime get clientRecordedAt; String get deviceId; int get schemaVersion;
/// Create a copy of ContractEvent
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$ContractEventCopyWith<ContractEvent> get copyWith => _$ContractEventCopyWithImpl<ContractEvent>(this as ContractEvent, _$identity);

  /// Serializes this ContractEvent to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is ContractEvent&&(identical(other.id, id) || other.id == id)&&(identical(other.contractId, contractId) || other.contractId == contractId)&&(identical(other.borrowerId, borrowerId) || other.borrowerId == borrowerId)&&(identical(other.type, type) || other.type == type)&&(identical(other.periodDueDate, periodDueDate) || other.periodDueDate == periodDueDate)&&(identical(other.effectiveFrom, effectiveFrom) || other.effectiveFrom == effectiveFrom)&&(identical(other.rateBpsBefore, rateBpsBefore) || other.rateBpsBefore == rateBpsBefore)&&(identical(other.rateBpsAfter, rateBpsAfter) || other.rateBpsAfter == rateBpsAfter)&&(identical(other.reversesEventId, reversesEventId) || other.reversesEventId == reversesEventId)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.note, note) || other.note == note)&&(identical(other.activityId, activityId) || other.activityId == activityId)&&(identical(other.recordedBy, recordedBy) || other.recordedBy == recordedBy)&&(identical(other.recordedByName, recordedByName) || other.recordedByName == recordedByName)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.clientRecordedAt, clientRecordedAt) || other.clientRecordedAt == clientRecordedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,contractId,borrowerId,type,periodDueDate,effectiveFrom,rateBpsBefore,rateBpsAfter,reversesEventId,reason,note,activityId,recordedBy,recordedByName,recordedAt,clientRecordedAt,deviceId,schemaVersion);

@override
String toString() {
  return 'ContractEvent(id: $id, contractId: $contractId, borrowerId: $borrowerId, type: $type, periodDueDate: $periodDueDate, effectiveFrom: $effectiveFrom, rateBpsBefore: $rateBpsBefore, rateBpsAfter: $rateBpsAfter, reversesEventId: $reversesEventId, reason: $reason, note: $note, activityId: $activityId, recordedBy: $recordedBy, recordedByName: $recordedByName, recordedAt: $recordedAt, clientRecordedAt: $clientRecordedAt, deviceId: $deviceId, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class $ContractEventCopyWith<$Res>  {
  factory $ContractEventCopyWith(ContractEvent value, $Res Function(ContractEvent) _then) = _$ContractEventCopyWithImpl;
@useResult
$Res call({
@JsonKey(includeToJson: false) String id, String contractId, String borrowerId, ContractEventType type,@NullableCivilDateConverter() CivilDate? periodDueDate,@NullableCivilDateConverter() CivilDate? effectiveFrom, int? rateBpsBefore, int? rateBpsAfter, String? reversesEventId, String? reason, String? note, String activityId, String recordedBy, String recordedByName, DateTime? recordedAt, DateTime clientRecordedAt, String deviceId, int schemaVersion
});




}
/// @nodoc
class _$ContractEventCopyWithImpl<$Res>
    implements $ContractEventCopyWith<$Res> {
  _$ContractEventCopyWithImpl(this._self, this._then);

  final ContractEvent _self;
  final $Res Function(ContractEvent) _then;

/// Create a copy of ContractEvent
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? contractId = null,Object? borrowerId = null,Object? type = null,Object? periodDueDate = freezed,Object? effectiveFrom = freezed,Object? rateBpsBefore = freezed,Object? rateBpsAfter = freezed,Object? reversesEventId = freezed,Object? reason = freezed,Object? note = freezed,Object? activityId = null,Object? recordedBy = null,Object? recordedByName = null,Object? recordedAt = freezed,Object? clientRecordedAt = null,Object? deviceId = null,Object? schemaVersion = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,contractId: null == contractId ? _self.contractId : contractId // ignore: cast_nullable_to_non_nullable
as String,borrowerId: null == borrowerId ? _self.borrowerId : borrowerId // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ContractEventType,periodDueDate: freezed == periodDueDate ? _self.periodDueDate : periodDueDate // ignore: cast_nullable_to_non_nullable
as CivilDate?,effectiveFrom: freezed == effectiveFrom ? _self.effectiveFrom : effectiveFrom // ignore: cast_nullable_to_non_nullable
as CivilDate?,rateBpsBefore: freezed == rateBpsBefore ? _self.rateBpsBefore : rateBpsBefore // ignore: cast_nullable_to_non_nullable
as int?,rateBpsAfter: freezed == rateBpsAfter ? _self.rateBpsAfter : rateBpsAfter // ignore: cast_nullable_to_non_nullable
as int?,reversesEventId: freezed == reversesEventId ? _self.reversesEventId : reversesEventId // ignore: cast_nullable_to_non_nullable
as String?,reason: freezed == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String?,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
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


/// Adds pattern-matching-related methods to [ContractEvent].
extension ContractEventPatterns on ContractEvent {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _ContractEvent value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _ContractEvent() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _ContractEvent value)  $default,){
final _that = this;
switch (_that) {
case _ContractEvent():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _ContractEvent value)?  $default,){
final _that = this;
switch (_that) {
case _ContractEvent() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  String contractId,  String borrowerId,  ContractEventType type, @NullableCivilDateConverter()  CivilDate? periodDueDate, @NullableCivilDateConverter()  CivilDate? effectiveFrom,  int? rateBpsBefore,  int? rateBpsAfter,  String? reversesEventId,  String? reason,  String? note,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  int schemaVersion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _ContractEvent() when $default != null:
return $default(_that.id,_that.contractId,_that.borrowerId,_that.type,_that.periodDueDate,_that.effectiveFrom,_that.rateBpsBefore,_that.rateBpsAfter,_that.reversesEventId,_that.reason,_that.note,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  String contractId,  String borrowerId,  ContractEventType type, @NullableCivilDateConverter()  CivilDate? periodDueDate, @NullableCivilDateConverter()  CivilDate? effectiveFrom,  int? rateBpsBefore,  int? rateBpsAfter,  String? reversesEventId,  String? reason,  String? note,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  int schemaVersion)  $default,) {final _that = this;
switch (_that) {
case _ContractEvent():
return $default(_that.id,_that.contractId,_that.borrowerId,_that.type,_that.periodDueDate,_that.effectiveFrom,_that.rateBpsBefore,_that.rateBpsAfter,_that.reversesEventId,_that.reason,_that.note,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(includeToJson: false)  String id,  String contractId,  String borrowerId,  ContractEventType type, @NullableCivilDateConverter()  CivilDate? periodDueDate, @NullableCivilDateConverter()  CivilDate? effectiveFrom,  int? rateBpsBefore,  int? rateBpsAfter,  String? reversesEventId,  String? reason,  String? note,  String activityId,  String recordedBy,  String recordedByName,  DateTime? recordedAt,  DateTime clientRecordedAt,  String deviceId,  int schemaVersion)?  $default,) {final _that = this;
switch (_that) {
case _ContractEvent() when $default != null:
return $default(_that.id,_that.contractId,_that.borrowerId,_that.type,_that.periodDueDate,_that.effectiveFrom,_that.rateBpsBefore,_that.rateBpsAfter,_that.reversesEventId,_that.reason,_that.note,_that.activityId,_that.recordedBy,_that.recordedByName,_that.recordedAt,_that.clientRecordedAt,_that.deviceId,_that.schemaVersion);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(includeIfNull: false)
class _ContractEvent extends ContractEvent {
  const _ContractEvent({@JsonKey(includeToJson: false) required this.id, required this.contractId, required this.borrowerId, required this.type, @NullableCivilDateConverter() this.periodDueDate, @NullableCivilDateConverter() this.effectiveFrom, this.rateBpsBefore, this.rateBpsAfter, this.reversesEventId, this.reason, this.note, required this.activityId, required this.recordedBy, required this.recordedByName, this.recordedAt, required this.clientRecordedAt, required this.deviceId, this.schemaVersion = 1}): super._();
  factory _ContractEvent.fromJson(Map<String, dynamic> json) => _$ContractEventFromJson(json);

@override@JsonKey(includeToJson: false) final  String id;
@override final  String contractId;
@override final  String borrowerId;
@override final  ContractEventType type;
/// The period acted on (waive, capitalise, defer).
@override@NullableCivilDateConverter() final  CivilDate? periodDueDate;
/// First period due date the new rate applies to (rateChange).
@override@NullableCivilDateConverter() final  CivilDate? effectiveFrom;
/// rateChange: the rate before and after, in basis points.
@override final  int? rateBpsBefore;
@override final  int? rateBpsAfter;
/// eventReversal: the id of the event it cancels.
@override final  String? reversesEventId;
/// ≤ 200 characters. Required for waive and for reversal.
@override final  String? reason;
/// ≤ 200 characters, optional.
@override final  String? note;
/// The `activity` entry written in the same batch (the rules check it
/// exists after the batch with the matching type).
@override final  String activityId;
@override final  String recordedBy;
@override final  String recordedByName;
/// Server timestamp; `null` while the write is pending (offline).
@override final  DateTime? recordedAt;
@override final  DateTime clientRecordedAt;
@override final  String deviceId;
@override@JsonKey() final  int schemaVersion;

/// Create a copy of ContractEvent
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$ContractEventCopyWith<_ContractEvent> get copyWith => __$ContractEventCopyWithImpl<_ContractEvent>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$ContractEventToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _ContractEvent&&(identical(other.id, id) || other.id == id)&&(identical(other.contractId, contractId) || other.contractId == contractId)&&(identical(other.borrowerId, borrowerId) || other.borrowerId == borrowerId)&&(identical(other.type, type) || other.type == type)&&(identical(other.periodDueDate, periodDueDate) || other.periodDueDate == periodDueDate)&&(identical(other.effectiveFrom, effectiveFrom) || other.effectiveFrom == effectiveFrom)&&(identical(other.rateBpsBefore, rateBpsBefore) || other.rateBpsBefore == rateBpsBefore)&&(identical(other.rateBpsAfter, rateBpsAfter) || other.rateBpsAfter == rateBpsAfter)&&(identical(other.reversesEventId, reversesEventId) || other.reversesEventId == reversesEventId)&&(identical(other.reason, reason) || other.reason == reason)&&(identical(other.note, note) || other.note == note)&&(identical(other.activityId, activityId) || other.activityId == activityId)&&(identical(other.recordedBy, recordedBy) || other.recordedBy == recordedBy)&&(identical(other.recordedByName, recordedByName) || other.recordedByName == recordedByName)&&(identical(other.recordedAt, recordedAt) || other.recordedAt == recordedAt)&&(identical(other.clientRecordedAt, clientRecordedAt) || other.clientRecordedAt == clientRecordedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,id,contractId,borrowerId,type,periodDueDate,effectiveFrom,rateBpsBefore,rateBpsAfter,reversesEventId,reason,note,activityId,recordedBy,recordedByName,recordedAt,clientRecordedAt,deviceId,schemaVersion);

@override
String toString() {
  return 'ContractEvent(id: $id, contractId: $contractId, borrowerId: $borrowerId, type: $type, periodDueDate: $periodDueDate, effectiveFrom: $effectiveFrom, rateBpsBefore: $rateBpsBefore, rateBpsAfter: $rateBpsAfter, reversesEventId: $reversesEventId, reason: $reason, note: $note, activityId: $activityId, recordedBy: $recordedBy, recordedByName: $recordedByName, recordedAt: $recordedAt, clientRecordedAt: $clientRecordedAt, deviceId: $deviceId, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class _$ContractEventCopyWith<$Res> implements $ContractEventCopyWith<$Res> {
  factory _$ContractEventCopyWith(_ContractEvent value, $Res Function(_ContractEvent) _then) = __$ContractEventCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(includeToJson: false) String id, String contractId, String borrowerId, ContractEventType type,@NullableCivilDateConverter() CivilDate? periodDueDate,@NullableCivilDateConverter() CivilDate? effectiveFrom, int? rateBpsBefore, int? rateBpsAfter, String? reversesEventId, String? reason, String? note, String activityId, String recordedBy, String recordedByName, DateTime? recordedAt, DateTime clientRecordedAt, String deviceId, int schemaVersion
});




}
/// @nodoc
class __$ContractEventCopyWithImpl<$Res>
    implements _$ContractEventCopyWith<$Res> {
  __$ContractEventCopyWithImpl(this._self, this._then);

  final _ContractEvent _self;
  final $Res Function(_ContractEvent) _then;

/// Create a copy of ContractEvent
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? contractId = null,Object? borrowerId = null,Object? type = null,Object? periodDueDate = freezed,Object? effectiveFrom = freezed,Object? rateBpsBefore = freezed,Object? rateBpsAfter = freezed,Object? reversesEventId = freezed,Object? reason = freezed,Object? note = freezed,Object? activityId = null,Object? recordedBy = null,Object? recordedByName = null,Object? recordedAt = freezed,Object? clientRecordedAt = null,Object? deviceId = null,Object? schemaVersion = null,}) {
  return _then(_ContractEvent(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,contractId: null == contractId ? _self.contractId : contractId // ignore: cast_nullable_to_non_nullable
as String,borrowerId: null == borrowerId ? _self.borrowerId : borrowerId // ignore: cast_nullable_to_non_nullable
as String,type: null == type ? _self.type : type // ignore: cast_nullable_to_non_nullable
as ContractEventType,periodDueDate: freezed == periodDueDate ? _self.periodDueDate : periodDueDate // ignore: cast_nullable_to_non_nullable
as CivilDate?,effectiveFrom: freezed == effectiveFrom ? _self.effectiveFrom : effectiveFrom // ignore: cast_nullable_to_non_nullable
as CivilDate?,rateBpsBefore: freezed == rateBpsBefore ? _self.rateBpsBefore : rateBpsBefore // ignore: cast_nullable_to_non_nullable
as int?,rateBpsAfter: freezed == rateBpsAfter ? _self.rateBpsAfter : rateBpsAfter // ignore: cast_nullable_to_non_nullable
as int?,reversesEventId: freezed == reversesEventId ? _self.reversesEventId : reversesEventId // ignore: cast_nullable_to_non_nullable
as String?,reason: freezed == reason ? _self.reason : reason // ignore: cast_nullable_to_non_nullable
as String?,note: freezed == note ? _self.note : note // ignore: cast_nullable_to_non_nullable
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
