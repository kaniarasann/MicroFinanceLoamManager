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

/// "Not at home" / "Salary/payment delayed" / … (B-1 quick picks).
String promiseReasonLabel(PromiseReason r) => switch (r) {
  PromiseReason.notHome => 'Not at home',
  PromiseReason.paymentDelayed => 'Salary/payment delayed',
  PromiseReason.sickEmergency => 'Sick / emergency',
  PromiseReason.travelling => 'Travelling',
  PromiseReason.other => 'Other',
};

/// `+919845012890` → `+91 98450 12890`; anything else unchanged.
String activityPhone(String e164) {
  if (!RegExp(r'^\+91[6-9]\d{9}$').hasMatch(e164)) return e164;
  final n = e164.substring(3);
  return '+91 ${n.substring(0, 5)} ${n.substring(5)}';
}

/// One loan's share in a `combinedPaymentRecorded` entry
/// (`meta.parts[i]`: `{contractId, loanNo, amountPaise, closes}`, plus
/// `interestPaise` / `principalPaise` / `deferredPaise` (when > 0) for an
/// interest-loan share, the same informational snapshot `paymentRecorded`
/// carries).
final class CombinedActivityPart {
  const CombinedActivityPart({
    required this.contractId,
    required this.loanNo,
    required this.amount,
    required this.closes,
    this.split,
  });

  final String contractId;
  final int loanNo;
  final Money amount;

  /// This share closed its loan.
  final bool closes;

  /// The engine's split of an interest-loan share (null for upfront).
  final InterestSplit? split;

  Map<String, dynamic> toMeta() => <String, dynamic>{
    'contractId': contractId,
    'loanNo': loanNo,
    'amountPaise': amount.paise,
    'closes': closes,
    ...?split?.meta,
  };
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

/// The [field] change ("Home location" by default, or "Office location")
/// between two borrower locations, as display
/// strings only (never raw coordinates):
/// - none → `set (±12 m)`;
/// - `set (±12 m)` → `updated (±8 m)`;
/// - `set (±12 m)` → `removed`.
///
/// Null when nothing changed.
ActivityChange? borrowerLocationChange(
  BorrowerLocation? before,
  BorrowerLocation? after, {
  String field = 'Home location',
}) {
  if (before == after) return null;
  if (before == null) {
    return ActivityChange(
      field: field,
      before: 'none',
      after: 'set (${after!.accuracyLabel})',
    );
  }
  return ActivityChange(
    field: field,
    before: 'set (${before.accuracyLabel})',
    after: after == null ? 'removed' : 'updated (${after.accuracyLabel})',
  );
}

/// Before → after for a borrower edit: name, phone (formatted), locality,
/// notes, places (addresses as text, GPS as accuracy only, the primary
/// place), other numbers. Empty when nothing changed (then
/// nothing is written).
List<ActivityChange> borrowerDiff(
  Borrower before,
  Borrower after,
) => <ActivityChange>[
  ?activityChange('Name', before.name, after.name),
  ?activityChange(
    'Phone',
    activityPhone(before.phoneE164),
    activityPhone(after.phoneE164),
  ),
  ?activityChange('Locality', before.locality, after.locality),
  ?activityChange('Notes', before.notes, after.notes),
  ?activityChange('Office address', before.officeAddress, after.officeAddress),
  ?borrowerLocationChange(
    before.officeLocation,
    after.officeLocation,
    field: 'Office location',
  ),
  ?borrowerLocationChange(before.location, after.location),
  ?activityChange('Other place', before.otherAddress, after.otherAddress),
  ?activityChange(
    'Primary place',
    before.primaryPlace?.label ?? 'None',
    after.primaryPlace?.label ?? 'None',
  ),
  ?activityChange(
    'Other numbers',
    otherPhonesLabel(before.otherPhones),
    otherPhonesLabel(after.otherPhones),
  ),
];

/// Extra numbers as activity text: `+91 98450 12890 (Shop), +91 …`, or
/// `None` when there are none.
String otherPhonesLabel(List<BorrowerPhone>? phones) {
  if (phones == null || phones.isEmpty) return 'None';
  return <String>[
    for (final p in phones)
      p.label == null || p.label!.trim().isEmpty
          ? activityPhone(p.e164)
          : '${activityPhone(p.e164)} (${p.label!.trim()})',
  ].join(', ');
}

/// `subjectId` of Vault-wide entries (set-up, start date): the settings
/// doc id.
const String vaultSubjectId = 'main';

/// `subjectLabel` of Vault-wide entries.
const String vaultSubjectLabel = 'Vault';

/// `HDFC Current ··4521`, or the bare name without last 4 digits (≤ 80).
String vaultAccountLabel(VaultAccount account) => clipText(
  account.last4 == null ? account.name : '${account.name} ··${account.last4}',
  maxActivityLabel,
);

/// Sentence-case label of a Vault entry type.
String vaultEntryTypeLabel(VaultEntryType t) => switch (t) {
  VaultEntryType.openingCapital => 'Opening capital',
  VaultEntryType.capitalAdded => 'Capital added',
  VaultEntryType.lenderReceived => 'Lender money received',
  VaultEntryType.lenderPrincipalRepaid => 'Lender principal repaid',
  VaultEntryType.lenderInterestPaid => 'Lender interest paid',
  VaultEntryType.withdrawal => 'Owner withdrawal',
  VaultEntryType.expense => 'Expense',
  VaultEntryType.transfer => 'Transfer',
  VaultEntryType.reversal => 'Reversal',
};

/// A rate in basis points as a percent without trailing zeros:
/// 200 → `2%`, 150 → `1.5%`, 125 → `1.25%`, 5 → `0.05%`.
String activityRatePercent(int bps) {
  final whole = bps ~/ 100;
  final frac = bps % 100;
  if (frac == 0) return '$whole%';
  final digits = frac.toString().padLeft(2, '0');
  return '$whole.${digits.endsWith('0') ? digits[0] : digits}%';
}

/// `loanCreated` meta of an interest loan: `kind`, `rateBps`, `style`
/// (empty for upfront loans, whose entries keep their pre-Sprint 11 shape).
Map<String, dynamic> interestLoanMeta(Contract contract) => contract.isInterest
    ? <String, dynamic>{
        'kind': contract.kind.name,
        'rateBps': ?contract.interestRateBps,
        'style': ?contract.repaymentStyle?.name,
      }
    : const <String, dynamic>{};

/// The engine's split of one interest-loan payment or waiver, as an
/// informational activity snapshot (reports use the replay):
/// `meta.interestPaise` (regular interest), `meta.principalPaise` and,
/// when > 0, `meta.deferredPaise` (deferred interest paid).
final class InterestSplit {
  const InterestSplit({
    required this.interest,
    required this.principal,
    this.deferred = Money.zero,
  });

  final Money interest;
  final Money principal;
  final Money deferred;

  Map<String, dynamic> get meta => <String, dynamic>{
    'interestPaise': interest.paise,
    'principalPaise': principal.paise,
    if (deferred.isPositive) 'deferredPaise': deferred.paise,
  };
}

/// The activity type recording a [ContractEventType]. An `eventReversal`
/// has no type of its own: it records its original's type (see
/// [ActivityBuilder.contractEventReversed]), so it throws here.
ActivityType activityTypeForContractEvent(ContractEventType type) =>
    switch (type) {
      ContractEventType.rateChange => ActivityType.interestRateChanged,
      ContractEventType.interestWaive => ActivityType.interestWaived,
      ContractEventType.interestCapitalise => ActivityType.interestCapitalised,
      ContractEventType.interestDefer => ActivityType.interestDeferred,
      ContractEventType.eventReversal => throw ArgumentError.value(
        type,
        'type',
        'a reversal records the type of the event it reverses',
      ),
    };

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

  /// A new loan: the headline amount is the net disbursed. [attachments]
  /// is the number of files saved in the same batch (`meta.attachments`,
  /// omitted when 0).
  static ActivityEvent loanCreated({
    required String id,
    required Contract contract,
    required ActivityActor actor,
    required DateTime now,
    int attachments = 0,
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
      if (attachments > 0) 'attachments': attachments,
      ...interestLoanMeta(contract),
    },
  );

  /// An onboarded existing loan: one summary entry for every batch.
  /// [attachments] is the number of files saved in batch 1
  /// (`meta.attachments`, omitted when 0).
  static ActivityEvent loanOnboarded({
    required String id,
    required Contract contract,
    required int paymentCount,
    required Money onboardedTotal,
    required ActivityActor actor,
    required DateTime now,
    int attachments = 0,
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
      if (attachments > 0) 'attachments': attachments,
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

  /// The owner renamed [contract] from [before] to [after] (display
  /// names: the default "Loan #04 · ₹1,50,000" stands in for no name).
  /// Null when they are the same: a rename that changes nothing writes no
  /// entry.
  static ActivityEvent? loanRenamed({
    required String id,
    required Contract contract,
    required String before,
    required String after,
    required ActivityActor actor,
    required DateTime now,
  }) {
    final change = activityChange('Name', before, after);
    if (change == null) return null;
    return _event(
      id: id,
      type: ActivityType.loanRenamed,
      actor: actor,
      now: now,
      subjectKind: ActivitySubjectKind.contract,
      subjectId: contract.id,
      subjectLabel: activityContractLabel(
        contract.loanNo,
        contract.borrowerName,
      ),
      contractId: contract.id,
      borrowerId: contract.borrowerId,
      loanNo: contract.loanNo,
      changes: <ActivityChange>[change],
    );
  }

  // ------------------------------------------------------------- money

  /// A payment; when it [closes] the loan the entry is also a loans event
  /// (`meta.closesLoan`), which is the "loan closed" entry. [attachments]
  /// is the number of files added in the same batch (`meta.attachments`,
  /// omitted when 0); no separate `attachmentAdded` entry is written.
  static ActivityEvent paymentRecorded({
    required String id,
    required Contract contract,
    required LedgerTransaction payment,
    required bool closes,
    required ActivityActor actor,
    required DateTime now,
    int attachments = 0,
    InterestSplit? split,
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
      if (attachments > 0) 'attachments': attachments,
      ...?split?.meta,
    },
  );

  /// One payment split across several of a borrower's loans: ONE entry on
  /// the borrower (the parts' transactions are ordinary payments sharing
  /// [groupId]). `amountPaise` is the total; `meta.parts` lists each
  /// loan's share in the given order. When any part [CombinedActivityPart.closes]
  /// its loan the entry is also a loans event. [attachments] is the number
  /// of files added in the same batch (`meta.attachments`, omitted when 0).
  static ActivityEvent combinedPaymentRecorded({
    required String id,
    required String borrowerId,
    required String borrowerName,
    required List<CombinedActivityPart> parts,
    required PaymentMode mode,
    required CivilDate paidOn,
    required String groupId,
    required ActivityActor actor,
    required DateTime now,
    int attachments = 0,
  }) => _event(
    id: id,
    type: ActivityType.combinedPaymentRecorded,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.borrower,
    subjectId: borrowerId,
    subjectLabel: borrowerName,
    extraCategories: parts.any((CombinedActivityPart p) => p.closes)
        ? const <ActivityCategory>[ActivityCategory.loans]
        : const <ActivityCategory>[],
    borrowerId: borrowerId,
    amount: Money.sum(parts.map((CombinedActivityPart p) => p.amount)),
    mode: mode,
    meta: <String, dynamic>{
      'parts': <Map<String, dynamic>>[for (final p in parts) p.toMeta()],
      'groupId': groupId,
      'paidOn': paidOn.toString(),
      if (attachments > 0) 'attachments': attachments,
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
    int attachments = 0,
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
      if (attachments > 0) 'attachments': attachments,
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
    InterestSplit? split,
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
    meta: <String, dynamic>{
      'cashPaise': cash.paise,
      'closesLoan': true,
      ...?split?.meta,
    },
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

  // ------------------------------------- interest loans (owner actions)

  /// A `rateChange` event: `changes` holds the rate before → after.
  static ActivityEvent interestRateChanged({
    required Contract contract,
    required ContractEvent event,
    required ActivityActor actor,
    required DateTime now,
  }) {
    _requireEventType(event, ContractEventType.rateChange);
    return _contractEventEntry(
      id: event.activityId,
      type: ActivityType.interestRateChanged,
      contract: contract,
      event: event,
      actor: actor,
      now: now,
      reason: event.reason ?? event.note,
      reversal: false,
    );
  }

  /// An `interestWaive` event. [amount] is the period's unpaid interest
  /// forgiven, when known (informational).
  static ActivityEvent interestWaived({
    required Contract contract,
    required ContractEvent event,
    required ActivityActor actor,
    required DateTime now,
    Money? amount,
  }) => _periodAction(
    type: ActivityType.interestWaived,
    eventType: ContractEventType.interestWaive,
    contract: contract,
    event: event,
    actor: actor,
    now: now,
    amount: amount,
  );

  /// An `interestCapitalise` event. [amount] is the interest added to the
  /// principal, when known (informational).
  static ActivityEvent interestCapitalised({
    required Contract contract,
    required ContractEvent event,
    required ActivityActor actor,
    required DateTime now,
    Money? amount,
  }) => _periodAction(
    type: ActivityType.interestCapitalised,
    eventType: ContractEventType.interestCapitalise,
    contract: contract,
    event: event,
    actor: actor,
    now: now,
    amount: amount,
  );

  /// An `interestDefer` event. [amount] is the interest deferred, when
  /// known (informational).
  static ActivityEvent interestDeferred({
    required Contract contract,
    required ContractEvent event,
    required ActivityActor actor,
    required DateTime now,
    Money? amount,
  }) => _periodAction(
    type: ActivityType.interestDeferred,
    eventType: ContractEventType.interestDefer,
    contract: contract,
    event: event,
    actor: actor,
    now: now,
    amount: amount,
  );

  /// An `eventReversal` [reversal] of [original]: the entry has
  /// [original]'s activity type with `meta.reversal: true`. For a rate
  /// change, `changes` shows the rate going back (after → before).
  static ActivityEvent contractEventReversed({
    required Contract contract,
    required ContractEvent original,
    required ContractEvent reversal,
    required ActivityActor actor,
    required DateTime now,
    Money? amount,
  }) {
    _requireEventType(reversal, ContractEventType.eventReversal);
    if (reversal.reversesEventId != original.id) {
      throw ArgumentError.value(
        reversal.reversesEventId,
        'reversal.reversesEventId',
        'does not reverse ${original.id}',
      );
    }
    return _contractEventEntry(
      id: reversal.activityId,
      type: activityTypeForContractEvent(original.type),
      contract: contract,
      event: original,
      actor: actor,
      now: now,
      amount: amount,
      reason: reversal.reason,
      reversal: true,
      reversalEventId: reversal.id,
    );
  }

  static ActivityEvent _periodAction({
    required ActivityType type,
    required ContractEventType eventType,
    required Contract contract,
    required ContractEvent event,
    required ActivityActor actor,
    required DateTime now,
    Money? amount,
  }) {
    _requireEventType(event, eventType);
    return _contractEventEntry(
      id: event.activityId,
      type: type,
      contract: contract,
      event: event,
      actor: actor,
      now: now,
      amount: amount,
      reason: event.reason ?? event.note,
      reversal: false,
    );
  }

  static void _requireEventType(ContractEvent event, ContractEventType t) {
    if (event.type != t) {
      throw ArgumentError.value(event.type, 'event.type', 'expected $t');
    }
  }

  /// One entry for [event] (the action itself, or the action a reversal
  /// cancels). `meta.eventId` is the doc written in the same batch: the
  /// reversal's id when [reversal], with `reversesEventId` = [event]'s.
  static ActivityEvent _contractEventEntry({
    required String id,
    required ActivityType type,
    required Contract contract,
    required ContractEvent event,
    required ActivityActor actor,
    required DateTime now,
    required bool reversal,
    String? reversalEventId,
    Money? amount,
    String? reason,
  }) {
    final before = event.rateBpsBefore;
    final after = event.rateBpsAfter;
    final rate =
        type == ActivityType.interestRateChanged &&
            before != null &&
            after != null
        ? (reversal
              ? activityChange(
                  'Rate per period',
                  activityRatePercent(after),
                  activityRatePercent(before),
                )
              : activityChange(
                  'Rate per period',
                  activityRatePercent(before),
                  activityRatePercent(after),
                ))
        : null;
    return _event(
      id: id,
      type: type,
      actor: actor,
      now: now,
      subjectKind: ActivitySubjectKind.contract,
      subjectId: contract.id,
      subjectLabel: activityContractLabel(
        contract.loanNo,
        contract.borrowerName,
      ),
      contractId: contract.id,
      borrowerId: contract.borrowerId,
      loanNo: contract.loanNo,
      amount: amount,
      reason: reason,
      changes: rate == null ? null : <ActivityChange>[rate],
      meta: <String, dynamic>{
        'eventId': reversalEventId ?? event.id,
        if (reversal) 'reversesEventId': event.id,
        if (reversal) 'reversal': true,
        if (event.periodDueDate != null)
          'periodDueDate': event.periodDueDate.toString(),
        if (event.effectiveFrom != null)
          'effectiveFrom': event.effectiveFrom.toString(),
        'rateBpsBefore': ?before,
        'rateBpsAfter': ?after,
      },
    );
  }

  // ------------------------------------------- promise to pay (Sprint 12)

  /// A new promise [promise] on [contract]: amount, `meta.promiseId`,
  /// `meta.promisedOn`, `meta.reasonCode`; the free text (if any) is the
  /// entry's `reason`. The entry id is [Promise.activityId].
  static ActivityEvent promiseRecorded({
    required Contract contract,
    required Promise promise,
    required ActivityActor actor,
    required DateTime now,
  }) {
    if (promise.type != PromiseType.promise ||
        promise.contractId != contract.id) {
      throw ArgumentError.value(promise.id, 'promise', 'not a promise on it');
    }
    return _onContract(
      id: promise.activityId,
      type: ActivityType.promiseRecorded,
      contract: contract,
      actor: actor,
      now: now,
      amount: promise.amount,
      reason: promise.reasonText,
      meta: _promiseMeta(promise),
    );
  }

  /// [withdrawal] of [original] on [contract]: `meta.promiseId` is the
  /// withdrawn promise (with its date and reason code), `meta.withdrawalId`
  /// the new doc; the note (if any) is the entry's `reason`. No amount.
  static ActivityEvent promiseWithdrawn({
    required Contract contract,
    required Promise original,
    required Promise withdrawal,
    required ActivityActor actor,
    required DateTime now,
  }) {
    if (withdrawal.type != PromiseType.withdrawal ||
        withdrawal.withdrawsId != original.id ||
        withdrawal.contractId != contract.id) {
      throw ArgumentError.value(
        withdrawal.id,
        'withdrawal',
        'does not withdraw ${original.id}',
      );
    }
    return _onContract(
      id: withdrawal.activityId,
      type: ActivityType.promiseWithdrawn,
      contract: contract,
      actor: actor,
      now: now,
      reason: withdrawal.note,
      meta: <String, dynamic>{
        ..._promiseMeta(original),
        'withdrawalId': withdrawal.id,
      },
    );
  }

  static Map<String, dynamic> _promiseMeta(Promise p) => <String, dynamic>{
    'promiseId': p.id,
    if (p.promisedOn != null) 'promisedOn': p.promisedOn.toString(),
    if (p.reasonCode != null) 'reasonCode': p.reasonCode!.name,
  };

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

  /// A member set, updated or cleared ([location] null) the GPS point of
  /// [place] (home: `location`, office: `officeLocation`). [borrower] is
  /// the state before the write. Null when the
  /// location did not change (nothing is written).
  static ActivityEvent? borrowerLocationSet({
    required String id,
    required Borrower borrower,
    required BorrowerLocation? location,
    PlaceKind place = PlaceKind.home,
    required ActivityActor actor,
    required DateTime now,
  }) {
    final change = place == PlaceKind.office
        ? borrowerLocationChange(
            borrower.officeLocation,
            location,
            field: 'Office location',
          )
        : borrowerLocationChange(borrower.location, location);
    if (change == null) return null;
    return _onBorrower(
      id: id,
      type: ActivityType.borrowerLocationSet,
      borrower: borrower,
      actor: actor,
      now: now,
      changes: <ActivityChange>[change],
    );
  }

  // --------------------------------------------------------- attachments

  /// The subject of an attachment entry: the [contract] for a `transaction`
  /// or `contract` parent (second category `loans`), the [borrower] for a
  /// `borrower` parent (second category `borrowers`).
  static ActivityEvent _onAttachmentParent({
    required String id,
    required ActivityType type,
    required AttachmentParentKind parentKind,
    required Contract? contract,
    required Borrower? borrower,
    required ActivityActor actor,
    required DateTime now,
    required Map<String, dynamic> meta,
    String? reason,
  }) {
    if (parentKind == AttachmentParentKind.borrower) {
      if (borrower == null) {
        throw ArgumentError.notNull('borrower');
      }
      return _event(
        id: id,
        type: type,
        actor: actor,
        now: now,
        subjectKind: ActivitySubjectKind.borrower,
        subjectId: borrower.id,
        subjectLabel: borrower.name,
        extraCategories: const <ActivityCategory>[ActivityCategory.borrowers],
        borrowerId: borrower.id,
        reason: reason,
        meta: meta,
      );
    }
    if (contract == null) {
      throw ArgumentError.notNull('contract');
    }
    return _onContract(
      id: id,
      type: type,
      contract: contract,
      actor: actor,
      now: now,
      extraCategories: const <ActivityCategory>[ActivityCategory.loans],
      reason: reason,
      meta: meta,
    );
  }

  /// [count] files added later to a payment ([txId]), a contract or a
  /// borrower: one entry for the whole batch. Pass [contract] for a
  /// `transaction` / `contract` parent and [borrower] for a `borrower`
  /// parent.
  static ActivityEvent attachmentAdded({
    required String id,
    required AttachmentParentKind parentKind,
    required int count,
    required ActivityActor actor,
    required DateTime now,
    Contract? contract,
    Borrower? borrower,
    String? txId,
  }) => _onAttachmentParent(
    id: id,
    type: ActivityType.attachmentAdded,
    parentKind: parentKind,
    contract: contract,
    borrower: borrower,
    actor: actor,
    now: now,
    meta: <String, dynamic>{
      'count': count,
      'parentKind': parentKind.name,
      'txId': ?txId,
    },
  );

  /// An owner soft-removed [attachment]. Pass [contract] for a
  /// `transaction` / `contract` parent and [borrower] for a `borrower`
  /// parent.
  static ActivityEvent attachmentRemoved({
    required String id,
    required Attachment attachment,
    required ActivityActor actor,
    required DateTime now,
    Contract? contract,
    Borrower? borrower,
    String? reason,
  }) => _onAttachmentParent(
    id: id,
    type: ActivityType.attachmentRemoved,
    parentKind: attachment.parentKind,
    contract: contract,
    borrower: borrower,
    actor: actor,
    now: now,
    reason: reason,
    meta: <String, dynamic>{
      'attachmentId': attachment.id,
      'fileName': clipText(attachment.fileName, maxActivityChangeValue),
      'parentKind': attachment.parentKind.name,
      'txId': ?attachment.txId,
    },
  );

  // ------------------------------------------------------------- Vault
  // 2026-12-17 run (Task 5). Owner only, primary category money. Subjects:
  // `vault` (`main` for set-up / start date, else the account, entry or
  // category id) and `lender` (lender entries and lender edits).

  static ActivityEvent _onVault({
    required String id,
    required ActivityType type,
    required ActivityActor actor,
    required DateTime now,
    required String subjectId,
    required String subjectLabel,
    ActivitySubjectKind subjectKind = ActivitySubjectKind.vault,
    Money? amount,
    String? reason,
    List<ActivityChange>? changes,
    Map<String, dynamic>? meta,
  }) => _event(
    id: id,
    type: type,
    actor: actor,
    now: now,
    subjectKind: subjectKind,
    subjectId: subjectId,
    subjectLabel: subjectLabel,
    amount: amount,
    reason: reason,
    changes: changes,
    meta: meta,
  );

  /// Set-up: the headline amount is the total opening capital;
  /// `meta.startOn`, `meta.banks` (bank accounts created) and
  /// `meta.defaultBankAccountId` (when a bank was added).
  static ActivityEvent vaultSetUp({
    required String id,
    required CivilDate startOn,
    required Money openingTotal,
    required int bankCount,
    required String? defaultBankAccountId,
    required ActivityActor actor,
    required DateTime now,
  }) => _onVault(
    id: id,
    type: ActivityType.vaultSetUp,
    actor: actor,
    now: now,
    subjectId: vaultSubjectId,
    subjectLabel: vaultSubjectLabel,
    amount: openingTotal,
    meta: <String, dynamic>{
      'startOn': startOn.toString(),
      'banks': bankCount,
      'defaultBankAccountId': ?defaultBankAccountId,
    },
  );

  /// The Vault start moved from [before] to [after] (A-3).
  static ActivityEvent vaultStartChanged({
    required String id,
    required CivilDate before,
    required CivilDate after,
    required ActivityActor actor,
    required DateTime now,
  }) => _onVault(
    id: id,
    type: ActivityType.vaultStartChanged,
    actor: actor,
    now: now,
    subjectId: vaultSubjectId,
    subjectLabel: vaultSubjectLabel,
    changes: <ActivityChange>[
      ActivityChange(
        field: 'Start date',
        before: formatCivilDate(before),
        after: formatCivilDate(after),
      ),
    ],
    meta: <String, dynamic>{
      'startOnBefore': before.toString(),
      'startOn': after.toString(),
    },
  );

  /// A new account; [madeDefault] when it became the default bank in the
  /// same batch (`meta.madeDefault`).
  static ActivityEvent vaultAccountAdded({
    required String id,
    required VaultAccount account,
    required ActivityActor actor,
    required DateTime now,
    bool madeDefault = false,
  }) => _onVault(
    id: id,
    type: ActivityType.vaultAccountAdded,
    actor: actor,
    now: now,
    subjectId: account.id,
    subjectLabel: vaultAccountLabel(account),
    meta: <String, dynamic>{
      'kind': account.kind.name,
      if (madeDefault) 'madeDefault': true,
    },
  );

  /// Name / last-4 changes of an account; null when nothing changed.
  static ActivityEvent? vaultAccountEdited({
    required String id,
    required VaultAccount before,
    required VaultAccount after,
    required ActivityActor actor,
    required DateTime now,
  }) {
    final changes = <ActivityChange>[
      ?activityChange('Name', before.name, after.name),
      ?activityChange('Last 4 digits', before.last4, after.last4),
    ];
    if (changes.isEmpty) return null;
    return _onVault(
      id: id,
      type: ActivityType.vaultAccountEdited,
      actor: actor,
      now: now,
      subjectId: after.id,
      subjectLabel: vaultAccountLabel(after),
      changes: changes,
      meta: <String, dynamic>{'kind': after.kind.name},
    );
  }

  /// A bank archived. When it was the default bank, [newDefault] is the
  /// bank the default moved to in the same batch (null: no bank left), and
  /// the entry carries the "Default bank" change.
  static ActivityEvent vaultAccountArchived({
    required String id,
    required VaultAccount account,
    required bool wasDefault,
    required ActivityActor actor,
    required DateTime now,
    VaultAccount? newDefault,
  }) => _onVault(
    id: id,
    type: ActivityType.vaultAccountArchived,
    actor: actor,
    now: now,
    subjectId: account.id,
    subjectLabel: vaultAccountLabel(account),
    changes: wasDefault
        ? <ActivityChange>[
            ActivityChange(
              field: 'Default bank',
              before: _clipChange(vaultAccountLabel(account)),
              after: newDefault == null
                  ? 'None'
                  : _clipChange(vaultAccountLabel(newDefault)),
            ),
          ]
        : null,
    meta: <String, dynamic>{
      if (wasDefault) 'wasDefault': true,
      'newDefaultBankAccountId': ?newDefault?.id,
    },
  );

  /// The default bank moved from [before] (null: none) to [after].
  static ActivityEvent vaultDefaultBankChanged({
    required String id,
    required VaultAccount? before,
    required VaultAccount after,
    required ActivityActor actor,
    required DateTime now,
  }) => _onVault(
    id: id,
    type: ActivityType.vaultDefaultBankChanged,
    actor: actor,
    now: now,
    subjectId: after.id,
    subjectLabel: vaultAccountLabel(after),
    changes: <ActivityChange>[
      ActivityChange(
        field: 'Default bank',
        before: before == null
            ? 'None'
            : _clipChange(vaultAccountLabel(before)),
        after: _clipChange(vaultAccountLabel(after)),
      ),
    ],
    meta: <String, dynamic>{
      'defaultBankAccountIdBefore': ?before?.id,
      'defaultBankAccountId': after.id,
    },
  );

  /// One regular Vault entry (not a transfer or reversal). A lender entry
  /// is on the [lender] (`subjectKind: lender`), every other entry on the
  /// entry itself, labelled with its account. `meta`: `entryType`,
  /// `accountId`, and `lenderId` / `categoryId` when set.
  static ActivityEvent vaultEntryRecorded({
    required String id,
    required VaultEntry entry,
    required VaultAccount account,
    required ActivityActor actor,
    required DateTime now,
    VaultLender? lender,
    String? categoryName,
  }) => _onVault(
    id: id,
    type: ActivityType.vaultEntryRecorded,
    actor: actor,
    now: now,
    subjectKind: lender == null
        ? ActivitySubjectKind.vault
        : ActivitySubjectKind.lender,
    subjectId: lender?.id ?? entry.id,
    subjectLabel: lender?.name ?? vaultAccountLabel(account),
    amount: entry.amount,
    meta: <String, dynamic>{
      'entryType': entry.type.name,
      'entryId': entry.id,
      'accountId': entry.accountId,
      'on': entry.on.toString(),
      'lenderId': ?entry.lenderId,
      'categoryId': ?entry.categoryId,
      if (categoryName != null)
        'category': clipText(categoryName, maxActivityChangeValue),
    },
  );

  /// "Correct opening capital" (A-3): [reversal] of [original] plus the
  /// new [replacement] opening entry, one `vaultEntryRecorded` action.
  /// The headline amount is the new opening; `meta.previousPaise` the old.
  static ActivityEvent vaultOpeningCorrected({
    required String id,
    required VaultEntry original,
    required VaultEntry reversal,
    required VaultEntry replacement,
    required VaultAccount account,
    required ActivityActor actor,
    required DateTime now,
  }) => _onVault(
    id: id,
    type: ActivityType.vaultEntryRecorded,
    actor: actor,
    now: now,
    subjectId: replacement.id,
    subjectLabel: vaultAccountLabel(account),
    amount: replacement.amount,
    reason: reversal.reason,
    changes: <ActivityChange>[
      ActivityChange(
        field: 'Opening capital',
        before: formatInr(original.amount),
        after: formatInr(replacement.amount),
      ),
    ],
    meta: <String, dynamic>{
      'entryType': VaultEntryType.openingCapital.name,
      'entryId': replacement.id,
      'accountId': replacement.accountId,
      'reversesEntryId': original.id,
      'previousPaise': original.amount.paise,
      'corrected': true,
    },
  );

  /// A transfer [from] → [to] (B-2).
  static ActivityEvent vaultTransferRecorded({
    required String id,
    required VaultEntry entry,
    required VaultAccount from,
    required VaultAccount to,
    required ActivityActor actor,
    required DateTime now,
  }) => _onVault(
    id: id,
    type: ActivityType.vaultTransferRecorded,
    actor: actor,
    now: now,
    subjectId: entry.id,
    subjectLabel: '${vaultAccountLabel(from)} → ${vaultAccountLabel(to)}',
    amount: entry.amount,
    meta: <String, dynamic>{
      'entryType': VaultEntryType.transfer.name,
      'entryId': entry.id,
      'accountId': entry.accountId,
      'toAccountId': ?entry.toAccountId,
      'on': entry.on.toString(),
    },
  );

  /// [reversal] cancels [original] (C-3), with its reason. On the lender
  /// for a lender entry, else on the original entry.
  static ActivityEvent vaultEntryReversed({
    required String id,
    required VaultEntry original,
    required VaultEntry reversal,
    required VaultAccount account,
    required ActivityActor actor,
    required DateTime now,
    VaultAccount? toAccount,
    VaultLender? lender,
  }) => _onVault(
    id: id,
    type: ActivityType.vaultEntryReversed,
    actor: actor,
    now: now,
    subjectKind: lender == null
        ? ActivitySubjectKind.vault
        : ActivitySubjectKind.lender,
    subjectId: lender?.id ?? original.id,
    subjectLabel:
        lender?.name ??
        (toAccount == null
            ? vaultAccountLabel(account)
            : '${vaultAccountLabel(account)} → ${vaultAccountLabel(toAccount)}'),
    amount: reversal.amount,
    reason: reversal.reason,
    meta: <String, dynamic>{
      'entryType': original.type.name,
      'entryId': reversal.id,
      'reversesEntryId': original.id,
      'accountId': original.accountId,
      'toAccountId': ?original.toAccountId,
      'on': reversal.on.toString(),
    },
  );

  /// A new capital lender: the headline amount is the opening principal
  /// (omitted when ₹0).
  static ActivityEvent lenderAdded({
    required String id,
    required VaultLender lender,
    required ActivityActor actor,
    required DateTime now,
  }) => _onVault(
    id: id,
    type: ActivityType.lenderAdded,
    actor: actor,
    now: now,
    subjectKind: ActivitySubjectKind.lender,
    subjectId: lender.id,
    subjectLabel: lender.name,
    amount: lender.openingPrincipal.isZero ? null : lender.openingPrincipal,
    meta: <String, dynamic>{
      'interestType': lender.interestType.name,
      'dueDay': lender.dueDay,
      if (lender.rates.isNotEmpty) 'rateBps': lender.rates.last.rateBps,
    },
  );

  /// Name / phone / rate changes of a lender; null when nothing changed.
  /// A new rate step reads "1.5% → 2% from 1 Feb 2027".
  static ActivityEvent? lenderEdited({
    required String id,
    required VaultLender before,
    required VaultLender after,
    required ActivityActor actor,
    required DateTime now,
  }) {
    final oldRate = before.rates.isEmpty ? null : before.rates.last;
    final newRate = after.rates.isEmpty ? null : after.rates.last;
    final rateChanged = after.rates.length > before.rates.length;
    final changes = <ActivityChange>[
      ?activityChange('Name', before.name, after.name),
      ?activityChange(
        'Phone',
        before.phoneE164 == null ? null : activityPhone(before.phoneE164!),
        after.phoneE164 == null ? null : activityPhone(after.phoneE164!),
      ),
      if (rateChanged && newRate != null)
        ActivityChange(
          field: 'Rate per month',
          before: oldRate == null ? null : activityRatePercent(oldRate.rateBps),
          after:
              '${activityRatePercent(newRate.rateBps)} from '
              '${formatCivilDate(newRate.from)}',
        ),
    ];
    if (changes.isEmpty) return null;
    return _onVault(
      id: id,
      type: ActivityType.lenderEdited,
      actor: actor,
      now: now,
      subjectKind: ActivitySubjectKind.lender,
      subjectId: after.id,
      subjectLabel: after.name,
      changes: changes,
      meta: <String, dynamic>{
        if (rateChanged && newRate != null) ...<String, dynamic>{
          'rateBps': newRate.rateBps,
          'rateFrom': newRate.from.toString(),
        },
      },
    );
  }

  /// A custom expense category (C-2).
  static ActivityEvent vaultCategoryAdded({
    required String id,
    required VaultCategory category,
    required ActivityActor actor,
    required DateTime now,
  }) => _onVault(
    id: id,
    type: ActivityType.vaultCategoryAdded,
    actor: actor,
    now: now,
    subjectId: category.id,
    subjectLabel: category.name,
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
  final reversal = e.meta?['reversal'] == true;
  final interest = amount.isEmpty ? '' : '$amount ';
  final label = e.subjectLabel;
  return switch (e.type) {
    ActivityType.loanCreated => 'Created $label · $amount disbursed',
    ActivityType.loanOnboarded => 'Onboarded $label · $amount disbursed',
    ActivityType.loanRolledOver =>
      'Rolled over $label into '
          '${activityLoanNumber((e.meta?['newLoanNo'] as int?) ?? 0)}'
          ' · $amount net cash',
    ActivityType.loanCancelled => 'Cancelled $label',
    ActivityType.loanRenamed => 'Renamed $label',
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
      e.meta?['resend'] == true ? 'Resent invite to $label' : 'Invited $label',
    ActivityType.inviteRevoked => 'Revoked invite for $label',
    ActivityType.companySettingsChanged =>
      'Renamed the company · '
          '${e.changes?.first.before} → ${e.changes?.first.after}',
    ActivityType.attachmentAdded => _attachmentAddedSummary(e),
    ActivityType.attachmentRemoved =>
      'Removed attachment ${e.meta?['fileName'] ?? ''} from $label',
    ActivityType.borrowerLocationSet => _locationSetSummary(e, label),
    ActivityType.interestRateChanged =>
      '${reversal ? 'Reversed rate change' : 'Changed rate'} on $label'
          '${(e.changes?.isEmpty ?? true) ? '' : ' · ${e.changes!.first.before} → ${e.changes!.first.after}'}',
    ActivityType.interestWaived =>
      reversal
          ? 'Reversed interest waiver on $label'
          : 'Waived ${interest}interest on $label',
    ActivityType.interestCapitalised =>
      reversal
          ? 'Reversed interest added to principal on $label'
          : 'Added ${interest}interest to principal on $label',
    ActivityType.interestDeferred =>
      reversal
          ? 'Reversed interest deferral on $label'
          : 'Deferred ${interest}interest on $label',
    ActivityType.promiseRecorded =>
      'Promise recorded · $amount${_promiseBy(e)} on $label',
    ActivityType.promiseWithdrawn => 'Promise withdrawn on $label',
    ActivityType.combinedPaymentRecorded => _combinedSummary(e, amount),
    ActivityType.vaultSetUp => 'Set up the Vault · $amount opening capital',
    ActivityType.vaultStartChanged =>
      'Moved the Vault start · '
          '${e.changes?.first.before} → ${e.changes?.first.after}',
    ActivityType.vaultAccountAdded => 'Added account $label',
    ActivityType.vaultAccountEdited => 'Edited account $label',
    ActivityType.vaultAccountArchived => 'Archived account $label',
    ActivityType.vaultDefaultBankChanged => 'Made $label the default bank',
    ActivityType.vaultEntryRecorded =>
      e.meta?['corrected'] == true
          ? 'Corrected opening capital of $label · '
                '${e.changes?.first.before} → ${e.changes?.first.after}'
          : '${_vaultEntryLabel(e)} · $amount · $label',
    ActivityType.vaultTransferRecorded => 'Transferred $amount · $label',
    ActivityType.vaultEntryReversed =>
      'Reversed ${_vaultEntryLabel(e).toLowerCase()} · $amount · $label',
    ActivityType.lenderAdded => 'Added lender $label',
    ActivityType.lenderEdited => 'Edited lender $label',
    ActivityType.vaultCategoryAdded => 'Added expense category $label',
  };
}

/// The entry type label from `meta.entryType` ("Vault entry" if unknown).
String _vaultEntryLabel(ActivityEvent e) {
  final name = e.meta?['entryType'];
  for (final t in VaultEntryType.values) {
    if (t.name == name) return vaultEntryTypeLabel(t);
  }
  return 'Vault entry';
}

/// "₹45,000 across 3 loans · Anita Sharma", plus " · 1 loan closed" when
/// a share closed its loan.
String _combinedSummary(ActivityEvent e, String amount) {
  final parts = e.meta?['parts'];
  final list = parts is List ? parts : const <Object?>[];
  final n = list.length;
  final closed = list
      .where((Object? p) => p is Map && p['closes'] == true)
      .length;
  final loans = n == 1 ? '1 loan' : '$n loans';
  final closedText = closed == 0
      ? ''
      : closed == 1
      ? ' · 1 loan closed'
      : ' · $closed loans closed';
  return '$amount across $loans · ${e.subjectLabel}$closedText';
}

/// "Saved the home location of Ravi", "Updated the office location of …",
/// "Removed …". Entries written before borrower places (field
/// "Location") keep "the location".
String _locationSetSummary(ActivityEvent e, String label) {
  final change = e.changes?.first;
  final place = switch (change?.field) {
    'Home location' => 'home ',
    'Office location' => 'office ',
    _ => '',
  };
  return switch (change?.after) {
    'removed' => 'Removed the ${place}location of $label',
    final String a when a.startsWith('set') =>
      'Saved the ${place}location of $label',
    _ => 'Updated the ${place}location of $label',
  };
}

String _attachmentAddedSummary(ActivityEvent e) {
  final n = (e.meta?['count'] as int?) ?? 0;
  final files = n == 1 ? '1 attachment' : '$n attachments';
  final onPayment =
      e.meta?['parentKind'] == AttachmentParentKind.transaction.name;
  return onPayment
      ? 'Added $files to a payment on ${e.subjectLabel}'
      : 'Added $files to ${e.subjectLabel}';
}

/// " by 16 Dec" from `meta.promisedOn`, or "".
String _promiseBy(ActivityEvent e) {
  final v = e.meta?['promisedOn'];
  final d = v is String ? CivilDate.tryParse(v) : null;
  return d == null ? '' : ' by ${formatCivilDateDayMonth(d)}';
}
