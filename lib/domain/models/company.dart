import 'package:freezed_annotation/freezed_annotation.dart';

part 'company.freezed.dart';
part 'company.g.dart';

/// `companies/{companyId}`.
@freezed
abstract class Company with _$Company {
  const factory Company({
    @JsonKey(includeToJson: false) required String id,
    required String name,
    required String nameLower,
    String? city,
    String? phoneE164,
    required List<String> ownerUids,

    /// Display counter, only ever `increment(1)`-ed per contract.
    @Default(1) int nextLoanNo,

    /// True once the owner has set up the Vault (false → true once, never
    /// back). Read-only in the model: the Vault set-up batch writes it as a
    /// field update, so company create docs keep their shape.
    @JsonKey(includeToJson: false) @Default(false) bool vaultEnabled,

    /// The default bank `vaultAccounts` id. Collectors can read it (they
    /// stamp it on UPI / bank payments at save time) but never the Vault.
    /// Read-only in the model: written by Vault set-up / default change.
    @JsonKey(includeToJson: false) String? defaultBankAccountId,
    required String createdBy,
    required DateTime createdAt,
    @Default(1) int schemaVersion,
  }) = _Company;

  factory Company.fromJson(Map<String, dynamic> json) =>
      _$CompanyFromJson(json);
}
