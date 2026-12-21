import 'package:freezed_annotation/freezed_annotation.dart';

import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import 'json_converters.dart';

part 'vault_lender.freezed.dart';
part 'vault_lender.g.dart';

/// How a capital lender charges interest. Fixed at creation. Stored as the
/// Dart name (lowerCamel).
@JsonEnum()
enum LenderInterestType {
  /// Rate × the outstanding principal, prorated by day.
  monthlyOnOutstanding,

  /// Rate × the original amount (opening original + all money received)
  /// while any principal is outstanding.
  flatOnOriginal,
}

/// One step of a lender's rate schedule: [rateBps] (hundredths of a percent
/// per month, 1–1000) applies to periods starting on or after [from].
@freezed
abstract class LenderRate with _$LenderRate {
  const factory LenderRate({
    @CivilDateConverter() required CivilDate from,
    required int rateBps,
  }) = _LenderRate;

  factory LenderRate.fromJson(Map<String, dynamic> json) =>
      _$LenderRateFromJson(json);
}

/// `companies/{cid}/vaultLenders/{lenderId}` (Section 2, Data Models). Owner
/// only. [interestType] and [dueDay] are fixed at creation; [rates] is
/// append-only.
@freezed
abstract class VaultLender with _$VaultLender {
  // Freezed copies this onto the generated class.
  // ignore: invalid_annotation_target
  @JsonSerializable(includeIfNull: false)
  const factory VaultLender({
    @JsonKey(includeToJson: false) required String id,

    /// 1–60 characters.
    required String name,
    required String nameLower,

    /// `+91` E.164.
    String? phoneE164,
    required LenderInterestType interestType,

    /// 1–31, clamped to the month length.
    required int dueDay,

    /// 1–60 steps, oldest first.
    required List<LenderRate> rates,

    /// Outstanding principal as at the Vault start (no cash effect).
    @MoneyPaiseConverter()
    @JsonKey(name: 'openingPrincipalPaise')
    @Default(Money.zero)
    Money openingPrincipal,

    /// Flat lenders: the original amount behind [openingPrincipal]
    /// (≥ it).
    @MoneyPaiseConverter()
    @JsonKey(name: 'openingOriginalPaise')
    @Default(Money.zero)
    Money openingOriginal,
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
  }) = _VaultLender;

  factory VaultLender.fromJson(Map<String, dynamic> json) =>
      _$VaultLenderFromJson(json);
}
