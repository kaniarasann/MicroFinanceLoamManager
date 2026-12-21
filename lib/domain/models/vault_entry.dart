import 'package:freezed_annotation/freezed_annotation.dart';

import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import 'json_converters.dart';

part 'vault_entry.freezed.dart';
part 'vault_entry.g.dart';

/// What a Vault entry records. Stored as the Dart name (lowerCamel).
@JsonEnum()
enum VaultEntryType {
  /// + at set-up (or "Correct opening capital"); always treated as dated at
  /// the current Vault start.
  openingCapital,

  /// + owner capital.
  capitalAdded,

  /// + money from a capital lender.
  lenderReceived,

  /// − principal repaid to a capital lender.
  lenderPrincipalRepaid,

  /// − interest paid to a capital lender.
  lenderInterestPaid,

  /// − owner withdrawal.
  withdrawal,

  /// − business expense (needs a category).
  expense,

  /// − from [VaultEntry.accountId], + to [VaultEntry.toAccountId].
  transfer,

  /// Cancels [VaultEntry.reversesEntryId] on its own date.
  reversal;

  /// The three types that name a [VaultEntry.lenderId].
  bool get isLender =>
      this == lenderReceived ||
      this == lenderPrincipalRepaid ||
      this == lenderInterestPaid;
}

/// `companies/{cid}/vaultEntries/{entryId}` (Section 2, Data Models). Owner
/// only, create only: never updated or deleted. A correction is a
/// [VaultEntryType.reversal] with the id `rev-<originalId>`
/// ([reversalIdFor]); every other entry has a client uuid v4 id.
///
/// Unset optional fields are omitted from the written doc (not stored as
/// null), so each type carries only the keys the rules expect.
@freezed
abstract class VaultEntry with _$VaultEntry {
  // Freezed copies this onto the generated class.
  // ignore: invalid_annotation_target
  @JsonSerializable(includeIfNull: false)
  const factory VaultEntry({
    @JsonKey(includeToJson: false) required String id,
    required VaultEntryType type,

    /// > 0.
    @MoneyPaiseConverter() @JsonKey(name: 'amountPaise') required Money amount,

    /// IST civil date (≥ the Vault start).
    @CivilDateConverter() required CivilDate on,

    /// The account the money moves in; a transfer's source.
    required String accountId,

    /// Transfer only: the destination account.
    String? toAccountId,

    /// Required for the three lender types.
    String? lenderId,

    /// Required for an expense: a preset id or a `vaultCategories` id.
    String? categoryId,

    /// ≤ 200 characters.
    String? note,

    /// Reversal only: the entry it cancels.
    String? reversesEntryId,

    /// Reversal only, 1–200 characters.
    String? reason,

    /// The `activity` entry written in the same batch.
    required String activityId,
    required String recordedBy,
    required String recordedByName,

    /// Server timestamp; `null` while the write is pending (offline).
    DateTime? recordedAt,
    required DateTime clientRecordedAt,
    required String deviceId,
    @Default(1) int schemaVersion,
  }) = _VaultEntry;

  const VaultEntry._();

  bool get isReversal => type == VaultEntryType.reversal;

  /// [recordedAt], falling back to [clientRecordedAt] while pending.
  DateTime get effectiveRecordedAt => recordedAt ?? clientRecordedAt;

  factory VaultEntry.fromJson(Map<String, dynamic> json) =>
      _$VaultEntryFromJson(json);
}

/// The deterministic doc id of the reversal of [originalId]. A second
/// reversal of the same entry is a `set` on an existing doc, which the
/// rules deny, so an entry is reversed at most once even offline.
String reversalIdFor(String originalId) => 'rev-$originalId';
