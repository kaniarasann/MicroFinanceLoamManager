import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../domain/ledger/vault_accounts.dart';
import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart';

part 'account_stamp.g.dart';

/// How a loan / payment form handles the Vault account (Gate 1).
enum AccountStampMode {
  /// The Vault is not set up: no picker and no `accountId` (E-2).
  none,

  /// An owner: the `AccountPickerField` is shown, pre-filled with
  /// [AccountStamp.defaultFor].
  picker,

  /// A collector (or a role not known yet): no picker; the save stamps
  /// [AccountStamp.defaultFor] silently.
  silent,
}

/// What the save paths stamp on a new disbursement / payment, and whether
/// the account picker is shown. Built only from the company doc
/// (`vaultEnabled`, `defaultBankAccountId`) and the role, never from the
/// owner-only `vault*` collections, so collectors can use it.
final class AccountStamp {
  const AccountStamp({required this.mode, this.defaultBankId});

  /// No Vault: nothing is stamped.
  static const AccountStamp off = AccountStamp(mode: AccountStampMode.none);

  final AccountStampMode mode;

  /// The company's default bank (null: none, so UPI / bank go to Cash).
  final String? defaultBankId;

  /// Whether new disbursements / payments carry an `accountId`.
  bool get stamps => mode != AccountStampMode.none;

  /// Whether the account picker is shown (owners only).
  bool get showPicker => mode == AccountStampMode.picker;

  /// The account a new tx of [type] (and payment [paymentMode]) is stamped
  /// with: null without a Vault and for types that never carry one; Cash
  /// for a disbursement or a cash payment; the default bank (or Cash) for
  /// UPI / bank. See [defaultAccountFor].
  String? defaultFor(TxType type, {PaymentMode? paymentMode}) =>
      defaultAccountFor(
        vaultEnabled: stamps,
        defaultBankId: defaultBankId,
        type: type,
        mode: paymentMode,
      );

  /// The `accountId` a save writes on a new tx of [type] (Gate 1):
  /// - null without a Vault (E-2), whatever was [picked];
  /// - an owner's [picked] account when given;
  /// - otherwise (a collector, or no pick) [defaultFor].
  String? stampFor(TxType type, {PaymentMode? paymentMode, String? picked}) {
    if (!stamps) return null;
    if (showPicker && picked != null) return picked;
    return defaultFor(type, paymentMode: paymentMode);
  }

  @override
  bool operator ==(Object other) =>
      other is AccountStamp &&
      other.mode == mode &&
      other.defaultBankId == defaultBankId;

  @override
  int get hashCode => Object.hash(mode, defaultBankId);

  @override
  String toString() => 'AccountStamp($mode, $defaultBankId)';
}

/// Pure rule behind [accountStampProvider]; also usable at save time with
/// a freshly read [company].
AccountStamp accountStampFor({required Company? company, required Role? role}) {
  if (company == null || !company.vaultEnabled) return AccountStamp.off;
  return AccountStamp(
    mode: role == Role.owner
        ? AccountStampMode.picker
        : AccountStampMode.silent,
    defaultBankId: company.defaultBankAccountId,
  );
}

/// The active company's [AccountStamp]. Reads `activeCompany` (which every
/// member can read) and `currentRole` only, so it never opens a Vault
/// listener. [AccountStamp.off] while the company doc is loading.
@Riverpod(keepAlive: true)
AccountStamp accountStamp(Ref ref) {
  final company = ref.watch(
    // Only a delivered doc: while a switched-to company loads, Riverpod
    // still holds the previous company's value (Sprint 4 Tester bug 1).
    activeCompanyProvider.select(
      (AsyncValue<Company?> a) => a is AsyncData<Company?> ? a.value : null,
    ),
  );
  return accountStampFor(
    company: company,
    role: ref.watch(currentRoleProvider),
  );
}

/// How long a save waits for the company doc's first delivery before it
/// gives up and stamps nothing (it is normally in the cache at once).
const Duration accountStampWait = Duration(seconds: 3);

/// The [AccountStamp] for a save happening now. Unlike
/// [accountStampProvider] (which is [AccountStamp.off] while the company
/// doc is loading), this waits for the company doc (up to
/// [accountStampWait]), so a payment saved in the first instant after
/// launch still gets the default-bank stamp (Sprint 2 known limitation).
Future<AccountStamp> readAccountStamp(Ref ref) async {
  final role = ref.read(currentRoleProvider);
  final current = ref.read(activeCompanyProvider);
  if (current is AsyncData<Company?>) {
    return accountStampFor(company: current.value, role: role);
  }
  // Listen (not just read) while waiting: a provider nobody listens to is
  // paused and would never deliver.
  final done = Completer<Company?>();
  final sub = ref.listen<AsyncValue<Company?>>(activeCompanyProvider, (
    AsyncValue<Company?>? _,
    AsyncValue<Company?> next,
  ) {
    // Complete only on a delivered doc (an error means: stamp nothing).
    // A loading state may still carry the previous company's value.
    if (done.isCompleted) return;
    if (next is AsyncData<Company?>) {
      done.complete(next.value);
    } else if (next is AsyncError<Company?>) {
      done.complete(null);
    }
  }, fireImmediately: true);
  final Company? company;
  try {
    company = await done.future.timeout(
      accountStampWait,
      // Never fall back to a stale value: no doc → no stamp (E-3 fallback).
      onTimeout: () => null,
    );
  } finally {
    sub.close();
  }
  return accountStampFor(
    company: company,
    role: ref.read(currentRoleProvider) ?? role,
  );
}
