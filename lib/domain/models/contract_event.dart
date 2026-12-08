import 'package:freezed_annotation/freezed_annotation.dart';

import '../../core/time/civil_date.dart';
import 'json_converters.dart';

part 'contract_event.freezed.dart';
part 'contract_event.g.dart';

/// What an owner action on an interest loan records. Stored as the Dart
/// name (lowerCamel).
@JsonEnum()
enum ContractEventType {
  /// A new rate per period from [ContractEvent.effectiveFrom].
  rateChange,

  /// A period's unpaid interest is forgiven.
  interestWaive,

  /// A period's unpaid interest is added to the principal.
  interestCapitalise,

  /// A period's unpaid interest is payable only once principal is 0.
  interestDefer,

  /// Cancels the event [ContractEvent.reversesEventId].
  eventReversal;

  /// True for the three actions on one period's interest.
  bool get isPeriodAction =>
      this == interestWaive ||
      this == interestCapitalise ||
      this == interestDefer;
}

/// `companies/{cid}/contractEvents/{eventId}` (Section 2 addendum
/// 2026-12-03 (b), Data Models). Owner-only, append-only and immutable;
/// a correction is a new [ContractEventType.eventReversal] doc. The doc id
/// is a client uuid v4.
///
/// Unset optional fields are omitted from the written doc (not stored as
/// null), so each type carries only the keys the rules expect.
@freezed
abstract class ContractEvent with _$ContractEvent {
  // Freezed copies this onto the generated class.
  // ignore: invalid_annotation_target
  @JsonSerializable(includeIfNull: false)
  const factory ContractEvent({
    @JsonKey(includeToJson: false) required String id,
    required String contractId,
    required String borrowerId,
    required ContractEventType type,

    /// The period acted on (waive, capitalise, defer).
    @NullableCivilDateConverter() CivilDate? periodDueDate,

    /// First period due date the new rate applies to (rateChange).
    @NullableCivilDateConverter() CivilDate? effectiveFrom,

    /// rateChange: the rate before and after, in basis points.
    int? rateBpsBefore,
    int? rateBpsAfter,

    /// eventReversal: the id of the event it cancels.
    String? reversesEventId,

    /// ≤ 200 characters. Required for waive and for reversal.
    String? reason,

    /// ≤ 200 characters, optional.
    String? note,

    /// The `activity` entry written in the same batch (the rules check it
    /// exists after the batch with the matching type).
    required String activityId,
    required String recordedBy,
    required String recordedByName,

    /// Server timestamp; `null` while the write is pending (offline).
    DateTime? recordedAt,
    required DateTime clientRecordedAt,
    required String deviceId,
    @Default(1) int schemaVersion,
  }) = _ContractEvent;

  const ContractEvent._();

  /// [recordedAt], falling back to [clientRecordedAt] while pending.
  DateTime get effectiveRecordedAt => recordedAt ?? clientRecordedAt;

  factory ContractEvent.fromJson(Map<String, dynamic> json) =>
      _$ContractEventFromJson(json);
}
