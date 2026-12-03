// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'borrower_location.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_BorrowerLocation _$BorrowerLocationFromJson(Map<String, dynamic> json) =>
    _BorrowerLocation(
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      accuracyM: (json['accuracyM'] as num).toInt(),
      capturedAt: DateTime.parse(json['capturedAt'] as String),
      capturedBy: json['capturedBy'] as String,
      capturedByName: json['capturedByName'] as String,
    );

Map<String, dynamic> _$BorrowerLocationToJson(_BorrowerLocation instance) =>
    <String, dynamic>{
      'lat': instance.lat,
      'lng': instance.lng,
      'accuracyM': instance.accuracyM,
      'capturedAt': instance.capturedAt.toIso8601String(),
      'capturedBy': instance.capturedBy,
      'capturedByName': instance.capturedByName,
    };
