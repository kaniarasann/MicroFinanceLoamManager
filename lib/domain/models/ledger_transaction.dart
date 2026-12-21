import 'package:freezed_annotation/freezed_annotation.dart';

import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import 'enums.dart';
import 'json_converters.dart';

part 'ledger_transaction.freezed.dart';
part 'ledger_transaction.g.dart';

/// `companies/{cid}/transactions/{txId}`. Append-only and immutable:
/// corrections are a new [TxType.reversal] doc.
@freezed
abstract class LedgerTransaction with _$LedgerTransaction {
  const factory LedgerTransaction({
    @JsonKey(includeToJson: false) required String id,
    required String contractId,
    required String borrowerId,
    required String borrowerName,
    required int loanNo,
    @Default(true) bool contractActive,
    required TxType type,

    /// ≥ 0; 0 only for a reschedule audit entry.
    @MoneyPaiseConverter() @JsonKey(name: 'amountPaise') required Money amount,
    @CivilDateConverter() required CivilDate paidOn,
    PaymentMode? mode,
    String? reference,
    String? note,
    String? reversesTxId,

    /// Rollover counterpart.
    String? relatedContractId,
    Map<String, dynamic>? rescheduleInfo,

    /// `onboarding` on the docs written by loan onboarding and on reversals
    /// of them. Immutable.
    @JsonKey(unknownEnumValue: TxOrigin.live)
    @Default(TxOrigin.live)
    TxOrigin origin,

    /// True on the payments an onboarding opening total was spread into.
    @Default(false) bool openingBalance,

    /// Shared by the payments of one combined payment (one amount split
    /// across a borrower's loans). Absent (not null) on every other
    /// transaction, so older write shapes are unchanged.
    @JsonKey(includeIfNull: false) String? groupId,

    /// Vault account the money moved in (`cash` or a `vaultAccounts` id).
    /// Stamped at creation on disbursement and payment txs only, once the
    /// Vault is set up; absent (not null) on every other transaction, so
    /// older write shapes are unchanged. A tx without it falls back by
    /// `resolveTxAccount` (`domain/ledger/vault_accounts.dart`).
    @JsonKey(includeIfNull: false) String? accountId,
    required String recordedBy,
    required String recordedByName,

    /// Server timestamp. `null` while the write is pending (offline); use
    /// [effectiveRecordedAt] for display and ordering.
    DateTime? recordedAt,
    required DateTime clientRecordedAt,
    required String deviceId,
    @Default(1) int schemaVersion,
  }) = _LedgerTransaction;

  const LedgerTransaction._();

  /// [recordedAt], falling back to [clientRecordedAt] while pending.
  DateTime get effectiveRecordedAt => recordedAt ?? clientRecordedAt;

  bool get isOnboarding => origin == TxOrigin.onboarding;

  factory LedgerTransaction.fromJson(Map<String, dynamic> json) =>
      _$LedgerTransactionFromJson(json);
}
