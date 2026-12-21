// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_account.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_VaultAccount _$VaultAccountFromJson(Map<String, dynamic> json) =>
    _VaultAccount(
      id: json['id'] as String,
      kind: $enumDecode(_$VaultAccountKindEnumMap, json['kind']),
      name: json['name'] as String,
      nameLower: json['nameLower'] as String,
      last4: json['last4'] as String?,
      archived: json['archived'] as bool? ?? false,
      activityId: json['activityId'] as String,
      recordedBy: json['recordedBy'] as String,
      recordedByName: json['recordedByName'] as String,
      recordedAt: json['recordedAt'] == null
          ? null
          : DateTime.parse(json['recordedAt'] as String),
      clientRecordedAt: DateTime.parse(json['clientRecordedAt'] as String),
      deviceId: json['deviceId'] as String,
      updatedAt: json['updatedAt'] == null
          ? null
          : DateTime.parse(json['updatedAt'] as String),
      updatedBy: json['updatedBy'] as String?,
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
    );

Map<String, dynamic> _$VaultAccountToJson(_VaultAccount instance) =>
    <String, dynamic>{
      'kind': _$VaultAccountKindEnumMap[instance.kind]!,
      'name': instance.name,
      'nameLower': instance.nameLower,
      'last4': ?instance.last4,
      'archived': instance.archived,
      'activityId': instance.activityId,
      'recordedBy': instance.recordedBy,
      'recordedByName': instance.recordedByName,
      'recordedAt': ?instance.recordedAt?.toIso8601String(),
      'clientRecordedAt': instance.clientRecordedAt.toIso8601String(),
      'deviceId': instance.deviceId,
      'updatedAt': ?instance.updatedAt?.toIso8601String(),
      'updatedBy': ?instance.updatedBy,
      'schemaVersion': instance.schemaVersion,
    };

const _$VaultAccountKindEnumMap = {
  VaultAccountKind.cash: 'cash',
  VaultAccountKind.bank: 'bank',
};
