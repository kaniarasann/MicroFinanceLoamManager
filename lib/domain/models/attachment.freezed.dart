// GENERATED CODE - DO NOT MODIFY BY HAND
// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_element, deprecated_member_use, deprecated_member_use_from_same_package, use_function_type_syntax_for_parameters, unnecessary_const, avoid_init_to_null, invalid_override_different_default_values_named, prefer_expression_function_bodies, annotate_overrides, invalid_annotation_target, unnecessary_question_mark

part of 'attachment.dart';

// **************************************************************************
// FreezedGenerator
// **************************************************************************

// dart format off
T _$identity<T>(T value) => value;

/// @nodoc
mixin _$Attachment {

@JsonKey(includeToJson: false) String get id; AttachmentParentKind get parentKind;/// The transaction, contract or borrower id.
 String get parentId;/// Set for `transaction` and `contract` parents.
 String? get contractId;/// Always set.
 String get borrowerId;/// `transaction` parent only; mirrors [parentId].
 String? get txId; AttachmentKind get kind;/// `image/jpeg` or `application/pdf` (see `attachment_rules.dart`).
 String get contentType;/// ≤ 120 code points.
 String get fileName;/// After compression.
 int get sizeBytes;/// ≤ 80 code points.
 String? get caption;/// `companies/{cid}/attachments/{id}`.
 String get storagePath; AttachmentStatus get status;/// Server time of the upload-done update.
 DateTime? get uploadedAt; bool get removed; String? get removedBy; String? get removedByName;/// Server time of the owner's remove.
 DateTime? get removedAt; String? get removeReason; String get createdBy; String get createdByName;/// Server timestamp; null while the write is pending (offline).
 DateTime? get createdAt;/// Client time of the action (ordering, works offline).
 DateTime get clientCreatedAt; String get deviceId; int get schemaVersion;
/// Create a copy of Attachment
/// with the given fields replaced by the non-null parameter values.
@JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
$AttachmentCopyWith<Attachment> get copyWith => _$AttachmentCopyWithImpl<Attachment>(this as Attachment, _$identity);

  /// Serializes this Attachment to a JSON map.
  Map<String, dynamic> toJson();


@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is Attachment&&(identical(other.id, id) || other.id == id)&&(identical(other.parentKind, parentKind) || other.parentKind == parentKind)&&(identical(other.parentId, parentId) || other.parentId == parentId)&&(identical(other.contractId, contractId) || other.contractId == contractId)&&(identical(other.borrowerId, borrowerId) || other.borrowerId == borrowerId)&&(identical(other.txId, txId) || other.txId == txId)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.contentType, contentType) || other.contentType == contentType)&&(identical(other.fileName, fileName) || other.fileName == fileName)&&(identical(other.sizeBytes, sizeBytes) || other.sizeBytes == sizeBytes)&&(identical(other.caption, caption) || other.caption == caption)&&(identical(other.storagePath, storagePath) || other.storagePath == storagePath)&&(identical(other.status, status) || other.status == status)&&(identical(other.uploadedAt, uploadedAt) || other.uploadedAt == uploadedAt)&&(identical(other.removed, removed) || other.removed == removed)&&(identical(other.removedBy, removedBy) || other.removedBy == removedBy)&&(identical(other.removedByName, removedByName) || other.removedByName == removedByName)&&(identical(other.removedAt, removedAt) || other.removedAt == removedAt)&&(identical(other.removeReason, removeReason) || other.removeReason == removeReason)&&(identical(other.createdBy, createdBy) || other.createdBy == createdBy)&&(identical(other.createdByName, createdByName) || other.createdByName == createdByName)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.clientCreatedAt, clientCreatedAt) || other.clientCreatedAt == clientCreatedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hashAll([runtimeType,id,parentKind,parentId,contractId,borrowerId,txId,kind,contentType,fileName,sizeBytes,caption,storagePath,status,uploadedAt,removed,removedBy,removedByName,removedAt,removeReason,createdBy,createdByName,createdAt,clientCreatedAt,deviceId,schemaVersion]);

@override
String toString() {
  return 'Attachment(id: $id, parentKind: $parentKind, parentId: $parentId, contractId: $contractId, borrowerId: $borrowerId, txId: $txId, kind: $kind, contentType: $contentType, fileName: $fileName, sizeBytes: $sizeBytes, caption: $caption, storagePath: $storagePath, status: $status, uploadedAt: $uploadedAt, removed: $removed, removedBy: $removedBy, removedByName: $removedByName, removedAt: $removedAt, removeReason: $removeReason, createdBy: $createdBy, createdByName: $createdByName, createdAt: $createdAt, clientCreatedAt: $clientCreatedAt, deviceId: $deviceId, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class $AttachmentCopyWith<$Res>  {
  factory $AttachmentCopyWith(Attachment value, $Res Function(Attachment) _then) = _$AttachmentCopyWithImpl;
@useResult
$Res call({
@JsonKey(includeToJson: false) String id, AttachmentParentKind parentKind, String parentId, String? contractId, String borrowerId, String? txId, AttachmentKind kind, String contentType, String fileName, int sizeBytes, String? caption, String storagePath, AttachmentStatus status, DateTime? uploadedAt, bool removed, String? removedBy, String? removedByName, DateTime? removedAt, String? removeReason, String createdBy, String createdByName, DateTime? createdAt, DateTime clientCreatedAt, String deviceId, int schemaVersion
});




}
/// @nodoc
class _$AttachmentCopyWithImpl<$Res>
    implements $AttachmentCopyWith<$Res> {
  _$AttachmentCopyWithImpl(this._self, this._then);

  final Attachment _self;
  final $Res Function(Attachment) _then;

/// Create a copy of Attachment
/// with the given fields replaced by the non-null parameter values.
@pragma('vm:prefer-inline') @override $Res call({Object? id = null,Object? parentKind = null,Object? parentId = null,Object? contractId = freezed,Object? borrowerId = null,Object? txId = freezed,Object? kind = null,Object? contentType = null,Object? fileName = null,Object? sizeBytes = null,Object? caption = freezed,Object? storagePath = null,Object? status = null,Object? uploadedAt = freezed,Object? removed = null,Object? removedBy = freezed,Object? removedByName = freezed,Object? removedAt = freezed,Object? removeReason = freezed,Object? createdBy = null,Object? createdByName = null,Object? createdAt = freezed,Object? clientCreatedAt = null,Object? deviceId = null,Object? schemaVersion = null,}) {
  return _then(_self.copyWith(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,parentKind: null == parentKind ? _self.parentKind : parentKind // ignore: cast_nullable_to_non_nullable
as AttachmentParentKind,parentId: null == parentId ? _self.parentId : parentId // ignore: cast_nullable_to_non_nullable
as String,contractId: freezed == contractId ? _self.contractId : contractId // ignore: cast_nullable_to_non_nullable
as String?,borrowerId: null == borrowerId ? _self.borrowerId : borrowerId // ignore: cast_nullable_to_non_nullable
as String,txId: freezed == txId ? _self.txId : txId // ignore: cast_nullable_to_non_nullable
as String?,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as AttachmentKind,contentType: null == contentType ? _self.contentType : contentType // ignore: cast_nullable_to_non_nullable
as String,fileName: null == fileName ? _self.fileName : fileName // ignore: cast_nullable_to_non_nullable
as String,sizeBytes: null == sizeBytes ? _self.sizeBytes : sizeBytes // ignore: cast_nullable_to_non_nullable
as int,caption: freezed == caption ? _self.caption : caption // ignore: cast_nullable_to_non_nullable
as String?,storagePath: null == storagePath ? _self.storagePath : storagePath // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as AttachmentStatus,uploadedAt: freezed == uploadedAt ? _self.uploadedAt : uploadedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,removed: null == removed ? _self.removed : removed // ignore: cast_nullable_to_non_nullable
as bool,removedBy: freezed == removedBy ? _self.removedBy : removedBy // ignore: cast_nullable_to_non_nullable
as String?,removedByName: freezed == removedByName ? _self.removedByName : removedByName // ignore: cast_nullable_to_non_nullable
as String?,removedAt: freezed == removedAt ? _self.removedAt : removedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,removeReason: freezed == removeReason ? _self.removeReason : removeReason // ignore: cast_nullable_to_non_nullable
as String?,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,createdByName: null == createdByName ? _self.createdByName : createdByName // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,clientCreatedAt: null == clientCreatedAt ? _self.clientCreatedAt : clientCreatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,deviceId: null == deviceId ? _self.deviceId : deviceId // ignore: cast_nullable_to_non_nullable
as String,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}

}


/// Adds pattern-matching-related methods to [Attachment].
extension AttachmentPatterns on Attachment {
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

@optionalTypeArgs TResult maybeMap<TResult extends Object?>(TResult Function( _Attachment value)?  $default,{required TResult orElse(),}){
final _that = this;
switch (_that) {
case _Attachment() when $default != null:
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

@optionalTypeArgs TResult map<TResult extends Object?>(TResult Function( _Attachment value)  $default,){
final _that = this;
switch (_that) {
case _Attachment():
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

@optionalTypeArgs TResult? mapOrNull<TResult extends Object?>(TResult? Function( _Attachment value)?  $default,){
final _that = this;
switch (_that) {
case _Attachment() when $default != null:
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

@optionalTypeArgs TResult maybeWhen<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  AttachmentParentKind parentKind,  String parentId,  String? contractId,  String borrowerId,  String? txId,  AttachmentKind kind,  String contentType,  String fileName,  int sizeBytes,  String? caption,  String storagePath,  AttachmentStatus status,  DateTime? uploadedAt,  bool removed,  String? removedBy,  String? removedByName,  DateTime? removedAt,  String? removeReason,  String createdBy,  String createdByName,  DateTime? createdAt,  DateTime clientCreatedAt,  String deviceId,  int schemaVersion)?  $default,{required TResult orElse(),}) {final _that = this;
switch (_that) {
case _Attachment() when $default != null:
return $default(_that.id,_that.parentKind,_that.parentId,_that.contractId,_that.borrowerId,_that.txId,_that.kind,_that.contentType,_that.fileName,_that.sizeBytes,_that.caption,_that.storagePath,_that.status,_that.uploadedAt,_that.removed,_that.removedBy,_that.removedByName,_that.removedAt,_that.removeReason,_that.createdBy,_that.createdByName,_that.createdAt,_that.clientCreatedAt,_that.deviceId,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult when<TResult extends Object?>(TResult Function(@JsonKey(includeToJson: false)  String id,  AttachmentParentKind parentKind,  String parentId,  String? contractId,  String borrowerId,  String? txId,  AttachmentKind kind,  String contentType,  String fileName,  int sizeBytes,  String? caption,  String storagePath,  AttachmentStatus status,  DateTime? uploadedAt,  bool removed,  String? removedBy,  String? removedByName,  DateTime? removedAt,  String? removeReason,  String createdBy,  String createdByName,  DateTime? createdAt,  DateTime clientCreatedAt,  String deviceId,  int schemaVersion)  $default,) {final _that = this;
switch (_that) {
case _Attachment():
return $default(_that.id,_that.parentKind,_that.parentId,_that.contractId,_that.borrowerId,_that.txId,_that.kind,_that.contentType,_that.fileName,_that.sizeBytes,_that.caption,_that.storagePath,_that.status,_that.uploadedAt,_that.removed,_that.removedBy,_that.removedByName,_that.removedAt,_that.removeReason,_that.createdBy,_that.createdByName,_that.createdAt,_that.clientCreatedAt,_that.deviceId,_that.schemaVersion);case _:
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

@optionalTypeArgs TResult? whenOrNull<TResult extends Object?>(TResult? Function(@JsonKey(includeToJson: false)  String id,  AttachmentParentKind parentKind,  String parentId,  String? contractId,  String borrowerId,  String? txId,  AttachmentKind kind,  String contentType,  String fileName,  int sizeBytes,  String? caption,  String storagePath,  AttachmentStatus status,  DateTime? uploadedAt,  bool removed,  String? removedBy,  String? removedByName,  DateTime? removedAt,  String? removeReason,  String createdBy,  String createdByName,  DateTime? createdAt,  DateTime clientCreatedAt,  String deviceId,  int schemaVersion)?  $default,) {final _that = this;
switch (_that) {
case _Attachment() when $default != null:
return $default(_that.id,_that.parentKind,_that.parentId,_that.contractId,_that.borrowerId,_that.txId,_that.kind,_that.contentType,_that.fileName,_that.sizeBytes,_that.caption,_that.storagePath,_that.status,_that.uploadedAt,_that.removed,_that.removedBy,_that.removedByName,_that.removedAt,_that.removeReason,_that.createdBy,_that.createdByName,_that.createdAt,_that.clientCreatedAt,_that.deviceId,_that.schemaVersion);case _:
  return null;

}
}

}

/// @nodoc

@JsonSerializable(includeIfNull: false)
class _Attachment extends Attachment {
  const _Attachment({@JsonKey(includeToJson: false) required this.id, required this.parentKind, required this.parentId, this.contractId, required this.borrowerId, this.txId, required this.kind, required this.contentType, required this.fileName, required this.sizeBytes, this.caption, required this.storagePath, this.status = AttachmentStatus.pending, this.uploadedAt, this.removed = false, this.removedBy, this.removedByName, this.removedAt, this.removeReason, required this.createdBy, required this.createdByName, this.createdAt, required this.clientCreatedAt, required this.deviceId, this.schemaVersion = 1}): super._();
  factory _Attachment.fromJson(Map<String, dynamic> json) => _$AttachmentFromJson(json);

@override@JsonKey(includeToJson: false) final  String id;
@override final  AttachmentParentKind parentKind;
/// The transaction, contract or borrower id.
@override final  String parentId;
/// Set for `transaction` and `contract` parents.
@override final  String? contractId;
/// Always set.
@override final  String borrowerId;
/// `transaction` parent only; mirrors [parentId].
@override final  String? txId;
@override final  AttachmentKind kind;
/// `image/jpeg` or `application/pdf` (see `attachment_rules.dart`).
@override final  String contentType;
/// ≤ 120 code points.
@override final  String fileName;
/// After compression.
@override final  int sizeBytes;
/// ≤ 80 code points.
@override final  String? caption;
/// `companies/{cid}/attachments/{id}`.
@override final  String storagePath;
@override@JsonKey() final  AttachmentStatus status;
/// Server time of the upload-done update.
@override final  DateTime? uploadedAt;
@override@JsonKey() final  bool removed;
@override final  String? removedBy;
@override final  String? removedByName;
/// Server time of the owner's remove.
@override final  DateTime? removedAt;
@override final  String? removeReason;
@override final  String createdBy;
@override final  String createdByName;
/// Server timestamp; null while the write is pending (offline).
@override final  DateTime? createdAt;
/// Client time of the action (ordering, works offline).
@override final  DateTime clientCreatedAt;
@override final  String deviceId;
@override@JsonKey() final  int schemaVersion;

/// Create a copy of Attachment
/// with the given fields replaced by the non-null parameter values.
@override @JsonKey(includeFromJson: false, includeToJson: false)
@pragma('vm:prefer-inline')
_$AttachmentCopyWith<_Attachment> get copyWith => __$AttachmentCopyWithImpl<_Attachment>(this, _$identity);

@override
Map<String, dynamic> toJson() {
  return _$AttachmentToJson(this, );
}

@override
bool operator ==(Object other) {
  return identical(this, other) || (other.runtimeType == runtimeType&&other is _Attachment&&(identical(other.id, id) || other.id == id)&&(identical(other.parentKind, parentKind) || other.parentKind == parentKind)&&(identical(other.parentId, parentId) || other.parentId == parentId)&&(identical(other.contractId, contractId) || other.contractId == contractId)&&(identical(other.borrowerId, borrowerId) || other.borrowerId == borrowerId)&&(identical(other.txId, txId) || other.txId == txId)&&(identical(other.kind, kind) || other.kind == kind)&&(identical(other.contentType, contentType) || other.contentType == contentType)&&(identical(other.fileName, fileName) || other.fileName == fileName)&&(identical(other.sizeBytes, sizeBytes) || other.sizeBytes == sizeBytes)&&(identical(other.caption, caption) || other.caption == caption)&&(identical(other.storagePath, storagePath) || other.storagePath == storagePath)&&(identical(other.status, status) || other.status == status)&&(identical(other.uploadedAt, uploadedAt) || other.uploadedAt == uploadedAt)&&(identical(other.removed, removed) || other.removed == removed)&&(identical(other.removedBy, removedBy) || other.removedBy == removedBy)&&(identical(other.removedByName, removedByName) || other.removedByName == removedByName)&&(identical(other.removedAt, removedAt) || other.removedAt == removedAt)&&(identical(other.removeReason, removeReason) || other.removeReason == removeReason)&&(identical(other.createdBy, createdBy) || other.createdBy == createdBy)&&(identical(other.createdByName, createdByName) || other.createdByName == createdByName)&&(identical(other.createdAt, createdAt) || other.createdAt == createdAt)&&(identical(other.clientCreatedAt, clientCreatedAt) || other.clientCreatedAt == clientCreatedAt)&&(identical(other.deviceId, deviceId) || other.deviceId == deviceId)&&(identical(other.schemaVersion, schemaVersion) || other.schemaVersion == schemaVersion));
}

@JsonKey(includeFromJson: false, includeToJson: false)
@override
int get hashCode => Object.hashAll([runtimeType,id,parentKind,parentId,contractId,borrowerId,txId,kind,contentType,fileName,sizeBytes,caption,storagePath,status,uploadedAt,removed,removedBy,removedByName,removedAt,removeReason,createdBy,createdByName,createdAt,clientCreatedAt,deviceId,schemaVersion]);

@override
String toString() {
  return 'Attachment(id: $id, parentKind: $parentKind, parentId: $parentId, contractId: $contractId, borrowerId: $borrowerId, txId: $txId, kind: $kind, contentType: $contentType, fileName: $fileName, sizeBytes: $sizeBytes, caption: $caption, storagePath: $storagePath, status: $status, uploadedAt: $uploadedAt, removed: $removed, removedBy: $removedBy, removedByName: $removedByName, removedAt: $removedAt, removeReason: $removeReason, createdBy: $createdBy, createdByName: $createdByName, createdAt: $createdAt, clientCreatedAt: $clientCreatedAt, deviceId: $deviceId, schemaVersion: $schemaVersion)';
}


}

/// @nodoc
abstract mixin class _$AttachmentCopyWith<$Res> implements $AttachmentCopyWith<$Res> {
  factory _$AttachmentCopyWith(_Attachment value, $Res Function(_Attachment) _then) = __$AttachmentCopyWithImpl;
@override @useResult
$Res call({
@JsonKey(includeToJson: false) String id, AttachmentParentKind parentKind, String parentId, String? contractId, String borrowerId, String? txId, AttachmentKind kind, String contentType, String fileName, int sizeBytes, String? caption, String storagePath, AttachmentStatus status, DateTime? uploadedAt, bool removed, String? removedBy, String? removedByName, DateTime? removedAt, String? removeReason, String createdBy, String createdByName, DateTime? createdAt, DateTime clientCreatedAt, String deviceId, int schemaVersion
});




}
/// @nodoc
class __$AttachmentCopyWithImpl<$Res>
    implements _$AttachmentCopyWith<$Res> {
  __$AttachmentCopyWithImpl(this._self, this._then);

  final _Attachment _self;
  final $Res Function(_Attachment) _then;

/// Create a copy of Attachment
/// with the given fields replaced by the non-null parameter values.
@override @pragma('vm:prefer-inline') $Res call({Object? id = null,Object? parentKind = null,Object? parentId = null,Object? contractId = freezed,Object? borrowerId = null,Object? txId = freezed,Object? kind = null,Object? contentType = null,Object? fileName = null,Object? sizeBytes = null,Object? caption = freezed,Object? storagePath = null,Object? status = null,Object? uploadedAt = freezed,Object? removed = null,Object? removedBy = freezed,Object? removedByName = freezed,Object? removedAt = freezed,Object? removeReason = freezed,Object? createdBy = null,Object? createdByName = null,Object? createdAt = freezed,Object? clientCreatedAt = null,Object? deviceId = null,Object? schemaVersion = null,}) {
  return _then(_Attachment(
id: null == id ? _self.id : id // ignore: cast_nullable_to_non_nullable
as String,parentKind: null == parentKind ? _self.parentKind : parentKind // ignore: cast_nullable_to_non_nullable
as AttachmentParentKind,parentId: null == parentId ? _self.parentId : parentId // ignore: cast_nullable_to_non_nullable
as String,contractId: freezed == contractId ? _self.contractId : contractId // ignore: cast_nullable_to_non_nullable
as String?,borrowerId: null == borrowerId ? _self.borrowerId : borrowerId // ignore: cast_nullable_to_non_nullable
as String,txId: freezed == txId ? _self.txId : txId // ignore: cast_nullable_to_non_nullable
as String?,kind: null == kind ? _self.kind : kind // ignore: cast_nullable_to_non_nullable
as AttachmentKind,contentType: null == contentType ? _self.contentType : contentType // ignore: cast_nullable_to_non_nullable
as String,fileName: null == fileName ? _self.fileName : fileName // ignore: cast_nullable_to_non_nullable
as String,sizeBytes: null == sizeBytes ? _self.sizeBytes : sizeBytes // ignore: cast_nullable_to_non_nullable
as int,caption: freezed == caption ? _self.caption : caption // ignore: cast_nullable_to_non_nullable
as String?,storagePath: null == storagePath ? _self.storagePath : storagePath // ignore: cast_nullable_to_non_nullable
as String,status: null == status ? _self.status : status // ignore: cast_nullable_to_non_nullable
as AttachmentStatus,uploadedAt: freezed == uploadedAt ? _self.uploadedAt : uploadedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,removed: null == removed ? _self.removed : removed // ignore: cast_nullable_to_non_nullable
as bool,removedBy: freezed == removedBy ? _self.removedBy : removedBy // ignore: cast_nullable_to_non_nullable
as String?,removedByName: freezed == removedByName ? _self.removedByName : removedByName // ignore: cast_nullable_to_non_nullable
as String?,removedAt: freezed == removedAt ? _self.removedAt : removedAt // ignore: cast_nullable_to_non_nullable
as DateTime?,removeReason: freezed == removeReason ? _self.removeReason : removeReason // ignore: cast_nullable_to_non_nullable
as String?,createdBy: null == createdBy ? _self.createdBy : createdBy // ignore: cast_nullable_to_non_nullable
as String,createdByName: null == createdByName ? _self.createdByName : createdByName // ignore: cast_nullable_to_non_nullable
as String,createdAt: freezed == createdAt ? _self.createdAt : createdAt // ignore: cast_nullable_to_non_nullable
as DateTime?,clientCreatedAt: null == clientCreatedAt ? _self.clientCreatedAt : clientCreatedAt // ignore: cast_nullable_to_non_nullable
as DateTime,deviceId: null == deviceId ? _self.deviceId : deviceId // ignore: cast_nullable_to_non_nullable
as String,schemaVersion: null == schemaVersion ? _self.schemaVersion : schemaVersion // ignore: cast_nullable_to_non_nullable
as int,
  ));
}


}

// dart format on
