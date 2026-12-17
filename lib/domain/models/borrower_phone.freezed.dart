// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'borrower_phone.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$BorrowerPhone {

/// `+91` E.164 (`+919845012890`).
 String get e164;/// Trimmed, at most 30 characters; null (omitted) when blank.
@JsonKey(includeIfNull: false) String? get label;
/// Create a copy of BorrowerPhone
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$BorrowerPhoneCopyWith<BorrowerPhone> get copyWith => _$BorrowerPhoneCopyWithImpl<BorrowerPhone>(this as BorrowerPhone, _$identity);

  /// Serializes this BorrowerPhone to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is BorrowerPhone&&(identical(other.e164, e164) || other.e164 == e164)&&(identical(other.label, label) || other.label == label));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,e164,label);

@override
String toString() {
  return 'BorrowerPhone(e164: $e164, label: $label)';
}


}

/// @nodoc
abstract mixin class $BorrowerPhoneCopyWith<$Res>  {
  factory $BorrowerPhoneCopyWith(BorrowerPhone value, $Res Function(BorrowerPhone) _then) = _$BorrowerPhoneCopyWithImpl;
@useResult
$Res call({
 String e164,@JsonKey(includeIfNull: false) String? label
});




}
/// @nodoc
class _$BorrowerPhoneCopyWithImpl<$Res>
    implements $BorrowerPhoneCopyWith<$Res> {
  _$BorrowerPhoneCopyWithImpl(this._self, this._then);

  final BorrowerPhone _self;
  final $Res Function(BorrowerPhone) _then;

/// Create a copy of BorrowerPhone
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? e164 = null,Object? label = freezed,}) {
  return _then(_self.copyWith(
e164: null == e164 ? _self.e164 : e164 // ignore: cast_nullable_to_non_nullable
as String,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}

}


/// Adds pattern-matching-related methods to [BorrowerPhone].
extension BorrowerPhonePatterns on BorrowerPhone {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _BorrowerPhone value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _BorrowerPhone() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _BorrowerPhone value)  $default,){
final _that = this;
switch (_that) {
case _BorrowerPhone():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _BorrowerPhone value)?  $default,){
final _that = this;
switch (_that) {
case _BorrowerPhone() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function( String e164, @JsonKey(includeIfNull: false)  String? label)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _BorrowerPhone() when $default != null:
return $default(_that.e164,_that.label);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function( String e164, @JsonKey(includeIfNull: false)  String? label)  $default,) {final _that = this;
switch (_that) {
case _BorrowerPhone():
return $default(_that.e164,_that.label);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function( String e164, @JsonKey(includeIfNull: false)  String? label)?  $default,) {final _that = this;
switch (_that) {
case _BorrowerPhone() when $default != null:
return $default(_that.e164,_that.label);case _:
  return null;

}
}

}

/// @nodoc
@JsonSerializable()

class _BorrowerPhone implements BorrowerPhone {
  const _BorrowerPhone({required this.e164, @JsonKey(includeIfNull: false) this.label});
  factory _BorrowerPhone.fromJson(Map<String, dynamic> json) => _$BorrowerPhoneFromJson(json);

/// `+91` E.164 (`+919845012890`).
@override final  String e164;
/// Trimmed, at most 30 characters; null (omitted) when blank.
@override@JsonKey(includeIfNull: false) final  String? label;

/// Create a copy of BorrowerPhone
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$BorrowerPhoneCopyWith<_BorrowerPhone> get copyWith => __$BorrowerPhoneCopyWithImpl<_BorrowerPhone>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$BorrowerPhoneToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _BorrowerPhone&&(identical(other.e164, e164) || other.e164 == e164)&&(identical(other.label, label) || other.label == label));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hash(runtimeType,e164,label);

@override
String toString() {
  return 'BorrowerPhone(e164: $e164, label: $label)';
}


}

/// @nodoc
abstract mixin class _$BorrowerPhoneCopyWith<$Res> implements $BorrowerPhoneCopyWith<$Res> {
  factory _$BorrowerPhoneCopyWith(_BorrowerPhone value, $Res Function(_BorrowerPhone) _then) = __$BorrowerPhoneCopyWithImpl;
@override @useResult
$Res call({
 String e164,@JsonKey(includeIfNull: false) String? label
});




}
/// @nodoc
class __$BorrowerPhoneCopyWithImpl<$Res>
    implements _$BorrowerPhoneCopyWith<$Res> {
  __$BorrowerPhoneCopyWithImpl(this._self, this._then);

  final _BorrowerPhone _self;
  final $Res Function(_BorrowerPhone) _then;

/// Create a copy of BorrowerPhone
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? e164 = null,Object? label = freezed,}) {
  return _then(_BorrowerPhone(
e164: null == e164 ? _self.e164 : e164 // ignore: cast_nullable_to_non_nullable
as String,label: freezed == label ? _self.label : label // ignore: cast_nullable_to_non_nullable
as String?,
  ));
}


}

// dart format on
