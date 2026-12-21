// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_entry.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_VaultEntry _$VaultEntryFromJson(Map<String, dynamic> json) => _VaultEntry(
  id: json['id'] as String,
  type: $enumDecode(_$VaultEntryTypeEnumMap, json['type']),
  amount: const MoneyPaiseConverter().fromJson(
    (json['amountPaise'] as num).toInt(),
  ),
  on: const CivilDateConverter().fromJson(json['on'] as String),
  accountId: json['accountId'] as String,
  toAccountId: json['toAccountId'] as String?,
  lenderId: json['lenderId'] as String?,
  categoryId: json['categoryId'] as String?,
  note: json['note'] as String?,
  reversesEntryId: json['reversesEntryId'] as String?,
  reason: json['reason'] as String?,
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

Map<String, dynamic> _$VaultEntryToJson(_VaultEntry instance) =>
    <String, dynamic>{
      'type': _$VaultEntryTypeEnumMap[instance.type]!,
      'amountPaise': const MoneyPaiseConverter().toJson(instance.amount),
      'on': const CivilDateConverter().toJson(instance.on),
      'accountId': instance.accountId,
      'toAccountId': ?instance.toAccountId,
      'lenderId': ?instance.lenderId,
      'categoryId': ?instance.categoryId,
      'note': ?instance.note,
      'reversesEntryId': ?instance.reversesEntryId,
      'reason': ?instance.reason,
      'activityId': instance.activityId,
      'recordedBy': instance.recordedBy,
      'recordedByName': instance.recordedByName,
      'recordedAt': ?instance.recordedAt?.toIso8601String(),
      'clientRecordedAt': instance.clientRecordedAt.toIso8601String(),
      'deviceId': instance.deviceId,
      'schemaVersion': instance.schemaVersion,
    };

const _$VaultEntryTypeEnumMap = {
  VaultEntryType.openingCapital: 'openingCapital',
  VaultEntryType.capitalAdded: 'capitalAdded',
  VaultEntryType.lenderReceived: 'lenderReceived',
  VaultEntryType.lenderPrincipalRepaid: 'lenderPrincipalRepaid',
  VaultEntryType.lenderInterestPaid: 'lenderInterestPaid',
  VaultEntryType.withdrawal: 'withdrawal',
  VaultEntryType.expense: 'expense',
  VaultEntryType.transfer: 'transfer',
  VaultEntryType.reversal: 'reversal',
};
