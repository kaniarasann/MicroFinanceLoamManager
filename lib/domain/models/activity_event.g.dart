// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'activity_event.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ActivityChange _$ActivityChangeFromJson(Map<String, dynamic> json) =>
    _ActivityChange(
      field: json['field'] as String,
      before: json['before'] as String?,
      after: json['after'] as String?,
    );

Map<String, dynamic> _$ActivityChangeToJson(_ActivityChange instance) =>
    <String, dynamic>{
      'field': instance.field,
      'before': instance.before,
      'after': instance.after,
    };

_ActivityEvent _$ActivityEventFromJson(Map<String, dynamic> json) =>
    _ActivityEvent(
      id: json['id'] as String,
      type: $enumDecode(_$ActivityTypeEnumMap, json['type']),
      categories: (json['categories'] as List<dynamic>)
          .map((e) => $enumDecode(_$ActivityCategoryEnumMap, e))
          .toList(),
      actorUid: json['actorUid'] as String,
      actorName: json['actorName'] as String,
      actorRole: $enumDecode(_$RoleEnumMap, json['actorRole']),
      occurredAt: DateTime.parse(json['occurredAt'] as String),
      recordedAt: json['recordedAt'] == null
          ? null
          : DateTime.parse(json['recordedAt'] as String),
      deviceId: json['deviceId'] as String,
      subjectKind: $enumDecode(
        _$ActivitySubjectKindEnumMap,
        json['subjectKind'],
      ),
      subjectId: json['subjectId'] as String,
      subjectLabel: json['subjectLabel'] as String,
      contractId: json['contractId'] as String?,
      borrowerId: json['borrowerId'] as String?,
      loanNo: (json['loanNo'] as num?)?.toInt(),
      amount: const NullableMoneyPaiseConverter().fromJson(
        (json['amountPaise'] as num?)?.toInt(),
      ),
      mode: $enumDecodeNullable(_$PaymentModeEnumMap, json['mode']),
      reason: json['reason'] as String?,
      changes: (json['changes'] as List<dynamic>?)
          ?.map((e) => ActivityChange.fromJson(e as Map<String, dynamic>))
          .toList(),
      meta: json['meta'] as Map<String, dynamic>?,
      schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
    );

Map<String, dynamic> _$ActivityEventToJson(
  _ActivityEvent instance,
) => <String, dynamic>{
  'type': _$ActivityTypeEnumMap[instance.type]!,
  'categories': instance.categories
      .map((e) => _$ActivityCategoryEnumMap[e]!)
      .toList(),
  'actorUid': instance.actorUid,
  'actorName': instance.actorName,
  'actorRole': _$RoleEnumMap[instance.actorRole]!,
  'occurredAt': instance.occurredAt.toIso8601String(),
  'recordedAt': instance.recordedAt?.toIso8601String(),
  'deviceId': instance.deviceId,
  'subjectKind': _$ActivitySubjectKindEnumMap[instance.subjectKind]!,
  'subjectId': instance.subjectId,
  'subjectLabel': instance.subjectLabel,
  'contractId': instance.contractId,
  'borrowerId': instance.borrowerId,
  'loanNo': instance.loanNo,
  'amountPaise': const NullableMoneyPaiseConverter().toJson(instance.amount),
  'mode': _$PaymentModeEnumMap[instance.mode],
  'reason': instance.reason,
  'changes': instance.changes?.map((e) => e.toJson()).toList(),
  'meta': instance.meta,
  'schemaVersion': instance.schemaVersion,
};

const _$ActivityTypeEnumMap = {
  ActivityType.loanCreated: 'loanCreated',
  ActivityType.loanOnboarded: 'loanOnboarded',
  ActivityType.loanRolledOver: 'loanRolledOver',
  ActivityType.loanCancelled: 'loanCancelled',
  ActivityType.loanRenamed: 'loanRenamed',
  ActivityType.paymentRecorded: 'paymentRecorded',
  ActivityType.paymentReversed: 'paymentReversed',
  ActivityType.waiverRecorded: 'waiverRecorded',
  ActivityType.openingBalanceReversed: 'openingBalanceReversed',
  ActivityType.onboardingRepaired: 'onboardingRepaired',
  ActivityType.borrowerAdded: 'borrowerAdded',
  ActivityType.borrowerEdited: 'borrowerEdited',
  ActivityType.borrowerArchived: 'borrowerArchived',
  ActivityType.installmentRescheduled: 'installmentRescheduled',
  ActivityType.companyCreated: 'companyCreated',
  ActivityType.memberJoined: 'memberJoined',
  ActivityType.memberRoleChanged: 'memberRoleChanged',
  ActivityType.memberRemoved: 'memberRemoved',
  ActivityType.memberLeft: 'memberLeft',
  ActivityType.inviteSent: 'inviteSent',
  ActivityType.inviteRevoked: 'inviteRevoked',
  ActivityType.companySettingsChanged: 'companySettingsChanged',
  ActivityType.attachmentAdded: 'attachmentAdded',
  ActivityType.attachmentRemoved: 'attachmentRemoved',
  ActivityType.borrowerLocationSet: 'borrowerLocationSet',
  ActivityType.interestRateChanged: 'interestRateChanged',
  ActivityType.interestWaived: 'interestWaived',
  ActivityType.interestCapitalised: 'interestCapitalised',
  ActivityType.interestDeferred: 'interestDeferred',
  ActivityType.promiseRecorded: 'promiseRecorded',
  ActivityType.promiseWithdrawn: 'promiseWithdrawn',
  ActivityType.combinedPaymentRecorded: 'combinedPaymentRecorded',
  ActivityType.vaultSetUp: 'vaultSetUp',
  ActivityType.vaultStartChanged: 'vaultStartChanged',
  ActivityType.vaultAccountAdded: 'vaultAccountAdded',
  ActivityType.vaultAccountEdited: 'vaultAccountEdited',
  ActivityType.vaultAccountArchived: 'vaultAccountArchived',
  ActivityType.vaultDefaultBankChanged: 'vaultDefaultBankChanged',
  ActivityType.vaultEntryRecorded: 'vaultEntryRecorded',
  ActivityType.vaultTransferRecorded: 'vaultTransferRecorded',
  ActivityType.vaultEntryReversed: 'vaultEntryReversed',
  ActivityType.lenderAdded: 'lenderAdded',
  ActivityType.lenderEdited: 'lenderEdited',
  ActivityType.vaultCategoryAdded: 'vaultCategoryAdded',
};

const _$ActivityCategoryEnumMap = {
  ActivityCategory.loans: 'loans',
  ActivityCategory.money: 'money',
  ActivityCategory.borrowers: 'borrowers',
  ActivityCategory.team: 'team',
};

const _$RoleEnumMap = {Role.owner: 'owner', Role.collector: 'collector'};

const _$ActivitySubjectKindEnumMap = {
  ActivitySubjectKind.contract: 'contract',
  ActivitySubjectKind.borrower: 'borrower',
  ActivitySubjectKind.installment: 'installment',
  ActivitySubjectKind.member: 'member',
  ActivitySubjectKind.invite: 'invite',
  ActivitySubjectKind.company: 'company',
  ActivitySubjectKind.vault: 'vault',
  ActivitySubjectKind.lender: 'lender',
};

const _$PaymentModeEnumMap = {
  PaymentMode.upi: 'upi',
  PaymentMode.cash: 'cash',
  PaymentMode.bank: 'bank',
};
