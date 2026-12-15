import 'package:freezed_annotation/freezed_annotation.dart';

import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import 'json_converters.dart';

part 'promise.freezed.dart';
part 'promise.g.dart';

/// What a `promises` doc records. Stored as the Dart name (lowerCamel).
@JsonEnum()
enum PromiseType {
  /// A borrower's promise to pay [Promise.amount] by [Promise.promisedOn].
  promise,

  /// Withdraws the promise named by [Promise.withdrawsId].
  withdrawal,
}

/// Why the borrower could not pay on time (B-1 quick picks). Stored as the
/// Dart name (lowerCamel).
@JsonEnum()
enum PromiseReason {
  /// "Not at home".
  notHome,

  /// "Salary/payment delayed".
  paymentDelayed,

  /// "Sick / emergency".
  sickEmergency,

  /// "Travelling".
  travelling,

  /// Free text in [Promise.reasonText].
  other,
}

/// Derived state of one promise (B-5). Never stored: computed by
/// `promiseViewFor` in `domain/ledger/promise_overlay.dart`.
enum PromiseOutcome {
  /// today ≤ promisedOn and not yet kept.
  open,

  /// Net payments in [recordedOnDate, promisedOn] reached the amount.
  kept,

  /// The promised date passed without reaching the amount.
  broken,

  /// A withdrawal names it, or a newer open promise superseded it.
  withdrawn,
}

/// `companies/{cid}/promises/{promiseId}` (Section 2, Data Models). Any
/// member may create one; append-only and immutable. A withdrawal is a
/// second doc of [PromiseType.withdrawal]. The doc id is a client uuid v4.
///
/// Unset optional fields are omitted from the written doc (not stored as
/// null), so each type carries only the keys the rules expect.
@freezed
abstract class Promise with _$Promise {
  // Freezed copies this onto the generated class.
  // ignore: invalid_annotation_target
  @JsonSerializable(includeIfNull: false)
  const factory Promise({
    @JsonKey(includeToJson: false) required String id,
    required PromiseType type,
    required String contractId,
    required String borrowerId,
    required int loanNo,

    /// Promise only: the last day of the payment window (IST).
    @NullableCivilDateConverter() CivilDate? promisedOn,

    /// Promise only: > 0.
    @NullableMoneyPaiseConverter() @JsonKey(name: 'amountPaise') Money? amount,

    /// Promise only.
    PromiseReason? reasonCode,

    /// ≤ 200 characters. Required when [reasonCode] is
    /// [PromiseReason.other].
    String? reasonText,

    /// IST date it was recorded (from `ist_clock`): the first day of the
    /// "kept" payment window.
    @CivilDateConverter() required CivilDate recordedOnDate,

    /// Withdrawal only: the promise it withdraws.
    String? withdrawsId,

    /// Withdrawal only, ≤ 200 characters.
    String? note,

    /// The `activity` entry written in the same batch.
    required String activityId,
    required String recordedBy,
    required String recordedByName,

    /// Server timestamp; `null` while the write is pending (offline).
    DateTime? recordedAt,
    required DateTime clientRecordedAt,
    @Default(1) int schemaVersion,
  }) = _Promise;

  const Promise._();

  bool get isWithdrawal => type == PromiseType.withdrawal;

  /// [recordedAt], falling back to [clientRecordedAt] while pending.
  DateTime get effectiveRecordedAt => recordedAt ?? clientRecordedAt;

  factory Promise.fromJson(Map<String, dynamic> json) =>
      _$PromiseFromJson(json);
}
