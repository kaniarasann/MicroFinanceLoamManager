// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_settings.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_VaultSettings _$VaultSettingsFromJson(Map<String, dynamic> json) =>
    _VaultSettings(
      id: json['id'] as String? ?? 'main',
      startOn: const CivilDateConverter().fromJson(json['startOn'] as String),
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

Map<String, dynamic> _$VaultSettingsToJson(_VaultSettings instance) =>
    <String, dynamic>{
      'startOn': const CivilDateConverter().toJson(instance.startOn),
      'activityId': instance.activityId,
      'recordedBy': instance.recordedBy,
      'recordedByName': instance.recordedByName,
      'recordedAt': ?instance.recordedAt?.toIso8601String(),
      'clientRecordedAt': instance.clientRecordedAt.toIso8601String(),
      'deviceId': instance.deviceId,
      'schemaVersion': instance.schemaVersion,
    };
