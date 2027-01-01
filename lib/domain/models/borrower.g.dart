// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'borrower.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Borrower _$BorrowerFromJson(Map<String, dynamic> json) => _Borrower(
  id: json['id'] as String,
  name: json['name'] as String,
  nameLower: json['nameLower'] as String,
  phoneE164: json['phoneE164'] as String,
  locality: json['locality'] as String?,
  notes: json['notes'] as String?,
  archived: json['archived'] as bool? ?? false,
  location: json['location'] == null
      ? null
      : BorrowerLocation.fromJson(json['location'] as Map<String, dynamic>),
  officeAddress: json['officeAddress'] as String?,
  officeLocation: json['officeLocation'] == null
      ? null
      : BorrowerLocation.fromJson(
          json['officeLocation'] as Map<String, dynamic>,
        ),
  otherAddress: json['otherAddress'] as String?,
  primaryPlace: $enumDecodeNullable(_$PlaceKindEnumMap, json['primaryPlace']),
  otherPhones: (json['otherPhones'] as List<dynamic>?)
      ?.map((e) => BorrowerPhone.fromJson(e as Map<String, dynamic>))
      .toList(),
  createdBy: json['createdBy'] as String,
  createdAt: DateTime.parse(json['createdAt'] as String),
  updatedAt: DateTime.parse(json['updatedAt'] as String),
  schemaVersion: (json['schemaVersion'] as num?)?.toInt() ?? 1,
);

Map<String, dynamic> _$BorrowerToJson(_Borrower instance) => <String, dynamic>{
  'name': instance.name,
  'nameLower': instance.nameLower,
  'phoneE164': instance.phoneE164,
  'locality': instance.locality,
  'notes': instance.notes,
  'archived': instance.archived,
  'location': ?instance.location?.toJson(),
  'officeAddress': ?instance.officeAddress,
  'officeLocation': ?instance.officeLocation?.toJson(),
  'otherAddress': ?instance.otherAddress,
  'primaryPlace': ?_$PlaceKindEnumMap[instance.primaryPlace],
  'otherPhones': ?instance.otherPhones?.map((e) => e.toJson()).toList(),
  'createdBy': instance.createdBy,
  'createdAt': instance.createdAt.toIso8601String(),
  'updatedAt': instance.updatedAt.toIso8601String(),
  'schemaVersion': instance.schemaVersion,
};

const _$PlaceKindEnumMap = {
  PlaceKind.office: 'office',
  PlaceKind.home: 'home',
  PlaceKind.other: 'other',
};
