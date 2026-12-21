import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/firebase/firebase_providers.dart';
import '../../../core/money/money.dart';
import '../../../core/time/clock_provider.dart';
import '../../../domain/models/models.dart';
import '../../contracts/application/contract_draft.dart';
import '../../contracts/application/contract_providers.dart';
import '../../contracts/application/loan_number.dart';
import '../../payments/application/payment_providers.dart';
import '../../vault/application/account_stamp.dart';
import '../data/rollover_repository.dart';

part 'rollover_providers.g.dart';

@Riverpod(keepAlive: true)
RolloverRepository rolloverRepository(Ref ref) => RolloverRepository(
  firestore: ref.watch(firestoreProvider),
  clock: ref.watch(clockProvider),
);

/// Rollover use-case (owner only; the rules enforce it).
@Riverpod(keepAlive: true)
RolloverActions rolloverActions(Ref ref) => RolloverActions(ref);

class RolloverActions {
  RolloverActions(this._ref);

  final Ref _ref;

  /// Closes [view]'s contract into a new one with [draft]'s terms
  /// (disbursed on the draft's date, normally today). Returns the new id.
  /// [accountId] is the owner's pick for the net cash payout (Gate 1); it
  /// is dropped when the net cash is ₹0 (no disbursement tx).
  Future<LedgerWriteResult> rollover({
    required ContractView view,
    required ContractDraft draft,
    String? accountId,
  }) async {
    final actor = await readLedgerActor(_ref);
    final cid = requireActiveCid(_ref);
    final loanBase = await resolveCachedNextLoanNo(_ref, cid);
    final stamp = await readAccountStamp(_ref);
    final c = view.contract;
    return _ref
        .read(rolloverRepositoryProvider)
        .rollover(
          RolloverCommand(
            cid: cid,
            old: view.snapshot,
            sanctioned: draft.sanctioned ?? Money.zero,
            upfrontMode: draft.upfrontMode,
            upfrontInput: draft.upfrontInput ?? 0,
            installmentAmount: draft.installmentAmount ?? Money.zero,
            frequency: draft.frequency,
            preferredWeekday: draft.weekday,
            preferredMonthDay: draft.monthDay,
            scheduleMonthDays: draft.monthDays,
            everyNWeeks: draft.everyNWeeks,
            firstDueDate: draft.firstDueDate,
            disbursedOn: draft.disbursedOn,
            cachedNextLoanNo: loanBase,
            actor: actor,
            guarantor: c.guarantor,
            purpose: c.purpose,
            accountId: stamp.stampFor(TxType.disbursement, picked: accountId),
          ),
        );
  }
}
