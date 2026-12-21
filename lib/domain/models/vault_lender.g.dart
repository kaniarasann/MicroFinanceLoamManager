// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_lender.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_LenderRate _$LenderRateFromJson(Map<String, dynamic> json) => _LenderRate(
  from: const CivilDateConverter().fromJson(json['from'] as String),
  rateBps: (json['rateBps'] as num).toInt(),
);

Map<String, dynamic> _$LenderRateToJson(_LenderRate instance) =>
    <String, dynamic>{
      'from': const CivilDateConverter().toJson(instance.from),
      'rateBps': instance.rateBps,
    };

_VaultLender _$VaultLenderFromJson(Map<String, dynamic> json) => _VaultLender(
  id: json['id'] as String,
  name: json['name'] as String,
  nameLower: json['nameLower'] as String,
  phoneE164: json['phoneE164'] as String?,
  interestType: $enumDecode(_$LenderInterestTypeEnumMap, json['interestType']),
  dueDay: (json['dueDay'] as num).toInt(),
  rates: (json['rates'] as List<dynamic>)
      .map((e) => LenderRate.fromJson(e as Map<String, dynamic>))
      .toList(),
  openingPrincipal: json['openingPrincipalPaise'] == null
      ? Money.zero
      : const MoneyPaiseConverter().fromJson(
          (json['openingPrincipalPaise'] as num).toInt(),
        ),
  openingOriginal: json['openingOriginalPaise'] == null
      ? Money.zero
      : const MoneyPaiseConverter().fromJson(
          (json['openingOriginalPaise'] as num).toInt(),
        ),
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

Map<String, dynamic> _$VaultLenderToJson(_VaultLender instance) =>
    <String, dynamic>{
      'name': instance.name,
      'nameLower': instance.nameLower,
      'phoneE164': ?instance.phoneE164,
      'interestType': _$LenderInterestTypeEnumMap[instance.interestType]!,
      'dueDay': instance.dueDay,
      'rates': instance.rates.map((e) => e.toJson()).toList(),
      'openingPrincipalPaise': const MoneyPaiseConverter().toJson(
        instance.openingPrincipal,
      ),
      'openingOriginalPaise': const MoneyPaiseConverter().toJson(
        instance.openingOriginal,
      ),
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

const _$LenderInterestTypeEnumMap = {
  LenderInterestType.monthlyOnOutstanding: 'monthlyOnOutstanding',
  LenderInterestType.flatOnOriginal: 'flatOnOriginal',
};
