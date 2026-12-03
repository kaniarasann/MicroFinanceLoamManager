import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/money/money.dart';
import '../../../core/time/civil_date.dart';
import '../../../core/time/clock_provider.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/attachments/prepared_attachment.dart';
import '../../../domain/ledger/ledger.dart';
import '../../../domain/models/models.dart';
import '../../attachments/application/attachment_providers.dart'
    show runWithAttachments;
import '../../auth/application/device_id_provider.dart';
import '../../auth/application/session_controller.dart';
import '../../company/application/company_providers.dart';
import '../data/contract_repository.dart';
import 'contract_draft.dart';
import 'loan_number.dart';
import 'onboarding_resumer.dart';
import 'ledger_providers.dart';

part 'contract_providers.g.dart';

@Riverpod(keepAlive: true)
ContractRepository contractRepository(Ref ref) => ContractRepository(
  firestore: ref.watch(firestoreProvider),
  clock: ref.watch(clockProvider),
);

/// One contract of the active company, any status (live).
@riverpod
Stream<Contract?> contractDoc(Ref ref, String contractId) {
  final repo = ref.watch(ledgerSnapshotRepositoryProvider);
  return watchCompanyScoped<Contract?>(
    ref,
    label: 'contract',
    none: null,
    attach: (String cid) => repo.watchContract(cid, contractId),
  );
}

/// One contract's stored installments (live).
@riverpod
Stream<List<Installment>> contractInstallments(Ref ref, String contractId) {
  final repo = ref.watch(ledgerSnapshotRepositoryProvider);
  return watchCompanyScoped<List<Installment>>(
    ref,
    label: 'contract installments',
    none: const <Installment>[],
    attach: (String cid) => repo.watchContractInstallments(cid, contractId),
  );
}

/// One contract's transactions (live).
@riverpod
Stream<List<LedgerTransaction>> contractTransactions(
  Ref ref,
  String contractId,
) {
  final repo = ref.watch(ledgerSnapshotRepositoryProvider);
  return watchCompanyScoped<List<LedgerTransaction>>(
    ref,
    label: 'contract transactions',
    none: const <LedgerTransaction>[],
    attach: (String cid) => repo.watchContractTransactions(cid, contractId),
  );
}

/// Whether one contract's transactions are server-confirmed on this
/// device (not from cache, no pending writes). False until known.
@riverpod
Stream<bool> contractTransactionsConfirmed(Ref ref, String contractId) {
  final repo = ref.watch(ledgerSnapshotRepositoryProvider);
  return watchCompanyScoped<bool>(
    ref,
    label: 'contract sync state',
    none: false,
    attach: (String cid) =>
        repo.watchContractTransactionsConfirmed(cid, contractId),
  );
}

/// Everything the contract detail screen renders.
final class ContractView {
  ContractView({
    required this.projection,
    required List<Installment> installments,
    required this.transactions,
  }) : installments = <String, Installment>{
         for (final i in installments) i.id: i,
       },
       settlements = rowSettlements(projection, transactions);

  final ContractProjection projection;

  /// Stored installments by id.
  final Map<String, Installment> installments;
  final List<LedgerTransaction> transactions;

  /// Paid rows' cleared date and mode, by installment id.
  final Map<String, RowSettlement> settlements;

  Contract get contract => projection.contract;

  /// Highest stored seq.
  int get maxSeq => installments.values.fold<int>(
    0,
    (int m, Installment i) => i.seq > m ? i.seq : m,
  );

  /// Target dates of the rows moved out of installment [id].
  List<CivilDate> movedTo(String id) => <CivilDate>[
    for (final i in installments.values)
      if (i.rescheduledFromId == id) i.dueDate,
  ]..sort();

  /// Seq of installment [id] (for "Moved from Inst. N").
  int? seqOf(String? id) => id == null ? null : installments[id]?.seq;

  /// "Immediate action" amount: overdue shortfall, else what is due today.
  Money get immediate {
    final p = projection;
    if (p.hasOverdue) return p.overdueAmount;
    final dueToday = p.rows.where(
      (ProjectedRow r) => r.status == RowStatus.dueToday,
    );
    return Money.sum(dueToday.map((ProjectedRow r) => r.remaining));
  }
}

/// The projected contract (any status) with its docs. Data(null) when the
/// contract does not exist.
@riverpod
AsyncValue<ContractView?> contractView(Ref ref, String contractId) {
  final contract = ref.watch(contractDocProvider(contractId));
  final inst = ref.watch(contractInstallmentsProvider(contractId));
  final txs = ref.watch(contractTransactionsProvider(contractId));
  final today = ref.watch(todayProvider);
  for (final AsyncValue<Object?> v in <AsyncValue<Object?>>[
    contract,
    inst,
    txs,
  ]) {
    if (v.hasError) {
      return AsyncError<ContractView?>(
        v.error!,
        v.stackTrace ?? StackTrace.current,
      );
    }
    if (!v.hasValue) return const AsyncLoading<ContractView?>();
  }
  final c = contract.requireValue;
  if (c == null) return const AsyncData<ContractView?>(null);
  final installments = inst.requireValue;
  final transactions = txs.requireValue;
  return AsyncData<ContractView?>(
    ContractView(
      projection: projectContract(
        contract: c,
        installments: installments,
        transactions: transactions,
        today: today,
      ),
      installments: installments,
      transactions: transactions,
    ),
  );
}

/// Timeline filter chips.
enum TimelineFilter {
  all('All'),
  missed('Missed'),
  upcoming('Upcoming'),
  paid('Paid');

  const TimelineFilter(this.label);

  final String label;

  bool matches(ProjectedRow r) => switch (this) {
    TimelineFilter.all => true,
    TimelineFilter.missed => r.status == RowStatus.overdue,
    TimelineFilter.upcoming =>
      r.status == RowStatus.dueToday ||
          r.status == RowStatus.upcoming ||
          r.status == RowStatus.planned,
    TimelineFilter.paid => r.status == RowStatus.paid,
  };
}

/// `recordedByName` for ledger writes: the member doc's display name, else
/// the signed-in account's.
@Riverpod(keepAlive: true)
String ledgerActorName(Ref ref) =>
    ref.watch(currentMemberProvider)?.displayName ??
    ref.watch(
      sessionControllerProvider.select((SessionState s) => s.user?.displayName),
    ) ??
    '';

/// The active company id for a ledger write (throws when none).
String requireActiveCid(Ref ref) {
  final cid = ref.read(activeCompanyIdProvider).value;
  if (cid == null) throw StateError('No active company');
  return cid;
}

/// Who is writing now: uid, `recordedByName` and this install's device id.
Future<LedgerActor> readLedgerActor(Ref ref) async {
  final uid = ref.read(currentUidProvider);
  if (uid == null) throw StateError('Not signed in');
  final name = ref.read(ledgerActorNameProvider);
  final device = await ref.read(deviceIdProvider.future);
  return LedgerActor(
    uid: uid,
    name: name,
    deviceId: device,
    role: ref.read(currentRoleProvider) ?? Role.collector,
  );
}

/// [readLedgerActor] as an activity actor (non-ledger writes: borrowers,
/// members, invites).
Future<ActivityActor> readActivityActor(Ref ref) async =>
    (await readLedgerActor(ref)).activity;

/// Contract use-cases. Create is owner only; reschedule is owner or
/// collector (the rules enforce both).
@Riverpod(keepAlive: true)
ContractActions contractActions(Ref ref) => ContractActions(ref);

class ContractActions {
  ContractActions(this._ref);

  final Ref _ref;

  String get _cid => requireActiveCid(_ref);

  Future<LedgerActor> _actor() => readLedgerActor(_ref);

  Future<LedgerWriteResult> create({
    required Borrower borrower,
    required ContractDraft draft,
    String? guarantor,
    String? notes,
    String? purpose,
    List<PreparedAttachment> attachments = const <PreparedAttachment>[],
  }) async {
    final actor = await _actor();
    final cid = _cid;
    final loanBase = await resolveCachedNextLoanNo(_ref, cid);
    // [attachments] are copied to the outbox first; their docs ride in the
    // contract's batch (a copy failure writes nothing).
    return runWithAttachments<LedgerWriteResult>(
      _ref,
      cid: cid,
      files: attachments,
      commit: () => _ref
          .read(contractRepositoryProvider)
          .createContract(
            CreateContractCommand(
              cid: cid,
              borrower: borrower,
              sanctioned: draft.sanctioned ?? Money.zero,
              upfrontMode: draft.upfrontMode,
              upfrontInput: draft.upfrontInput ?? 0,
              installmentAmount: draft.installmentAmount ?? Money.zero,
              frequency: draft.frequency,
              preferredWeekday: draft.weekday,
              preferredMonthDay: draft.monthDay,
              firstDueDate: draft.firstDueDate,
              disbursedOn: draft.disbursedOn,
              cachedNextLoanNo: loanBase,
              actor: actor,
              guarantor: guarantor,
              notes: notes,
              purpose: purpose,
              attachments: attachments,
            ),
          ),
    );
  }

  /// Owner only: onboard an existing loan with its original dates and the
  /// past payments (itemised, or an opening total already spread with
  /// `spreadOpeningTotal`). "Today" is `todayProvider`'s IST date.
  Future<LedgerWriteResult> onboard({
    required Borrower borrower,
    required Money sanctioned,
    required UpfrontMode upfrontMode,
    required int upfrontInput,
    required Money installmentAmount,
    required Frequency frequency,
    required CivilDate disbursedOn,
    required CivilDate firstDueDate,
    required List<PastPaymentInput> pastPayments,
    int? preferredWeekday,
    int? preferredMonthDay,
    String? previousRef,
    String? guarantor,
    String? notes,
    String? purpose,
    List<PreparedAttachment> attachments = const <PreparedAttachment>[],
  }) async {
    final actor = await _actor();
    final cid = _cid;
    final loanBase = await resolveCachedNextLoanNo(_ref, cid);
    final r = await runWithAttachments<LedgerWriteResult>(
      _ref,
      cid: cid,
      files: attachments,
      commit: () => _ref
          .read(contractRepositoryProvider)
          .onboardContract(
            OnboardContractCommand(
              cid: cid,
              borrower: borrower,
              sanctioned: sanctioned,
              upfrontMode: upfrontMode,
              upfrontInput: upfrontInput,
              installmentAmount: installmentAmount,
              frequency: frequency,
              preferredWeekday: preferredWeekday,
              preferredMonthDay: preferredMonthDay,
              firstDueDate: firstDueDate,
              disbursedOn: disbursedOn,
              cachedNextLoanNo: loanBase,
              actor: actor,
              role: _ref.read(currentRoleProvider),
              today: _ref.read(todayProvider),
              pastPayments: pastPayments,
              previousRef: previousRef,
              guarantor: guarantor,
              notes: notes,
              purpose: purpose,
              attachments: attachments,
            ),
          ),
    );
    // Batch 1 is on the server: write the queued payments now (the
    // auto-resumer also catches it later, e.g. after going offline).
    if (r.outcome == WriteOutcome.synced) {
      unawaited(_ref.read(onboardingResumerProvider).resume(r.id));
    }
    return r;
  }

  Future<LedgerWriteResult> reschedule({
    required ContractView view,
    required ProjectedRow row,
    required Money amount,
    required CivilDate newDueDate,
    String? note,
  }) async {
    final source = view.installments[row.installmentId];
    if (source == null) throw StateError('Only stored rows can be moved');
    final actor = await _actor();
    return _ref
        .read(contractRepositoryProvider)
        .reschedule(
          RescheduleCommand(
            cid: _cid,
            source: source,
            amount: amount,
            newDueDate: newDueDate,
            remaining: row.remaining,
            maxSeq: view.maxSeq,
            today: _ref.read(todayProvider),
            actor: actor,
            note: note,
          ),
        );
  }
}
