import 'package:freezed_annotation/freezed_annotation.dart';

import '../../core/time/civil_date.dart';
import 'json_converters.dart';

part 'vault_settings.freezed.dart';
part 'vault_settings.g.dart';

/// `companies/{cid}/vaultSettings/main` (Section 2, Data Models). Owner
/// only. One doc per company; only [startOn] and the stamps change.
@freezed
abstract class VaultSettings with _$VaultSettings {
  // Freezed copies this onto the generated class.
  // ignore: invalid_annotation_target
  @JsonSerializable(includeIfNull: false)
  const factory VaultSettings({
    @JsonKey(includeToJson: false) @Default('main') String id,

    /// The Vault start (IST, ≤ today at set-up). Opening capital applies as
    /// at this date, and loan money dated before it never counts.
    @CivilDateConverter() required CivilDate startOn,

    /// The `activity` entry written in the same batch.
    required String activityId,
    required String recordedBy,
    required String recordedByName,

    /// Server timestamp; `null` while the write is pending (offline).
    DateTime? recordedAt,
    required DateTime clientRecordedAt,
    required String deviceId,
    @Default(1) int schemaVersion,
  }) = _VaultSettings;

  factory VaultSettings.fromJson(Map<String, dynamic> json) =>
      _$VaultSettingsFromJson(json);
}
