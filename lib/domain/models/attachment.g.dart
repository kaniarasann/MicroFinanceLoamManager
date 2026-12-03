// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'attachment.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Attachment _$AttachmentFromJson(Map<String, dynamic> json) => _Attachment(
  id: json['id'] as String,
  parentKind: $enumDecode(_$AttachmentParentKindEnumMap, json['parentKind']),
  parentId: json['parentId'] as String,
  contractId: json['contractId'] as String?,
  borrowerId: json['borrowerId'] as String,
  txId: json['txId'] as String?,
  kind: $enumDecode(_$AttachmentKindEnumMap, json['kind']),
  contentType: json['contentType'] as String,
  fileName: json['fileName'] as String,
  sizeBytes: (json['sizeBytes'] as num).toInt(),
  caption: json['caption'] as String?,
  storagePath: json['storagePath'] as String,
  status:
      $enumDecodeNullable(_$AttachmentStatusEnumMap, json['status']) ??
      AttachmentStatus.pending,
  uploadedAt: json['uploadedAt'] == null
      ? null
      : DateTime.parse(json['uploadedAt'] as String),
  removed: json['removed'] as bool? ?? false,
  removedBy: json['removedBy'] as String?,
  removedByName: json['removedByName'] as String?,
  removedAt: json['removedAt'] == null
      ? null
      : DateTime.parse(json['removedAt'] as String),
  removeReason: json['removeReason'] as String?,
  createdBy: json['createdBy'] as String,
  createdByName: json['createdByName'] as String,
  createdAt: json['createdAt'] == null
      ? null
      : DateTime.parse(json['createdAt'] as String),
  clientCreatedAt: DateTime.parse(json['clientCreatedAt'] as String),
  deviceId: json['deviceId'] as String,
  schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
);

Map<String, dynamic> _$AttachmentToJson(_Attachment instance) =>
    <String, dynamic>{
      'parentKind': _$AttachmentParentKindEnumMap[instance.parentKind]!,
      'parentId': instance.parentId,
      'contractId': ?instance.contractId,
      'borrowerId': instance.borrowerId,
      'txId': ?instance.txId,
      'kind': _$AttachmentKindEnumMap[instance.kind]!,
      'contentType': instance.contentType,
      'fileName': instance.fileName,
      'sizeBytes': instance.sizeBytes,
      'caption': ?instance.caption,
      'storagePath': instance.storagePath,
      'status': _$AttachmentStatusEnumMap[instance.status]!,
      'uploadedAt': ?instance.uploadedAt?.toIso8601String(),
      'removed': instance.removed,
      'removedBy': ?instance.removedBy,
      'removedByName': ?instance.removedByName,
      'removedAt': ?instance.removedAt?.toIso8601String(),
      'removeReason': ?instance.removeReason,
      'createdBy': instance.createdBy,
      'createdByName': instance.createdByName,
      'createdAt': ?instance.createdAt?.toIso8601String(),
      'clientCreatedAt': instance.clientCreatedAt.toIso8601String(),
      'deviceId': instance.deviceId,
      'schemaVersion': instance.schemaVersion,
    };

const _$AttachmentParentKindEnumMap = {
  AttachmentParentKind.transaction: 'transaction',
  AttachmentParentKind.contract: 'contract',
  AttachmentParentKind.borrower: 'borrower',
};

const _$AttachmentKindEnumMap = {
  AttachmentKind.image: 'image',
  AttachmentKind.pdf: 'pdf',
};

const _$AttachmentStatusEnumMap = {
  AttachmentStatus.pending: 'pending',
  AttachmentStatus.uploaded: 'uploaded',
};
