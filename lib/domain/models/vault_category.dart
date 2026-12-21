import 'package:freezed_annotation/freezed_annotation.dart';

part 'vault_category.freezed.dart';
part 'vault_category.g.dart';

/// `companies/{cid}/vaultCategories/{categoryId}` (Section 2, Data Models).
/// A custom expense category: owner only, immutable. The presets are code
/// constants (`presetExpenseCategories` in `domain/ledger/vault_accounts.dart`)
/// and are never stored.
@freezed
abstract class VaultCategory with _$VaultCategory {
  // Freezed copies this onto the generated class.
  // ignore: invalid_annotation_target
  @JsonSerializable(includeIfNull: false)
  const factory VaultCategory({
    @JsonKey(includeToJson: false) required String id,

    /// 1–30 characters, unique ignoring case (presets included).
    required String name,
    required String nameLower,
    required String activityId,
    required String recordedBy,
    required String recordedByName,

    /// Server timestamp; `null` while the write is pending (offline).
    DateTime? recordedAt,
    required DateTime clientRecordedAt,
    required String deviceId,
    @Default(1) int schemaVersion,
  }) = _VaultCategory;

  factory VaultCategory.fromJson(Map<String, dynamic> json) =>
      _$VaultCategoryFromJson(json);
}
