/// Pure builders for `activity` entries (Section 2 addendum 2026-11-30,
/// §1). One factory per [ActivityType]; every display string (labels,
/// before → after values) is pre-formatted and length-capped here, so the
/// feed never joins and the rules' size caps always hold.
library;

import '../../core/money/inr_format.dart';
import '../../core/money/money.dart';
import '../../core/time/civil_date.dart';
import '../models/models.dart';

/// Longest `subjectLabel` / `actorName` (rules: ≤ 80).
const int maxActivityLabel = 80;

/// Longest before / after value of one change.
const int maxActivityChangeValue = 120;

/// Longest `reason` (rules: ≤ 200).
const int maxActivityReason = 200;

/// Most changes on one entry (rules: ≤ 12).
const int maxActivityChanges = 12;

/// [value] capped at [max] Unicode code points (the rules' `size()` unit),
/// ending in "…" when cut.
String clipText(String value, int max) {
  final runes = value.runes;
  if (runes.length <= max) return value;
  return '${String.fromCharCodes(runes.take(max - 1))}…';
}

/// `Loan #04`.
String activityLoanNumber(int loanNo) =>
    'Loan #${loanNo.toString().padLeft(2, '0')}';

/// `Loan #24 · Meena S.` (≤ 80).
String activityContractLabel(int loanNo, String borrowerName) =>
    clipText('${activityLoanNumber(loanNo)} · $borrowerName', maxActivityLabel);

/// `Suresh (collector)` (≤ 80).
String activityMemberLabel(String name, Role role) =>
    clipText('$name (${role.name})', maxActivityLabel);

/// `Owner` / `Collector`.
String activityRoleLabel(Role role) => switch (role) {
  Role.owner => 'Owner',
  Role.collector => 'Collector',
};

/// `UPI` / `Cash` / `Bank`.
String activityModeLabel(PaymentMode mode) => switch (mode) {
  PaymentMode.upi => 'UPI',
  PaymentMode.cash => 'Cash',
  PaymentMode.bank => 'Bank',
};

/// `+919845012890` → `+91 98450 12890`; anything else unchanged.
String activityPhone(String e164) {
  if (!RegExp(r'^\+91[6-9]\d{9}$').hasMatch(e164)) return e164;
  final n = e164.substring(3);
  return '+91 ${n.substring(0, 5)} ${n.substring(5)}';
}

String? _blankToNull(String? v) {
  final t = v?.trim();
  return (t == null || t.isEmpty) ? null : t;
}

String? _clipChange(String? v) =>
    v == null ? null : clipText(v, maxActivityChangeValue);

/// One change, or null when [before] and [after] are equal (null and blank
/// count as equal).
ActivityChange? activityChange(String field, String? before, String? after) {
  final b = _blankToNull(before);
  final a = _blankToNull(after);
  if (b == a) return null;
  return ActivityChange(
    field: field,
    before: _clipChange(b),
    after: _clipChange(a),
  );
}

/// Before → after for a borrower edit: name, phone (formatted), locality,
/// notes. Empty when nothing changed (then nothing is written).
List<ActivityChange> borrowerDiff(Borrower before, Borrower after) =>
    <ActivityChange>[
      ?activityChange('Name', before.name, after.name),
      ?activityChange(
        'Phone',
        activityPhone(before.phoneE164),
        activityPhone(after.phoneE164),
      ),
      ?activityChange('Locality', before.locality, after.locality),
      ?activityChange('Notes', before.notes, after.notes),
    ];

/// Factories for every [ActivityType]. [id] is a client uuid v4; [now] is
/// the client time of the action (UTC).
abstract final class ActivityBuilder {
  static ActivityEvent _event({
    required String id,
    required ActivityType type,
    required ActivityActor actor,
    required DateTime now,
    required ActivitySubjectKind subjectKind,
    required String subjectId,
    required String subjectLabel,
    List<ActivityCategory> extraCategories = const <ActivityCategory>[],
    String? contractId,
    String? borrowerId,
    int? loanNo,
    Money? amount,
    PaymentMode? mode,
    String? reason,
    List<ActivityChange>? changes,
    Map<String, dynamic>? meta,
  }) {
    final r = _blankToNull(reason);
    return ActivityEvent(
      id: id,
      type: type,
      categories: <ActivityCategory>[type.primaryCategory, ...extraCategories],
      actorUid: actor.uid,
      actorName: clipText(actor.name, maxActivityLabel),
      actorRole: actor.role,
      occurredAt: now,
      deviceId: actor.deviceId,
      subjectKind: subjectKind,
      subjectId: subjectId,
      subjectLabel: clipText(subjectLabel, maxActivityLabel),
      contractId: contractId,
      borrowerId: borrowerId,
      loanNo: loanNo,
      amount: amount,
      mode: mode,
      reason: r == null ? null : clipText(r, maxActivityReason),
      changes: changes == null || changes.isEmpty
          ? null
          : changes.take(maxActivityChanges).toList(),
      meta: meta == null || meta.isEmpty ? null : meta,
    );
  }

  static ActivityEvent _onContract({
    required String id,
    required ActivityType type,
    required Contract contract,
    required ActivityActor actor,
    required DateTime now,
    List<ActivityCategory> extraCategories = const <ActivityCategory>[],
    Money? amount,
    PaymentMode? mode,
    String? reason,
    Map<String, dynamic>? meta,
  }) => _event(
    id: id,
    type: type,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.contract,
    subjectId: contract.id,
    subjectLabel: activityContractLabel(contract.loanNo, contract.borrowerName),
    extraCategories: extraCategories,
    contractId: contract.id,
    borrowerId: contract.borrowerId,
    loanNo: contract.loanNo,
    amount: amount,
    mode: mode,
    reason: reason,
    meta: meta,
  );

  // ------------------------------------------------------------- loans

  /// A new loan: the headline amount is the net disbursed.
  static ActivityEvent loanCreated({
    required String id,
    required Contract contract,
    required ActivityActor actor,
    required DateTime now,
  }) => _onContract(
    id: id,
    type: ActivityType.loanCreated,
    contract: contract,
    actor: actor,
    now: now,
    amount: contract.netDisbursed,
    meta: <String, dynamic>{
      'sanctionedPaise': contract.sanctioned.paise,
      'disbursedOn': contract.disbursedOn.toString(),
    },
  );

  /// An onboarded existing loan: one summary entry for every batch.
  static ActivityEvent loanOnboarded({
    required String id,
    required Contract contract,
    required int paymentCount,
    required Money onboardedTotal,
    required ActivityActor actor,
    required DateTime now,
  }) => _onContract(
    id: id,
    type: ActivityType.loanOnboarded,
    contract: contract,
    actor: actor,
    now: now,
    amount: contract.netDisbursed,
    meta: <String, dynamic>{
      'paymentCount': paymentCount,
      'onboardedTotalPaise': onboardedTotal.paise,
      'disbursedOn': contract.disbursedOn.toString(),
    },
  );

  /// [old] rolled into [created]; the amount is the net cash handed over.
  static ActivityEvent loanRolledOver({
    required String id,
    required Contract old,
    required Contract created,
    required Money settled,
    required Money netCash,
    required ActivityActor actor,
    required DateTime now,
  }) => _onContract(
    id: id,
    type: ActivityType.loanRolledOver,
    contract: old,
    actor: actor,
    now: now,
    extraCategories: const <ActivityCategory>[ActivityCategory.money],
    amount: netCash,
    meta: <String, dynamic>{
      'newContractId': created.id,
      'newLoanNo': created.loanNo,
      'netCashPaise': netCash.paise,
      'settledPaise': settled.paise,
    },
  );

  static ActivityEvent loanCancelled({
    required String id,
    required Contract contract,
    required String reason,
    required ActivityActor actor,
    required DateTime now,
    int reversedCount = 0,
  }) => _onContract(
    id: id,
    type: ActivityType.loanCancelled,
    contract: contract,
    actor: actor,
    now: now,
    amount: contract.netDisbursed,
    reason: reason,
    meta: <String, dynamic>{
      'origin': contract.origin.name,
      if (reversedCount > 0) 'reversedCount': reversedCount,
    },
  );

  // ------------------------------------------------------------- money

  /// A payment; when it [closes] the loan the entry is also a loans event
  /// (`meta.closesLoan`), which is the "loan closed" entry.
  static ActivityEvent paymentRecorded({
    required String id,
    required Contract contract,
    required LedgerTransaction payment,
    required bool closes,
    required ActivityActor actor,
    required DateTime now,
  }) => _onContract(
    id: id,
    type: ActivityType.paymentRecorded,
    contract: contract,
    actor: actor,
    now: now,
    extraCategories: closes
        ? const <ActivityCategory>[ActivityCategory.loans]
        : const <ActivityCategory>[],
    amount: payment.amount,
    mode: payment.mode,
    meta: <String, dynamic>{
      'txId': payment.id,
      'paidOn': payment.paidOn.toString(),
      if (closes) 'closesLoan': true,
    },
  );

  /// A reversal of a payment or a waiver.
  static ActivityEvent paymentReversed({
    required String id,
    required Contract contract,
    required LedgerTransaction original,
    required LedgerTransaction reversal,
    required String reason,
    required bool reopens,
    required ActivityActor actor,
    required DateTime now,
  }) => _onContract(
    id: id,
    type: ActivityType.paymentReversed,
    contract: contract,
    actor: actor,
    now: now,
    amount: original.amount,
    mode: original.mode,
    reason: reason,
    meta: <String, dynamic>{
      'txId': reversal.id,
      'reversesTxId': original.id,
      'reversedType': original.type.name,
      'paidOn': original.paidOn.toString(),
      if (reopens) 'reopensLoan': true,
    },
  );

  /// Close with an early-closure waiver (closes the loan).
  static ActivityEvent waiverRecorded({
    required String id,
    required Contract contract,
    required Money waiver,
    required Money cash,
    required String reason,
    required ActivityActor actor,
    required DateTime now,
    PaymentMode? mode,
  }) => _onContract(
    id: id,
    type: ActivityType.waiverRecorded,
    contract: contract,
    actor: actor,
    now: now,
    extraCategories: const <ActivityCategory>[ActivityCategory.loans],
    amount: waiver,
    mode: cash.isPositive ? mode : null,
    reason: reason,
    meta: <String, dynamic>{'cashPaise': cash.paise, 'closesLoan': true},
  );

  static ActivityEvent openingBalanceReversed({
    required String id,
    required Contract contract,
    required Money total,
    required int count,
    required String reason,
    required ActivityActor actor,
    required DateTime now,
  }) => _onContract(
    id: id,
    type: ActivityType.openingBalanceReversed,
    contract: contract,
    actor: actor,
    now: now,
    amount: total,
    reason: reason,
    meta: <String, dynamic>{'reversedCount': count},
  );

  /// One missing onboarding payment added to a partly synced onboarding.
  static ActivityEvent onboardingRepaired({
    required String id,
    required Contract contract,
    required LedgerTransaction payment,
    required bool closes,
    required ActivityActor actor,
    required DateTime now,
  }) => _onContract(
    id: id,
    type: ActivityType.onboardingRepaired,
    contract: contract,
    actor: actor,
    now: now,
    extraCategories: closes
        ? const <ActivityCategory>[ActivityCategory.loans]
        : const <ActivityCategory>[],
    amount: payment.amount,
    mode: payment.mode,
    meta: <String, dynamic>{
      'txId': payment.id,
      'paidOn': payment.paidOn.toString(),
      if (closes) 'closesLoan': true,
    },
  );

  // ------------------------------------------------- borrowers & schedule

  static ActivityEvent _onBorrower({
    required String id,
    required ActivityType type,
    required Borrower borrower,
    required ActivityActor actor,
    required DateTime now,
    List<ActivityChange>? changes,
  }) => _event(
    id: id,
    type: type,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.borrower,
    subjectId: borrower.id,
    subjectLabel: borrower.name,
    borrowerId: borrower.id,
    changes: changes,
  );

  static ActivityEvent borrowerAdded({
    required String id,
    required Borrower borrower,
    required ActivityActor actor,
    required DateTime now,
  }) => _onBorrower(
    id: id,
    type: ActivityType.borrowerAdded,
    borrower: borrower,
    actor: actor,
    now: now,
  );

  /// Null when [borrowerDiff] is empty: an edit that changes nothing
  /// writes no entry.
  static ActivityEvent? borrowerEdited({
    required String id,
    required Borrower before,
    required Borrower after,
    required ActivityActor actor,
    required DateTime now,
  }) {
    final changes = borrowerDiff(before, after);
    if (changes.isEmpty) return null;
    return _onBorrower(
      id: id,
      type: ActivityType.borrowerEdited,
      borrower: after,
      actor: actor,
      now: now,
      changes: changes,
    );
  }

  static ActivityEvent borrowerArchived({
    required String id,
    required Borrower borrower,
    required ActivityActor actor,
    required DateTime now,
  }) => _onBorrower(
    id: id,
    type: ActivityType.borrowerArchived,
    borrower: borrower,
    actor: actor,
    now: now,
  );

  /// [amount] of installment [source] moved to [newDueDate].
  static ActivityEvent installmentRescheduled({
    required String id,
    required Installment source,
    required String newInstallmentId,
    required Money amount,
    required CivilDate newDueDate,
    required ActivityActor actor,
    required DateTime now,
  }) => _event(
    id: id,
    type: ActivityType.installmentRescheduled,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.installment,
    subjectId: source.id,
    subjectLabel: activityContractLabel(source.loanNo, source.borrowerName),
    contractId: source.contractId,
    borrowerId: source.borrowerId,
    loanNo: source.loanNo,
    amount: amount,
    changes: <ActivityChange>[
      ActivityChange(
        field: 'Due date',
        before: formatCivilDate(source.dueDate),
        after: formatCivilDate(newDueDate),
      ),
    ],
    meta: <String, dynamic>{
      'fromDate': source.dueDate.toString(),
      'toDate': newDueDate.toString(),
      'seq': source.seq,
      'toInstallmentId': newInstallmentId,
    },
  );

  // ------------------------------------------------------ team & company

  static ActivityEvent companyCreated({
    required String id,
    required String companyId,
    required String companyName,
    required ActivityActor actor,
    required DateTime now,
  }) => _event(
    id: id,
    type: ActivityType.companyCreated,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.company,
    subjectId: companyId,
    subjectLabel: companyName,
  );

  /// Owner renamed the company (`companySettingsChanged`, before → after).
  /// Null when the trimmed name did not change.
  static ActivityEvent? companyRenamed({
    required String id,
    required String companyId,
    required String before,
    required String after,
    required ActivityActor actor,
    required DateTime now,
  }) {
    final change = activityChange('Company name', before, after);
    if (change == null) return null;
    return _event(
      id: id,
      type: ActivityType.companySettingsChanged,
      actor: actor,
      now: now,
      subjectKind: ActivitySubjectKind.company,
      subjectId: companyId,
      subjectLabel: after.trim(),
      changes: <ActivityChange>[change],
      meta: const <String, dynamic>{'setting': 'name'},
    );
  }

  /// The invitee joined (written by them, inside the accept transaction).
  static ActivityEvent memberJoined({
    required String id,
    required String inviteCode,
    required ActivityActor actor,
    required DateTime now,
  }) => _event(
    id: id,
    type: ActivityType.memberJoined,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.member,
    subjectId: actor.uid,
    subjectLabel: activityMemberLabel(actor.name, actor.role),
    meta: <String, dynamic>{'role': actor.role.name, 'inviteCode': inviteCode},
  );

  static ActivityEvent memberRoleChanged({
    required String id,
    required Member member,
    required Role newRole,
    required ActivityActor actor,
    required DateTime now,
  }) => _event(
    id: id,
    type: ActivityType.memberRoleChanged,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.member,
    subjectId: member.uid,
    subjectLabel: activityMemberLabel(member.displayName, newRole),
    changes: <ActivityChange>[
      ActivityChange(
        field: 'Role',
        before: activityRoleLabel(member.role),
        after: activityRoleLabel(newRole),
      ),
    ],
    meta: <String, dynamic>{'role': newRole.name},
  );

  static ActivityEvent memberRemoved({
    required String id,
    required String uid,
    required String displayName,
    required Role role,
    required ActivityActor actor,
    required DateTime now,
  }) => _event(
    id: id,
    type: ActivityType.memberRemoved,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.member,
    subjectId: uid,
    subjectLabel: activityMemberLabel(displayName, role),
    meta: <String, dynamic>{'role': role.name},
  );

  /// The actor left the company (account deletion).
  static ActivityEvent memberLeft({
    required String id,
    required ActivityActor actor,
    required DateTime now,
  }) => _event(
    id: id,
    type: ActivityType.memberLeft,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.member,
    subjectId: actor.uid,
    subjectLabel: activityMemberLabel(actor.name, actor.role),
    meta: <String, dynamic>{'role': actor.role.name},
  );

  static ActivityEvent inviteSent({
    required String id,
    required Invite invite,
    required ActivityActor actor,
    required DateTime now,
    bool resend = false,
  }) => _event(
    id: id,
    type: ActivityType.inviteSent,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.invite,
    subjectId: invite.id,
    subjectLabel: activityMemberLabel(invite.inviteeName, invite.role),
    meta: <String, dynamic>{
      'role': invite.role.name,
      'phone': activityPhone(invite.inviteePhoneE164),
      if (resend) 'resend': true,
    },
  );

  static ActivityEvent inviteRevoked({
    required String id,
    required Invite invite,
    required ActivityActor actor,
    required DateTime now,
  }) => _event(
    id: id,
    type: ActivityType.inviteRevoked,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.invite,
    subjectId: invite.id,
    subjectLabel: activityMemberLabel(invite.inviteeName, invite.role),
    meta: <String, dynamic>{'role': invite.role.name},
  );
}

/// One-line feed summary (tabular amounts are styled by the UI).
String activitySummary(ActivityEvent e) {
  final amount = e.amount == null ? '' : formatInr(e.amount!);
  final mode = e.mode == null ? '' : ' ${activityModeLabel(e.mode!)}';
  final closes = e.meta?['closesLoan'] == true;
  final label = e.subjectLabel;
  return switch (e.type) {
    ActivityType.loanCreated => 'Created $label · $amount disbursed',
    ActivityType.loanOnboarded => 'Onboarded $label · $amount disbursed',
    ActivityType.loanRolledOver =>
      'Rolled over $label into '
          '${activityLoanNumber((e.meta?['newLoanNo'] as int?) ?? 0)}'
          ' · $amount net cash',
    ActivityType.loanCancelled => 'Cancelled $label',
    ActivityType.paymentRecorded =>
      closes
          ? 'Recorded $amount$mode payment · $label closed'
          : 'Recorded $amount$mode payment on $label',
    ActivityType.paymentReversed => 'Reversed $amount$mode on $label',
    ActivityType.waiverRecorded => 'Waived $amount and closed $label',
    ActivityType.openingBalanceReversed =>
      'Reversed $amount opening balance on $label',
    ActivityType.onboardingRepaired =>
      'Added missing $amount onboarding payment on $label',
    ActivityType.borrowerAdded => 'Added borrower $label',
    ActivityType.borrowerEdited => 'Edited borrower $label',
    ActivityType.borrowerArchived => 'Archived borrower $label',
    ActivityType.installmentRescheduled =>
      'Rescheduled $amount on $label · '
          '${e.changes?.first.before} → ${e.changes?.first.after}',
    ActivityType.companyCreated => 'Registered $label',
    ActivityType.memberJoined => '$label joined',
    ActivityType.memberRoleChanged =>
      'Changed role of $label · '
          '${e.changes?.first.before} → ${e.changes?.first.after}',
    ActivityType.memberRemoved => 'Removed $label',
    ActivityType.memberLeft => '$label left the company',
    ActivityType.inviteSent =>
      e.meta?['resend'] == true
          ? 'Resent invite to $label'
          : 'Invited $label',
    ActivityType.inviteRevoked => 'Revoked invite for $label',
    ActivityType.companySettingsChanged =>
      'Renamed the company · '
          '${e.changes?.first.before} → ${e.changes?.first.after}',
  };
}
