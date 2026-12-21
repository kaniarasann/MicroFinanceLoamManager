import 'package:freezed_annotation/freezed_annotation.dart';

part 'vault_account.freezed.dart';
part 'vault_account.g.dart';

/// Cash (exactly one, id `cash`) or a named bank account. Stored as the
/// Dart name.
@JsonEnum()
enum VaultAccountKind { cash, bank }

/// `companies/{cid}/vaultAccounts/{accountId}` (Section 2, Data Models).
/// Owner only. The Cash account has the fixed id `cash`; banks use uuid
/// v4 ids. Never deleted: a bank with a ₹0 balance may be [archived].
@freezed
abstract class VaultAccount with _$VaultAccount {
  // Freezed copies this onto the generated class.
  // ignore: invalid_annotation_target
  @JsonSerializable(includeIfNull: false)
  const factory VaultAccount({
    @JsonKey(includeToJson: false) required String id,
    required VaultAccountKind kind,

    /// 1–40 characters, unique within the company ignoring case.
    required String name,
    required String nameLower,

    /// Optional last 4 digits of the bank account number.
    String? last4,

    /// Banks only: hidden from pickers, never deleted.
    @Default(false) bool archived,
    required String activityId,
    required String recordedBy,
    required String recordedByName,

    /// Server timestamp; `null` while the write is pending (offline).
    DateTime? recordedAt,
    required DateTime clientRecordedAt,
    required String deviceId,
    DateTime? updatedAt,
    String? updatedBy,
    @Default(1) int schemaVersion,
  }) = _VaultAccount;

  const VaultAccount._();

  bool get isCash => kind == VaultAccountKind.cash;

  factory VaultAccount.fromJson(Map<String, dynamic> json) =>
      _$VaultAccountFromJson(json);
}
