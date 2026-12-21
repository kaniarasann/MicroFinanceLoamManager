// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_category.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_VaultCategory _$VaultCategoryFromJson(Map<String, dynamic> json) =>
    _VaultCategory(
      id: json['id'] as String,
      name: json['name'] as String,
      nameLower: json['nameLower'] as String,
      activityId: json['activityId'] as String,
      recordedBy: json['recordedBy'] as String,
      recordedByName: json['recordedByName'] as String,
      recordedAt: json['recordedAt'] == null
          ? null
          : DateTime.parse(json['recordedAt'] as String),
      clientRecordedAt: DateTime.parse(json['clientRecordedAt'] as String),
      deviceId: json['deviceId'] as String,
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
    );

Map<String, dynamic> _$VaultCategoryToJson(_VaultCategory instance) =>
    <String, dynamic>{
      'name': instance.name,
      'nameLower': instance.nameLower,
      'activityId': instance.activityId,
      'recordedBy': instance.recordedBy,
      'recordedByName': instance.recordedByName,
      'recordedAt': ?instance.recordedAt?.toIso8601String(),
      'clientRecordedAt': instance.clientRecordedAt.toIso8601String(),
      'deviceId': instance.deviceId,
      'schemaVersion': instance.schemaVersion,
    };
