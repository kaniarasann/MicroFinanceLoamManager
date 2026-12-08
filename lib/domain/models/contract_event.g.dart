// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'contract_event.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ContractEvent _$ContractEventFromJson(Map<String, dynamic> json) =>
    _ContractEvent(
      id: json['id'] as String,
      contractId: json['contractId'] as String,
      borrowerId: json['borrowerId'] as String,
      type: $enumDecode(_$ContractEventTypeEnumMap, json['type']),
      periodDueDate: const NullableCivilDateConverter().fromJson(
        json['periodDueDate'] as String?,
      ),
      effectiveFrom: const NullableCivilDateConverter().fromJson(
        json['effectiveFrom'] as String?,
      ),
      rateBpsBefore: (json['rateBpsBefore'] as num?)?.toInt(),
      rateBpsAfter: (json['rateBpsAfter'] as num?)?.toInt(),
      reversesEventId: json['reversesEventId'] as String?,
      reason: json['reason'] as String?,
      note: json['note'] as String?,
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

Map<String, dynamic> _$ContractEventToJson(_ContractEvent instance) =>
    <String, dynamic>{
      'contractId': instance.contractId,
      'borrowerId': instance.borrowerId,
      'type': _$ContractEventTypeEnumMap[instance.type]!,
      'periodDueDate': ?const NullableCivilDateConverter().toJson(
        instance.periodDueDate,
      ),
      'effectiveFrom': ?const NullableCivilDateConverter().toJson(
        instance.effectiveFrom,
      ),
      'rateBpsBefore': ?instance.rateBpsBefore,
      'rateBpsAfter': ?instance.rateBpsAfter,
      'reversesEventId': ?instance.reversesEventId,
      'reason': ?instance.reason,
      'note': ?instance.note,
      'activityId': instance.activityId,
      'recordedBy': instance.recordedBy,
      'recordedByName': instance.recordedByName,
      'recordedAt': ?instance.recordedAt?.toIso8601String(),
      'clientRecordedAt': instance.clientRecordedAt.toIso8601String(),
      'deviceId': instance.deviceId,
      'schemaVersion': instance.schemaVersion,
    };

const _$ContractEventTypeEnumMap = {
  ContractEventType.rateChange: 'rateChange',
  ContractEventType.interestWaive: 'interestWaive',
  ContractEventType.interestCapitalise: 'interestCapitalise',
  ContractEventType.interestDefer: 'interestDefer',
  ContractEventType.eventReversal: 'eventReversal',
};
