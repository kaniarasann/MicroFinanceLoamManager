// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'promise.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Promise _$PromiseFromJson(Map<String, dynamic> json) => _Promise(
  id: json['id'] as String,
  type: $enumDecode(_$PromiseTypeEnumMap, json['type']),
  contractId: json['contractId'] as String,
  borrowerId: json['borrowerId'] as String,
  loanNo: (json['loanNo'] as num).toInt(),
  promisedOn: const NullableCivilDateConverter().fromJson(
    json['promisedOn'] as String?,
  ),
  amount: const NullableMoneyPaiseConverter().fromJson(
    (json['amountPaise'] as num?)?.toInt(),
  ),
  reasonCode: $enumDecodeNullable(_$PromiseReasonEnumMap, json['reasonCode']),
  reasonText: json['reasonText'] as String?,
  recordedOnDate: const CivilDateConverter().fromJson(
    json['recordedOnDate'] as String,
  ),
  withdrawsId: json['withdrawsId'] as String?,
  note: json['note'] as String?,
  activityId: json['activityId'] as String,
  recordedBy: json['recordedBy'] as String,
  recordedByName: json['recordedByName'] as String,
  recordedAt: json['recordedAt'] == null
      ? null
      : DateTime.parse(json['recordedAt'] as String),
  clientRecordedAt: DateTime.parse(json['clientRecordedAt'] as String),
  schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
);

Map<String, dynamic> _$PromiseToJson(_Promise instance) => <String, dynamic>{
  'type': _$PromiseTypeEnumMap[instance.type]!,
  'contractId': instance.contractId,
  'borrowerId': instance.borrowerId,
  'loanNo': instance.loanNo,
  'promisedOn': ?const NullableCivilDateConverter().toJson(instance.promisedOn),
  'amountPaise': ?const NullableMoneyPaiseConverter().toJson(instance.amount),
  'reasonCode': ?_$PromiseReasonEnumMap[instance.reasonCode],
  'reasonText': ?instance.reasonText,
  'recordedOnDate': const CivilDateConverter().toJson(instance.recordedOnDate),
  'withdrawsId': ?instance.withdrawsId,
  'note': ?instance.note,
  'activityId': instance.activityId,
  'recordedBy': instance.recordedBy,
  'recordedByName': instance.recordedByName,
  'recordedAt': ?instance.recordedAt?.toIso8601String(),
  'clientRecordedAt': instance.clientRecordedAt.toIso8601String(),
  'schemaVersion': instance.schemaVersion,
};

const _$PromiseTypeEnumMap = {
  PromiseType.promise: 'promise',
  PromiseType.withdrawal: 'withdrawal',
};

const _$PromiseReasonEnumMap = {
  PromiseReason.notHome: 'notHome',
  PromiseReason.paymentDelayed: 'paymentDelayed',
  PromiseReason.sickEmergency: 'sickEmergency',
  PromiseReason.travelling: 'travelling',
  PromiseReason.other: 'other',
};
