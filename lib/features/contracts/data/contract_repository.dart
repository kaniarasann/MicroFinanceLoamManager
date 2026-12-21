import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_failure.dart';
import '../../../core/firebase/activity_writer.dart';
import '../../../core/firebase/balanced_chunks.dart'
    show maxLedgerItemsPerBatch, maxOpsPerBatch;
import '../../../core/firebase/converters.dart';
import '../../../core/firebase/firestore_paths.dart';
import '../../../core/firebase/write_outcome.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/time/ist_clock.dart';
import '../../../domain/activity/activity_builder.dart';
import '../../../domain/attachments/prepared_attachment.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../attachments/data/attachment_repository.dart'
    show AttachmentParent, AttachmentRepository;
import 'onboarding_plan.dart';

export '../../../core/firebase/write_outcome.dart';
export 'onboarding_plan.dart';

/// The loan-name field key (form errors and [ValidationFailure]).
const String loanNameField = 'name';

/// Names or renames a loan (owner only); see [ContractRepository.renameLoan].
final class RenameLoanCommand {
  const RenameLoanCommand({
    required this.cid,
    required this.contract,
    required this.name,
    required this.actor,
  });

  final String cid;
  final Contract contract;

  /// As typed; blank = back to the default name.
  final String? name;
  final LedgerActor actor;
}

/// Who is writing: stamped on every ledger doc.
final class LedgerActor {
  const LedgerActor({
    required this.uid,
    required this.name,
    required this.deviceId,
    this.role = Role.owner,
  });

  final String uid;
  final String name;
  final String deviceId;

  /// The writer's role in the active company (stamped on activity docs;
  /// the rules gate the writes themselves).
  final Role role;

  /// The same person as an activity actor.
  ActivityActor get activity =>
      ActivityActor(uid: uid, name: name, role: role, deviceId: deviceId);
}

/// Everything needed to create and disburse a contract (owner only).
final class CreateContractCommand implements LoanTermsInput {
  const CreateContractCommand({
    required this.cid,
    required this.borrower,
    required this.sanctioned,
    required this.upfrontMode,
    required this.upfrontInput,
    required this.installmentAmount,
    required this.frequency,
    required this.firstDueDate,
    required this.disbursedOn,
    required this.cachedNextLoanNo,
    required this.actor,
    this.preferredWeekday,
    this.preferredMonthDay,
    this.scheduleMonthDays,
    this.everyNWeeks,
    this.guarantor,
    this.notes,
    this.purpose,
    this.name,
    this.tenure,
    this.accountId,
    this.attachments = const <PreparedAttachment>[],
  });

  final String cid;
  final Borrower borrower;

  /// The Vault account the cash is paid out from (Gate 1), stamped on the
  /// disbursement. Null (no Vault) writes no `accountId` key (E-2).
  final String? accountId;

  /// Files picked on the New loan form (≤ 10), already in the outbox.
  /// Their `parentKind: contract` docs ride in the contract's own batch
  /// and the `loanCreated` entry carries `meta.attachments`.
  final List<PreparedAttachment> attachments;
  @override
  final Money sanctioned;
  @override
  final UpfrontMode upfrontMode;
  @override
  final int upfrontInput;
  @override
  final Money installmentAmount;
  @override
  final Frequency frequency;
  @override
  final int? preferredWeekday;
  @override
  final int? preferredMonthDay;
  @override
  final List<int>? scheduleMonthDays;
  @override
  final int? everyNWeeks;
  @override
  final CivilDate firstDueDate;
  @override
  final CivilDate disbursedOn;
  @override
  final int cachedNextLoanNo;
  @override
  final LedgerActor actor;
  @override
  final String? guarantor;
  @override
  final String? notes;
  @override
  final String? purpose;
  @override
  final String? name;
  @override
  final int? tenure;
}

/// The terms of a new contract, shared by create and rollover.
abstract interface class LoanTermsInput {
  Money get sanctioned;
  UpfrontMode get upfrontMode;

  /// Paise (flat) or basis points (percent).
  int get upfrontInput;
  Money get installmentAmount;
  Frequency get frequency;
  int? get preferredWeekday;
  int? get preferredMonthDay;

  /// Semi-monthly: the two collection days (1–31, ascending).
  List<int>? get scheduleMonthDays;

  /// Custom: every N (1–8) weeks on [preferredWeekday].
  int? get everyNWeeks;
  CivilDate get firstDueDate;
  CivilDate get disbursedOn;

  /// `company.nextLoanNo` as last seen in the cache; the new loan is
  /// number `cachedNextLoanNo + 1` and the batch increments the counter.
  int get cachedNextLoanNo;
  LedgerActor get actor;
  String? get guarantor;
  String? get notes;
  String? get purpose;

  /// Optional loan name (blank = the default "Loan #04 · ₹1,50,000").
  String? get name;

  /// Optional fixed number of base installments (1..`maxTenure`); the
  /// leftover goes on the last one. Null = ⌈sanctioned ÷ installment⌉
  /// rows with the smaller remainder last.
  int? get tenure;
}

/// Moves part (or all) of one stored installment's unpaid amount to a new
/// date (owner or collector).
final class RescheduleCommand {
  const RescheduleCommand({
    required this.cid,
    required this.source,
    required this.amount,
    required this.newDueDate,
    required this.remaining,
    required this.maxSeq,
    required this.today,
    required this.actor,
    this.note,
  });

  final String cid;

  /// The stored installment being moved from.
  final Installment source;
  final Money amount;
  final CivilDate newDueDate;

  /// The row's unpaid remainder, from the projection.
  final Money remaining;

  /// Highest stored seq of the contract (the new row takes `maxSeq + 1`).
  final int maxSeq;
  final CivilDate today;
  final LedgerActor actor;
  final String? note;
}

/// Result of a ledger write: the new doc id and whether the server
/// acknowledged it within the grace period.
final class LedgerWriteResult {
  const LedgerWriteResult(this.id, this.outcome);

  final String id;
  final WriteOutcome outcome;
}

/// Continue a pending onboarding sync list (owner only).
final class ResumeOnboardingCommand {
  const ResumeOnboardingCommand({
    required this.cid,
    required this.contractId,
    required this.actor,
    required this.role,
  });

  final String cid;
  final String contractId;
  final LedgerActor actor;
  final Role? role;
}

/// What one [ContractRepository.resumeOnboarding] run did.
enum ResumeOutcome {
  /// Not an owner: collectors never resume.
  notOwner,

  /// No queue, or it is already complete / cancelled.
  nothingQueued,

  /// Batch 1 (the contract) is not on the server yet.
  notReady,

  /// The contract is no longer active (cancelled, closed, rolled over).
  stopped,

  /// Offline or not acknowledged in time; a later trigger continues.
  offline,

  /// A batch was denied twice in a row (after one re-read-and-skip retry);
  /// a later trigger tries again.
  denied,

  /// Every queued payment landed and the queue is marked complete.
  complete,
}

/// Only the anchors [cmd]'s frequency uses (see [SchedulePrefs.only]).
SchedulePrefs commandAnchors(LoanTermsInput cmd) => SchedulePrefs.only(
  cmd.frequency,
  weekday: cmd.preferredWeekday,
  monthDay: cmd.preferredMonthDay,
  monthDays: cmd.scheduleMonthDays,
  everyNWeeks: cmd.everyNWeeks,
);

/// Validates the terms of [cmd] (only the anchors its frequency uses).
/// Empty = valid. Shared by create, rollover and onboarding.
List<ValidationError> validateCommandTerms(LoanTermsInput cmd) {
  final a = commandAnchors(cmd);
  return validateContractTerms(
    sanctioned: cmd.sanctioned,
    upfrontMode: cmd.upfrontMode,
    upfrontInput: cmd.upfrontInput,
    installmentAmount: cmd.installmentAmount,
    frequency: cmd.frequency,
    preferredWeekday: a.weekday,
    preferredMonthDay: a.monthDay,
    scheduleMonthDays: a.monthDays,
    everyNWeeks: a.everyNWeeks,
    firstDueDate: cmd.firstDueDate,
    disbursedOn: cmd.disbursedOn,
    tenure: cmd.tenure,
  );
}

/// The documents of a new contract: the contract, its base installments
/// and its disbursement transaction. Built by [planNewContract] and shared
/// by create and rollover, so both write identical shapes.
final class NewContractPlan {
  const NewContractPlan({
    required this.contract,
    required this.installments,
    required this.disbursement,
  });

  final Contract contract;
  final List<Installment> installments;

  /// `null` when no cash is handed over (a rollover with ₹0 net cash).
  final LedgerTransaction? disbursement;

  /// Number of batch operations [writeTo] adds.
  int get opCount => 1 + installments.length + (disbursement == null ? 0 : 1);

  void writeTo(WriteBatch batch, TypedRefs refs, String cid) {
    batch.set(refs.contract(cid, contract.id), contract);
    for (final i in installments) {
      batch.set(refs.installment(cid, i.id), i);
    }
    final tx = disbursement;
    if (tx != null) batch.set(refs.transaction(cid, tx.id), tx);
  }
}

/// Builds the docs of a new contract from already validated [cmd] terms.
/// [netDisbursed] overrides sanctioned − upfront (a rollover hands over
/// less). A rollover with zero net cash gets no disbursement transaction.
NewContractPlan planNewContract({
  required LoanTermsInput cmd,
  required String contractId,
  required String borrowerId,
  required String borrowerName,
  required String borrowerPhoneE164,
  required DateTime now,
  required Uuid uuid,
  Money? netDisbursed,
  String? rolledOverFromContractId,
  ContractOrigin origin = ContractOrigin.standard,
  CivilDate? onboardedOn,
  String? previousRef,
  String? disbursementAccountId,
}) {
  final onboarded = origin == ContractOrigin.onboarded;
  final anchors = commandAnchors(cmd);
  final weekday = anchors.weekday;
  final monthDay = anchors.monthDay;
  final schedule = generateSchedule(
    sanctioned: cmd.sanctioned,
    installmentAmount: cmd.installmentAmount,
    frequency: cmd.frequency,
    firstDueDate: cmd.firstDueDate,
    preferredWeekday: weekday,
    preferredMonthDay: monthDay,
    scheduleMonthDays: anchors.monthDays,
    everyNWeeks: anchors.everyNWeeks,
    tenure: cmd.tenure,
  );
  final upfront = computeUpfront(
    cmd.sanctioned,
    cmd.upfrontMode,
    cmd.upfrontInput,
  );
  final net = netDisbursed ?? computeNetDisbursed(cmd.sanctioned, upfront);
  final loanNo = cmd.cachedNextLoanNo + 1;
  final uid = cmd.actor.uid;

  final contract = Contract(
    id: contractId,
    borrowerId: borrowerId,
    borrowerName: borrowerName,
    borrowerPhoneE164: borrowerPhoneE164,
    loanNo: loanNo,
    purpose: optionalText(cmd.purpose),
    name: normalizedLoanName(cmd.name),
    origin: origin,
    onboardedOn: onboarded ? onboardedOn : null,
    previousRef: onboarded ? optionalText(previousRef) : null,
    sanctioned: cmd.sanctioned,
    upfrontMode: cmd.upfrontMode,
    upfrontInput: cmd.upfrontInput,
    upfront: upfront,
    netDisbursed: net,
    frequency: cmd.frequency,
    preferredWeekday: weekday,
    preferredMonthDay: monthDay,
    scheduleMonthDays: anchors.monthDays,
    everyNWeeks: anchors.everyNWeeks,
    installmentAmount: cmd.installmentAmount,
    baseInstallmentCount: schedule.length,
    firstDueDate: schedule.first.dueDate,
    disbursedOn: cmd.disbursedOn,
    guarantor: optionalText(cmd.guarantor),
    notes: optionalText(cmd.notes),
    rolledOverFromContractId: rolledOverFromContractId,
    createdBy: uid,
    createdAt: now,
    updatedAt: now,
  );
  final installments = <Installment>[
    for (final row in schedule)
      Installment(
        id: uuid.v4(),
        contractId: contractId,
        borrowerId: borrowerId,
        borrowerName: borrowerName,
        loanNo: loanNo,
        seq: row.seq,
        dueDate: row.dueDate,
        amountDue: row.amount,
        createdBy: uid,
        createdAt: now,
      ),
  ];
  final skipDisbursement = rolledOverFromContractId != null && !net.isPositive;
  return NewContractPlan(
    contract: contract,
    installments: installments,
    disbursement: skipDisbursement
        ? null
        : LedgerTransaction(
            id: uuid.v4(),
            contractId: contractId,
            borrowerId: borrowerId,
            borrowerName: borrowerName,
            loanNo: loanNo,
            type: TxType.disbursement,
            amount: net,
            paidOn: cmd.disbursedOn,
            relatedContractId: rolledOverFromContractId,
            accountId: disbursementAccountId,
            origin: onboarded ? TxOrigin.onboarding : TxOrigin.live,
            recordedBy: uid,
            recordedByName: cmd.actor.name,
            clientRecordedAt: now,
            deviceId: cmd.actor.deviceId,
          ),
  );
}

/// Create and disburse an interest-per-period loan (owner only; Sprint 11
/// Phase 1: standard origin, never onboarded or rolled over).
final class CreateInterestLoanCommand {
  const CreateInterestLoanCommand({
    required this.cid,
    required this.borrower,
    required this.sanctioned,
    required this.interestRateBps,
    required this.repaymentStyle,
    required this.frequency,
    required this.firstDueDate,
    required this.disbursedOn,
    required this.cachedNextLoanNo,
    required this.actor,
    this.feeMode = UpfrontMode.flat,
    this.feeInput = 0,
    this.principalPerPeriod,
    this.preferredWeekday,
    this.preferredMonthDay,
    this.scheduleMonthDays,
    this.everyNWeeks,
    this.guarantor,
    this.notes,
    this.purpose,
    this.name,
    this.accountId,
    this.attachments = const <PreparedAttachment>[],
  });

  final String cid;
  final Borrower borrower;

  /// The Vault account the cash is paid out from (Gate 1), stamped on the
  /// disbursement. Null (no Vault) writes no `accountId` key (E-2).
  final String? accountId;

  /// The principal lent.
  final Money sanctioned;

  /// The processing fee: paise (flat) or basis points (percent). Stored in
  /// the `upfront*` fields; net cash = sanctioned − fee.
  final UpfrontMode feeMode;
  final int feeInput;

  /// Rate per period, 1–5000 bps.
  final int interestRateBps;
  final RepaymentStyle repaymentStyle;

  /// Fixed style only (ignored for open-ended).
  final Money? principalPerPeriod;
  final Frequency frequency;
  final int? preferredWeekday;
  final int? preferredMonthDay;
  final List<int>? scheduleMonthDays;
  final int? everyNWeeks;
  final CivilDate firstDueDate;
  final CivilDate disbursedOn;

  /// `company.nextLoanNo` as last seen in the cache.
  final int cachedNextLoanNo;
  final LedgerActor actor;
  final String? guarantor;
  final String? notes;
  final String? purpose;

  /// Optional loan name (blank = the default name).
  final String? name;

  /// Files picked on the New loan form (≤ 10), already in the outbox.
  final List<PreparedAttachment> attachments;

  SchedulePrefs get anchors => SchedulePrefs.only(
    frequency,
    weekday: preferredWeekday,
    monthDay: preferredMonthDay,
    monthDays: scheduleMonthDays,
    everyNWeeks: everyNWeeks,
  );

  /// Every validation failure (empty = valid).
  List<ValidationError> get errors {
    final a = anchors;
    return validateInterestLoanTerms(
      sanctioned: sanctioned,
      feeMode: feeMode,
      feeInput: feeInput,
      interestRateBps: interestRateBps,
      repaymentStyle: repaymentStyle,
      principalPerPeriod: principalPerPeriod,
      frequency: frequency,
      preferredWeekday: a.weekday,
      preferredMonthDay: a.monthDay,
      scheduleMonthDays: a.monthDays,
      everyNWeeks: a.everyNWeeks,
      firstDueDate: firstDueDate,
      disbursedOn: disbursedOn,
    );
  }
}

/// The docs of a new interest loan from already validated [cmd]: the
/// contract (`kind: interest`, no installment docs) and its disbursement.
/// `firstDueDate` is stored as d_1 (the first period due date on or after
/// the chosen date), as upfront loans store their first row's date.
NewContractPlan planInterestLoan({
  required CreateInterestLoanCommand cmd,
  required String contractId,
  required DateTime now,
  required Uuid uuid,
}) {
  final b = cmd.borrower;
  final a = cmd.anchors;
  final fixed = cmd.repaymentStyle == RepaymentStyle.fixedPrincipal;
  final figures = interestLoanFigures(
    sanctioned: cmd.sanctioned,
    feeMode: cmd.feeMode,
    feeInput: cmd.feeInput,
    interestRateBps: cmd.interestRateBps,
    repaymentStyle: cmd.repaymentStyle,
    principalPerPeriod: cmd.principalPerPeriod,
  );
  final loanNo = cmd.cachedNextLoanNo + 1;
  final uid = cmd.actor.uid;
  final draft = Contract(
    id: contractId,
    borrowerId: b.id,
    borrowerName: b.name,
    borrowerPhoneE164: b.phoneE164,
    loanNo: loanNo,
    purpose: optionalText(cmd.purpose),
    name: normalizedLoanName(cmd.name),
    kind: ContractKind.interest,
    interestRateBps: cmd.interestRateBps,
    repaymentStyle: cmd.repaymentStyle,
    principalPerPeriod: fixed ? cmd.principalPerPeriod : null,
    sanctioned: cmd.sanctioned,
    upfrontMode: cmd.feeMode,
    upfrontInput: cmd.feeInput,
    upfront: figures.fee,
    netDisbursed: figures.netDisbursed,
    frequency: cmd.frequency,
    preferredWeekday: a.weekday,
    preferredMonthDay: a.monthDay,
    scheduleMonthDays: a.monthDays,
    everyNWeeks: a.everyNWeeks,
    installmentAmount: figures.firstDue,
    baseInstallmentCount: figures.periodCount,
    firstDueDate: cmd.firstDueDate,
    disbursedOn: cmd.disbursedOn,
    guarantor: optionalText(cmd.guarantor),
    notes: optionalText(cmd.notes),
    createdBy: uid,
    createdAt: now,
    updatedAt: now,
  );
  final contract = draft.copyWith(firstDueDate: interestFirstDue(draft));
  return NewContractPlan(
    contract: contract,
    installments: const <Installment>[],
    disbursement: LedgerTransaction(
      id: uuid.v4(),
      contractId: contractId,
      borrowerId: b.id,
      borrowerName: b.name,
      loanNo: loanNo,
      type: TxType.disbursement,
      amount: figures.netDisbursed,
      paidOn: cmd.disbursedOn,
      accountId: cmd.accountId,
      recordedBy: uid,
      recordedByName: cmd.actor.name,
      clientRecordedAt: now,
      deviceId: cmd.actor.deviceId,
    ),
  );
}

/// The op budget [OnboardingPlan.firstBatch] gets inside a batch of
/// [batchLimit] ops: one op is reserved for the `loanOnboarded` activity
/// doc and one per attachment doc saved with the contract (Sprint 10e).
int onboardingFirstBatchLimit(int batchLimit, int attachments) =>
    batchLimit - 1 - attachments;

/// Trimmed text, or null when blank.
String? optionalText(String? value) {
  final v = value?.trim();
  return (v == null || v.isEmpty) ? null : v;
}

/// Contract write paths (Section 2, "4. Write paths"). Each is ONE
/// [WriteBatch] with client uuid v4 ids, so it queues offline and a retry is
/// idempotent. The call waits up to [commitGrace] for the server ack; after
/// that the batch is already in the cache and counts as queued.
class ContractRepository {
  ContractRepository({
    required FirebaseFirestore firestore,
    required Clock clock,
    Uuid uuid = const Uuid(),
    this.commitGrace = const Duration(seconds: 2),
    this.batchLimit = maxOpsPerBatch,
    this.batchMaxItems = maxLedgerItemsPerBatch,
    this.resumeGrace = const Duration(seconds: 20),
  }) : _db = firestore,
       _refs = TypedRefs(firestore),
       _activity = ActivityWriter(firestore),
       _clock = clock,
       _uuid = uuid;

  final FirebaseFirestore _db;
  final TypedRefs _refs;
  final ActivityWriter _activity;
  final Clock _clock;
  final Uuid _uuid;
  final Duration commitGrace;

  /// Ops per batch for the chunked onboarding write.
  final int batchLimit;

  /// Most onboarding payments per batch (production rule budget; see
  /// [maxLedgerItemsPerBatch]).
  final int batchMaxItems;

  /// How long [resumeOnboarding] waits for each batch's server ack.
  final Duration resumeGrace;

  /// Validates the terms, then writes the contract, its N base
  /// installments, the disbursement transaction and the company's
  /// `nextLoanNo` increment. Throws [ValidationFailure] (first error).
  Future<LedgerWriteResult> createContract(CreateContractCommand cmd) {
    final errors = validateCommandTerms(cmd);
    if (errors.isNotEmpty) {
      return Future<LedgerWriteResult>.error(
        ValidationFailure(errors.first.field, errors.first.message),
      );
    }
    try {
      AttachmentRepository.validateFiles(cmd.attachments);
    } on ValidationFailure catch (f) {
      return Future<LedgerWriteResult>.error(f);
    }
    final b = cmd.borrower;
    final now = _clock.nowIst().toUtc();
    final plan = planNewContract(
      cmd: cmd,
      contractId: _uuid.v4(),
      borrowerId: b.id,
      borrowerName: b.name,
      borrowerPhoneE164: b.phoneE164,
      now: now,
      uuid: _uuid,
      disbursementAccountId: cmd.accountId,
    );
    final batch = _db.batch();
    plan.writeTo(batch, _refs, cmd.cid);
    batch.update(_db.doc(FirestorePaths.company(cmd.cid)), <String, Object?>{
      'nextLoanNo': FieldValue.increment(1),
    });
    // Sprint 10e: the agreement photos / PDFs in the same batch, so the
    // rules' `existsAfter(contract)` holds (≤ 10 docs).
    _addContractAttachments(
      (Attachment doc) => batch.set(_refs.attachment(cmd.cid, doc.id), doc),
      cmd.cid,
      plan.contract,
      cmd.attachments,
      cmd.actor,
      now,
    );
    // Sprint 9b: one activity doc in the same batch (≤ 370 ops, ≤ 380 with
    // 10 attachments).
    _activity.addTo(
      batch,
      cmd.cid,
      ActivityBuilder.loanCreated(
        id: _uuid.v4(),
        contract: plan.contract,
        actor: cmd.actor.activity,
        now: now,
        attachments: cmd.attachments.length,
      ),
    );
    return _commit(batch, plan.contract.id, 'contract create');
  }

  /// Owner only: creates and disburses an interest-per-period loan in ONE
  /// batch: the contract (`kind: interest`, no installment docs), the
  /// disbursement of sanctioned − fee, the company's `nextLoanNo`
  /// increment, the attachment docs and one `loanCreated` activity entry
  /// (`meta.kind` / `rateBps` / `style`). Throws [PermissionDeniedFailure]
  /// / [ValidationFailure] (first error); nothing is written then.
  Future<LedgerWriteResult> createInterestLoan(CreateInterestLoanCommand cmd) {
    if (cmd.actor.role != Role.owner) {
      return Future<LedgerWriteResult>.error(const PermissionDeniedFailure());
    }
    final errors = cmd.errors;
    if (errors.isNotEmpty) {
      return Future<LedgerWriteResult>.error(
        ValidationFailure(errors.first.field, errors.first.message),
      );
    }
    try {
      AttachmentRepository.validateFiles(cmd.attachments);
    } on ValidationFailure catch (f) {
      return Future<LedgerWriteResult>.error(f);
    }
    final now = _clock.nowIst().toUtc();
    final plan = planInterestLoan(
      cmd: cmd,
      contractId: _uuid.v4(),
      now: now,
      uuid: _uuid,
    );
    final batch = _db.batch();
    plan.writeTo(batch, _refs, cmd.cid);
    batch.update(_db.doc(FirestorePaths.company(cmd.cid)), <String, Object?>{
      'nextLoanNo': FieldValue.increment(1),
    });
    _addContractAttachments(
      (Attachment doc) => batch.set(_refs.attachment(cmd.cid, doc.id), doc),
      cmd.cid,
      plan.contract,
      cmd.attachments,
      cmd.actor,
      now,
    );
    _activity.addTo(
      batch,
      cmd.cid,
      ActivityBuilder.loanCreated(
        id: _uuid.v4(),
        contract: plan.contract,
        actor: cmd.actor.activity,
        now: now,
        attachments: cmd.attachments.length,
      ),
    );
    return _commit(batch, plan.contract.id, 'interest loan create');
  }

  /// Owner only: onboards an existing, in-progress loan. Writes the
  /// contract (origin onboarded, original dates), its N base installments,
  /// the disbursement dated on the original `disbursedOn`, the company's
  /// `nextLoanNo` increment and the first ≤ 100 past payments (origin
  /// onboarding) in ONE batch; when more payments remain, that batch also
  /// writes the durable sync list (`onboardingQueues/{contractId}`). The
  /// rest is written by [resumeOnboarding] once batch 1 is on the server
  /// (later batches are never fired blindly: production evaluates them
  /// before batch 1 lands and denies them). The batch-1 `totalPaidPaise`
  /// increment equals Σ of its payments. Throws [PermissionDeniedFailure]
  /// / [ValidationFailure] (first error).
  Future<LedgerWriteResult> onboardContract(OnboardContractCommand cmd) {
    if (cmd.role != Role.owner) {
      return Future<LedgerWriteResult>.error(const PermissionDeniedFailure());
    }
    final errors = validateOnboardCommand(cmd);
    if (errors.isNotEmpty) {
      return Future<LedgerWriteResult>.error(
        ValidationFailure(errors.first.field, errors.first.message),
      );
    }
    try {
      AttachmentRepository.validateFiles(cmd.attachments);
    } on ValidationFailure catch (f) {
      return Future<LedgerWriteResult>.error(f);
    }
    final b = cmd.borrower;
    final now = _clock.nowIst().toUtc();
    final plan = planOnboarding(
      terms: cmd,
      pastPayments: cmd.pastPayments,
      today: cmd.today,
      previousRef: cmd.previousRef,
      stampAccounts: cmd.stampAccounts,
      defaultBankAccountId: cmd.defaultBankAccountId,
      contractId: _uuid.v4(),
      borrowerId: b.id,
      borrowerName: b.name,
      borrowerPhoneE164: b.phoneE164,
      now: now,
      uuid: _uuid,
    );
    // Sprint 9b: batch 1 reserves one op for the single activity doc that
    // summarises the whole onboarding; resumed batches write none.
    // Sprint 10e: it also reserves one op per attachment doc, which must
    // ride with the contract (`existsAfter`); fewer past payments then fit
    // in batch 1 and the rest go to the sync list.
    final first = plan.firstBatch(
      _db,
      cmd.cid,
      limit: onboardingFirstBatchLimit(batchLimit, cmd.attachments.length),
      maxItems: batchMaxItems,
    );
    _addContractAttachments(
      (Attachment doc) => first.set(_refs.attachment(cmd.cid, doc.id), doc),
      cmd.cid,
      plan.contract,
      cmd.attachments,
      cmd.actor,
      now,
    );
    _activity.addTo(
      first,
      cmd.cid,
      ActivityBuilder.loanOnboarded(
        id: _uuid.v4(),
        contract: plan.contract,
        paymentCount: plan.payments.length,
        onboardedTotal: plan.totalCollected,
        actor: LedgerActor(
          uid: cmd.actor.uid,
          name: cmd.actor.name,
          deviceId: cmd.actor.deviceId,
          role: cmd.role ?? cmd.actor.role,
        ).activity,
        now: now,
        attachments: cmd.attachments.length,
      ),
    );
    return awaitServerAck(
      first.commit(),
      commitGrace,
      'onboarding batch 1',
    ).then((WriteOutcome o) => LedgerWriteResult(plan.contract.id, o));
  }

  /// Owner only: writes the queued payments of onboarding [contractId]
  /// (its sync list), but only once batch 1 is on the server.
  ///
  /// 1. Server reads (never the cache) of the queue and the contract: no
  ///    queue, a finished one, or a contract not on the server yet → stop.
  /// 2. A server read of the contract's transactions; queued ids that
  ///    already exist are skipped (idempotent across devices and retries).
  /// 3. The rest is written in balanced batches of at most
  ///    [batchMaxItems] payments, **one at a time**, each awaited (up to
  ///    [resumeGrace]) before the next; every batch increments
  ///    `totalPaidPaise` by exactly its own payments. Before EACH batch the
  ///    queue and the contract are re-read from the server; a queue that is
  ///    no longer pending or a contract that is no longer active (Cancel
  ///    won the race) stops the run. The rules also deny an onboarding
  ///    payment on a cancelled contract.
  /// 4. When all have landed, the queue is marked `complete` (entries stay;
  ///    the doc is never deleted).
  ///
  /// A denied batch is retried once at once ([isRetry]): the retry re-reads
  /// and skips what already landed; a second denial returns
  /// [ResumeOutcome.denied].
  ///
  /// A cancelled / closed / rolled-over contract stops the resumer. Being
  /// offline (a failed server read or an un-acked batch) returns
  /// [ResumeOutcome.offline]; the next trigger continues. If two devices
  /// race, a batch that re-sends an existing id is denied as a whole (a
  /// transaction can't be overwritten), so totals stay balanced.
  Future<ResumeOutcome> resumeOnboarding(
    ResumeOnboardingCommand cmd, {
    bool isRetry = false,
  }) async {
    if (cmd.role != Role.owner) return ResumeOutcome.notOwner;
    const server = GetOptions(source: Source.server);
    final queueRef = _db.doc(
      FirestorePaths.onboardingQueue(cmd.cid, cmd.contractId),
    );
    final contractRef = _refs.contract(cmd.cid, cmd.contractId);
    final OnboardingQueue queue;
    final Contract contract;
    final Set<String> existing;
    try {
      final q = await queueRef.get(server);
      final data = q.data();
      if (!q.exists || data == null) return ResumeOutcome.nothingQueued;
      queue = OnboardingQueue.fromFirestore(data);
      if (!queue.isPending) return ResumeOutcome.nothingQueued;
      final c = await contractRef.get(server);
      final cd = c.data();
      if (!c.exists || cd == null) return ResumeOutcome.notReady;
      contract = cd;
      if (!contract.isActive) return ResumeOutcome.stopped;
      final txs = await _refs
          .transactions(cmd.cid)
          .where('contractId', isEqualTo: cmd.contractId)
          .get(server);
      existing = <String>{for (final d in txs.docs) d.id};
    } on FirebaseException catch (e) {
      developer.log('resume read failed: ${e.code}', name: 'ledger.writes');
      return ResumeOutcome.offline;
    }

    final missing = <QueuedPayment>[
      for (final e in queue.entries)
        if (!existing.contains(e.id)) e,
    ];
    final now = _clock.nowIst().toUtc();
    final room = batchMaxItems < batchLimit - 1
        ? batchMaxItems
        : batchLimit - 1;
    for (final group in onboardingChunks(missing, maxItems: room)) {
      // F1 (attempt 5): re-check on the server before EVERY batch, so a
      // Cancel (queue → cancelled, contract → cancelled) that landed
      // between batches stops the resumer at once.
      try {
        final qs = await queueRef.get(server);
        final qd = qs.data();
        if (qd == null || !OnboardingQueue.fromFirestore(qd).isPending) {
          return ResumeOutcome.stopped;
        }
        final cs = await contractRef.get(server);
        if (cs.data()?.isActive != true) return ResumeOutcome.stopped;
      } on FirebaseException catch (e) {
        developer.log(
          'resume re-check failed: ${e.code}',
          name: 'ledger.writes',
        );
        return ResumeOutcome.offline;
      }
      final sum = Money.sum(group.map((QueuedPayment e) => e.amount));
      final b = _db.batch()
        ..update(
          _db.doc(FirestorePaths.contract(cmd.cid, contract.id)),
          <String, Object?>{
            'totalPaidPaise': FieldValue.increment(sum.paise),
            'updatedAt': Timestamp.fromDate(now),
          },
        );
      for (final e in group) {
        b.set(
          _refs.transaction(cmd.cid, e.id),
          onboardingPaymentTx(
            id: e.id,
            c: contract,
            paidOn: e.paidOn,
            amount: e.amount,
            mode: e.mode,
            reference: e.reference,
            openingBalance: e.openingBalance,
            accountId: e.accountId,
            actor: cmd.actor,
            now: now,
          ),
        );
      }
      final WriteOutcome o;
      try {
        o = await awaitServerAck(b.commit(), resumeGrace, 'resume');
      } on PermissionDeniedFailure {
        // F5: typically another device landed some of these ids first (or
        // a Cancel won). Retry once: it re-reads and skips, so it is
        // bounded; a second denial gives up until the next trigger.
        if (isRetry) return ResumeOutcome.denied;
        return resumeOnboarding(cmd, isRetry: true);
      }
      // Still queued: it lands in order when back online; stop here so
      // nothing more is sent before it is confirmed.
      if (o == WriteOutcome.queued) return ResumeOutcome.offline;
    }
    final WriteOutcome done;
    try {
      done = await awaitServerAck(
        queueRef.update(<String, Object?>{
          'status': OnboardingQueueStatus.complete.name,
          'updatedAt': FieldValue.serverTimestamp(),
        }),
        resumeGrace,
        'resume complete',
      );
    } on PermissionDeniedFailure {
      // The queue was cancelled meanwhile (only pending may move).
      return ResumeOutcome.stopped;
    }
    return done == WriteOutcome.synced
        ? ResumeOutcome.complete
        : ResumeOutcome.offline;
  }

  /// Moves `cmd.amount` of the source installment to `cmd.newDueDate`:
  /// source `{rescheduledOutPaise: +x, rescheduledToIds: ∪ new}`, a new
  /// `rescheduled` installment, and a 0-amount `reschedule` audit
  /// transaction. Throws [ValidationFailure] (first error).
  Future<LedgerWriteResult> reschedule(RescheduleCommand cmd) {
    final errors = validateReschedule(
      amount: cmd.amount,
      remaining: cmd.remaining,
      newDueDate: cmd.newDueDate,
      today: cmd.today,
    );
    if (errors.isNotEmpty) {
      return Future<LedgerWriteResult>.error(
        ValidationFailure(errors.first.field, errors.first.message),
      );
    }
    final src = cmd.source;
    final now = _clock.nowIst().toUtc();
    final newId = _uuid.v4();
    final txId = _uuid.v4();
    final uid = cmd.actor.uid;

    final batch = _db.batch()
      ..update(
        _db.doc(FirestorePaths.installment(cmd.cid, src.id)),
        <String, Object?>{
          'rescheduledOutPaise': FieldValue.increment(cmd.amount.paise),
          'rescheduledToIds': FieldValue.arrayUnion(<String>[newId]),
        },
      )
      ..set(
        _refs.installment(cmd.cid, newId),
        Installment(
          id: newId,
          contractId: src.contractId,
          borrowerId: src.borrowerId,
          borrowerName: src.borrowerName,
          loanNo: src.loanNo,
          seq: cmd.maxSeq + 1,
          kind: InstallmentKind.rescheduled,
          dueDate: cmd.newDueDate,
          amountDue: cmd.amount,
          rescheduledFromId: src.id,
          createdBy: uid,
          createdAt: now,
        ),
      )
      ..set(
        _refs.transaction(cmd.cid, txId),
        LedgerTransaction(
          id: txId,
          contractId: src.contractId,
          borrowerId: src.borrowerId,
          borrowerName: src.borrowerName,
          loanNo: src.loanNo,
          type: TxType.reschedule,
          amount: Money.zero,
          paidOn: cmd.today,
          note: optionalText(cmd.note),
          rescheduleInfo: <String, dynamic>{
            'fromInstallmentId': src.id,
            'toInstallmentId': newId,
            'amountPaise': cmd.amount.paise,
            'newDueDate': cmd.newDueDate.toString(),
          },
          recordedBy: uid,
          recordedByName: cmd.actor.name,
          clientRecordedAt: now,
          deviceId: cmd.actor.deviceId,
        ),
      );
    _activity.addTo(
      batch,
      cmd.cid,
      ActivityBuilder.installmentRescheduled(
        id: _uuid.v4(),
        source: src,
        newInstallmentId: newId,
        amount: cmd.amount,
        newDueDate: cmd.newDueDate,
        actor: cmd.actor.activity,
        now: now,
      ),
    );
    return _commit(batch, newId, 'reschedule');
  }

  /// One `parentKind: contract` attachment doc per file of the new
  /// [contract] (no txId), added through [set] to the contract's own batch.
  static void _addContractAttachments(
    void Function(Attachment doc) set,
    String cid,
    Contract contract,
    List<PreparedAttachment> files,
    LedgerActor actor,
    DateTime now,
  ) {
    for (final f in files) {
      set(
        AttachmentRepository.buildDoc(
          cid: cid,
          parent: AttachmentParent.contract(contract),
          file: f,
          actor: actor.activity,
          now: now,
        ),
      );
    }
  }

  /// Owner only: names (or renames) [RenameLoanCommand.contract]; an empty
  /// name clears it, so the loan shows its default "Loan #04 · ₹1,50,000".
  /// ONE batch: the contract's `name` (deleted when cleared), `renamedAt`
  /// (server time, which the rules check), `renamedByName` and
  /// `updatedAt`, plus one `loanRenamed` activity entry. Queues offline.
  /// A rename that changes nothing writes nothing (null). Throws
  /// [PermissionDeniedFailure] / [ValidationFailure].
  Future<LedgerWriteResult?> renameLoan(RenameLoanCommand cmd) {
    if (cmd.actor.role != Role.owner) {
      return Future<LedgerWriteResult?>.error(const PermissionDeniedFailure());
    }
    final error = loanNameError(cmd.name);
    if (error != null) {
      return Future<LedgerWriteResult?>.error(
        ValidationFailure(loanNameField, error),
      );
    }
    final c = cmd.contract;
    final name = normalizedLoanName(cmd.name);
    if (name == normalizedLoanName(c.name)) {
      return Future<LedgerWriteResult?>.value();
    }
    final now = _clock.nowIst().toUtc();
    final batch = _db.batch();
    batch.update(_refs.contract(cmd.cid, c.id), <String, Object?>{
      'name': name ?? FieldValue.delete(),
      'renamedAt': FieldValue.serverTimestamp(),
      'renamedByName': cmd.actor.name,
      'updatedAt': Timestamp.fromDate(now),
    });
    _activity.addTo(
      batch,
      cmd.cid,
      ActivityBuilder.loanRenamed(
        id: _uuid.v4(),
        contract: c,
        before: loanName(c),
        after: name ?? defaultLoanName(c.loanNo, c.sanctioned),
        actor: cmd.actor.activity,
        now: now,
      )!,
    );
    return _commit(batch, c.id, 'loan rename');
  }

  Future<LedgerWriteResult> _commit(
    WriteBatch batch,
    String id,
    String what,
  ) async => LedgerWriteResult(
    id,
    await awaitServerAck(batch.commit(), commitGrace, what),
  );
}
