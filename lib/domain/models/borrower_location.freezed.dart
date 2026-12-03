// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'borrower_location.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$BorrowerLocation {

 double get lat; double get lng;/// Horizontal accuracy in whole metres.
 int get accuracyM;/// Client time of the fix (UTC).
 DateTime get capturedAt; String get capturedBy; String get capturedByName;
/// Create a copy of BorrowerLocation
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BorrowerLocationCopyWith<BorrowerLocation> get copyWith => _$BorrowerLocationCopyWithImpl<BorrowerLocation>(this as BorrowerLocation, _$identity);

  /// Serializes this BorrowerLocation to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is BorrowerLocation&&(identical(other.lat, lat) || other.lat == lat)&&(identical(other.lng, lng) || other.lng == lng)&&(identical(other.accuracyM, accuracyM) || other.accuracyM == accuracyM)&&(identical(other.capturedAt, capturedAt) || other.capturedAt == capturedAt)&&(identical(other.capturedBy, capturedBy) || other.capturedBy == capturedBy)&&(identical(other.capturedByName, capturedByName) || other.capturedByName == capturedByName));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,lat,lng,accuracyM,capturedAt,capturedBy,capturedByName);

@override
String toString() {
  return 'BorrowerLocation(lat: $lat, lng: $lng, accuracyM: $accuracyM, capturedAt: $capturedAt, capturedBy: $capturedBy, capturedByName: $capturedByName)';
}


}

/// @nodoc
abstract mixin class $BorrowerLocationCopyWith<$Res>  {
  factory $BorrowerLocationCopyWith(BorrowerLocation value, $Res Function(BorrowerLocation) _then) = _$BorrowerLocationCopyWithImpl;
@useResult
$Res call({
 double lat, double lng, int accuracyM, DateTime capturedAt, String capturedBy, String capturedByName
});




}
/// @nodoc
class _$BorrowerLocationCopyWithImpl<$Res>
    implements $BorrowerLocationCopyWith<$Res> {
  _$BorrowerLocationCopyWithImpl(this._self, this._then);

  final BorrowerLocation _self;
  final $Res Function(BorrowerLocation) _then;

/// Create a copy of BorrowerLocation
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? lat = null,Object? lng = null,Object? accuracyM = null,Object? capturedAt = null,Object? capturedBy = null,Object? capturedByName = null,}) {
  return _then(_self.copyWith(
lat: null == lat ? _self.lat : lat // ignore: cast_nullable_to_non_nullable
as double,lng: null == lng ? _self.lng : lng // ignore: cast_nullable_to_non_nullable
as double,accuracyM: null == accuracyM ? _self.accuracyM : accuracyM // ignore: cast_nullable_to_non_nullable
as int,capturedAt: null == capturedAt ? _self.capturedAt : capturedAt // ignore: cast_nullable_to_non_nullable
as DateTime,capturedBy: null == capturedBy ? _self.capturedBy : capturedBy // ignore: cast_nullable_to_non_nullable
as String,capturedByName: null == capturedByName ? _self.capturedByName : capturedByName // ignore: cast_nullable_to_non_nullable
as String,
  ));
}

}


/// Adds pattern-matching-related methods to [BorrowerLocation].
extension BorrowerLocationPatterns on BorrowerLocation {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _BorrowerLocation value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _BorrowerLocation() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _BorrowerLocation value)  $default,){
final _that = this;
switch (_that) {
case _BorrowerLocation():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _BorrowerLocation value)?  $default,){
final _that = this;
switch (_that) {
case _BorrowerLocation() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( double lat,  double lng,  int accuracyM,  DateTime capturedAt,  String capturedBy,  String capturedByName)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _BorrowerLocation() when $default != null:
return $default(_that.lat,_that.lng,_that.accuracyM,_that.capturedAt,_that.capturedBy,_that.capturedByName);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( double lat,  double lng,  int accuracyM,  DateTime capturedAt,  String capturedBy,  String capturedByName)  $default,) {final _that = this;
switch (_that) {
case _BorrowerLocation():
return $default(_that.lat,_that.lng,_that.accuracyM,_that.capturedAt,_that.capturedBy,_that.capturedByName);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( double lat,  double lng,  int accuracyM,  DateTime capturedAt,  String capturedBy,  String capturedByName)?  $default,) {final _that = this;
switch (_that) {
case _BorrowerLocation() when $default != null:
return $default(_that.lat,_that.lng,_that.accuracyM,_that.capturedAt,_that.capturedBy,_that.capturedByName);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _BorrowerLocation extends BorrowerLocation {
  const _BorrowerLocation({required this.lat, required this.lng, required this.accuracyM, required this.capturedAt, required this.capturedBy, required this.capturedByName}): super._();
  factory _BorrowerLocation.fromJson(Map<String, dynamic> json) => _$BorrowerLocationFromJson(json);

@override final  double lat;
@override final  double lng;
/// Horizontal accuracy in whole metres.
@override final  int accuracyM;
/// Client time of the fix (UTC).
@override final  DateTime capturedAt;
@override final  String capturedBy;
@override final  String capturedByName;

/// Create a copy of BorrowerLocation
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$BorrowerLocationCopyWith<_BorrowerLocation> get copyWith => __$BorrowerLocationCopyWithImpl<_BorrowerLocation>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$BorrowerLocationToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _BorrowerLocation&&(identical(other.lat, lat) || other.lat == lat)&&(identical(other.lng, lng) || other.lng == lng)&&(identical(other.accuracyM, accuracyM) || other.accuracyM == accuracyM)&&(identical(other.capturedAt, capturedAt) || other.capturedAt == capturedAt)&&(identical(other.capturedBy, capturedBy) || other.capturedBy == capturedBy)&&(identical(other.capturedByName, capturedByName) || other.capturedByName == capturedByName));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,lat,lng,accuracyM,capturedAt,capturedBy,capturedByName);

@override
String toString() {
  return 'BorrowerLocation(lat: $lat, lng: $lng, accuracyM: $accuracyM, capturedAt: $capturedAt, capturedBy: $capturedBy, capturedByName: $capturedByName)';
}


}

/// @nodoc
abstract mixin class _$BorrowerLocationCopyWith<$Res> implements $BorrowerLocationCopyWith<$Res> {
  factory _$BorrowerLocationCopyWith(_BorrowerLocation value, $Res Function(_BorrowerLocation) _then) = __$BorrowerLocationCopyWithImpl;
@override @useResult
$Res call({
 double lat, double lng, int accuracyM, DateTime capturedAt, String capturedBy, String capturedByName
});




}
/// @nodoc
class __$BorrowerLocationCopyWithImpl<$Res>
    implements _$BorrowerLocationCopyWith<$Res> {
  __$BorrowerLocationCopyWithImpl(this._self, this._then);

  final _BorrowerLocation _self;
  final $Res Function(_BorrowerLocation) _then;

/// Create a copy of BorrowerLocation
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? lat = null,Object? lng = null,Object? accuracyM = null,Object? capturedAt = null,Object? capturedBy = null,Object? capturedByName = null,}) {
  return _then(_BorrowerLocation(
lat: null == lat ? _self.lat : lat // ignore: cast_nullable_to_non_nullable
as double,lng: null == lng ? _self.lng : lng // ignore: cast_nullable_to_non_nullable
as double,accuracyM: null == accuracyM ? _self.accuracyM : accuracyM // ignore: cast_nullable_to_non_nullable
as int,capturedAt: null == capturedAt ? _self.capturedAt : capturedAt // ignore: cast_nullable_to_non_nullable
as DateTime,capturedBy: null == capturedBy ? _self.capturedBy : capturedBy // ignore: cast_nullable_to_non_nullable
as String,capturedByName: null == capturedByName ? _self.capturedByName : capturedByName // ignore: cast_nullable_to_non_nullable
as String,
  ));
}


}

// dart format on
