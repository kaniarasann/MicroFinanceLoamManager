import 'package:freezed_annotation/freezed_annotation.dart';

import '../../core/money/money.dart';
import 'enums.dart';
import 'json_converters.dart';

part 'activity_event.freezed.dart';
part 'activity_event.g.dart';

/// What a `companies/{cid}/activity` entry records (Section 2 addendum
/// 2026-11-30, §1). Stored as the Dart name (lowerCamel).
@JsonEnum()
enum ActivityType {
  // loans
  loanCreated,
  loanOnboarded,
  loanRolledOver,
  loanCancelled,

  /// The owner named or renamed a loan (`changes`: Name before → after).
  loanRenamed,
  // money
  paymentRecorded,
  paymentReversed,
  waiverRecorded,
  openingBalanceReversed,
  onboardingRepaired,
  // borrowers & schedule
  borrowerAdded,
  borrowerEdited,
  borrowerArchived,
  installmentRescheduled,
  // team & company
  companyCreated,
  memberJoined,
  memberRoleChanged,
  memberRemoved,
  memberLeft,
  inviteSent,
  inviteRevoked,
  companySettingsChanged,
  // attachments & borrower location (Sprint 10)
  attachmentAdded,
  attachmentRemoved,
  borrowerLocationSet,
  // interest loans: owner actions (Sprint 11). A reversal of an action
  // writes the same type with `meta.reversal: true`.
  interestRateChanged,
  interestWaived,
  interestCapitalised,
  interestDeferred,
  // promise to pay (Sprint 12): any member. A withdrawal is its own type.
  promiseRecorded,
  promiseWithdrawn,

  /// One payment split across several of a borrower's loans (any member):
  /// one entry on the borrower; `meta.parts` lists each loan's share.
  combinedPaymentRecorded,

  // Vault (2026-12-17 run): owner only, primary category money.
  /// The Vault was set up (settings, Cash + banks, opening capital).
  vaultSetUp,

  /// The Vault start date moved (`changes`: Start date before → after).
  vaultStartChanged,
  vaultAccountAdded,
  vaultAccountEdited,
  vaultAccountArchived,
  vaultDefaultBankChanged,

  /// A Vault entry (`meta.entryType`, `meta.accountId`); also "Correct
  /// opening capital" (a reversal + a new opening entry, one action).
  vaultEntryRecorded,
  vaultTransferRecorded,
  vaultEntryReversed,
  lenderAdded,
  lenderEdited,
  vaultCategoryAdded;

  /// The fixed primary category (the rules check `categories[0]`).
  ActivityCategory get primaryCategory => switch (this) {
    loanCreated ||
    loanOnboarded ||
    loanRolledOver ||
    loanCancelled ||
    loanRenamed => ActivityCategory.loans,
    paymentRecorded ||
    paymentReversed ||
    waiverRecorded ||
    openingBalanceReversed ||
    onboardingRepaired ||
    attachmentAdded ||
    attachmentRemoved ||
    interestRateChanged ||
    interestWaived ||
    interestCapitalised ||
    interestDeferred ||
    promiseRecorded ||
    promiseWithdrawn ||
    combinedPaymentRecorded ||
    vaultSetUp ||
    vaultStartChanged ||
    vaultAccountAdded ||
    vaultAccountEdited ||
    vaultAccountArchived ||
    vaultDefaultBankChanged ||
    vaultEntryRecorded ||
    vaultTransferRecorded ||
    vaultEntryReversed ||
    lenderAdded ||
    lenderEdited ||
    vaultCategoryAdded => ActivityCategory.money,
    borrowerAdded ||
    borrowerEdited ||
    borrowerArchived ||
    installmentRescheduled ||
    borrowerLocationSet => ActivityCategory.borrowers,
    companyCreated ||
    memberJoined ||
    memberRoleChanged ||
    memberRemoved ||
    memberLeft ||
    inviteSent ||
    inviteRevoked ||
    companySettingsChanged => ActivityCategory.team,
  };

  /// Types a collector may write (the rules allow every other type to
  /// owners only, except the self-service team events).
  bool get anyMember =>
      this == paymentRecorded ||
      this == installmentRescheduled ||
      this == attachmentAdded ||
      this == borrowerLocationSet ||
      this == promiseRecorded ||
      this == promiseWithdrawn ||
      this == combinedPaymentRecorded;
}

/// Feed filter groups. The first entry of `categories` is the primary one.
@JsonEnum()
enum ActivityCategory { loans, money, borrowers, team }

/// What an entry links to.
@JsonEnum()
enum ActivitySubjectKind {
  contract,
  borrower,
  installment,
  member,
  invite,
  company,

  /// The Vault (set-up, start date, accounts, entries, categories).
  vault,

  /// A capital lender (Vault).
  lender,
}

/// One edited field, as pre-formatted display strings (≤ 120 chars).
@freezed
abstract class ActivityChange with _$ActivityChange {
  const factory ActivityChange({
    required String field,
    String? before,
    String? after,
  }) = _ActivityChange;

  factory ActivityChange.fromJson(Map<String, dynamic> json) =>
      _$ActivityChangeFromJson(json);
}

/// Who did it, as stamped on the entry at write time.
final class ActivityActor {
  const ActivityActor({
    required this.uid,
    required this.name,
    required this.role,
    required this.deviceId,
  });

  final String uid;
  final String name;
  final Role role;
  final String deviceId;
}

/// `companies/{cid}/activity/{activityId}`: append-only, immutable, written
/// only in the same batch / transaction as the action it records.
@freezed
abstract class ActivityEvent with _$ActivityEvent {
  const factory ActivityEvent({
    @JsonKey(includeToJson: false) required String id,
    required ActivityType type,

    /// 1–2 items; the first is [ActivityType.primaryCategory].
    required List<ActivityCategory> categories,
    required String actorUid,
    required String actorName,
    required Role actorRole,

    /// Client time of the action (the feed orders by it).
    required DateTime occurredAt,

    /// Server time (`serverTimestamp()`); null while the write is pending.
    DateTime? recordedAt,
    required String deviceId,
    required ActivitySubjectKind subjectKind,
    required String subjectId,
    required String subjectLabel,
    String? contractId,
    String? borrowerId,
    int? loanNo,
    @NullableMoneyPaiseConverter() @JsonKey(name: 'amountPaise') Money? amount,
    PaymentMode? mode,
    String? reason,
    List<ActivityChange>? changes,

    /// Type-specific scalar extras (≤ 12 keys).
    Map<String, dynamic>? meta,
    @Default(1) int schemaVersion,
  }) = _ActivityEvent;

  factory ActivityEvent.fromJson(Map<String, dynamic> json) =>
      _$ActivityEventFromJson(json);
}
