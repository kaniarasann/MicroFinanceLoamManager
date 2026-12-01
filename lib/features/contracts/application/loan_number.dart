import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart';
import '../../dashboard/application/portfolio_providers.dart';
import 'ledger_providers.dart';

part 'loan_number.g.dart';

/// How long a new-loan / onboarding / rollover write waits for the company
/// doc when it is not known yet (e.g. right after registering).
const Duration companyDocWait = Duration(seconds: 5);

/// The company doc in [v] if it is a live value for [cid]: not loading (a
/// company switch keeps the previous company's value on the loading
/// state), not an error, and for this company.
Company? knownCompany(AsyncValue<Company?> v, String cid) {
  if (v.isLoading || v.hasError) return null;
  final c = v.value;
  return c != null && c.id == cid ? c : null;
}

/// The highest loan number among the active company's cached contracts
/// (active, closed and rolled over), 0 when none are known. Includes local
/// unsynced creates, because snapshot listeners carry pending writes.
int maxCachedLoanNo(Ref ref) {
  var max = 0;
  for (final AsyncValue<List<Contract>> v in <AsyncValue<List<Contract>>>[
    ref.read(activeContractsProvider),
    ref.read(historyContractsProvider),
  ]) {
    if (v.isLoading || !v.hasValue) continue;
    for (final c in v.requireValue) {
      max = math.max(max, c.loanNo);
    }
  }
  return max;
}

/// The pure rule: the next loan is `base + 1`, where base is the company's
/// counter, but never below the highest loan number already in the cache
/// (a stale or unknown counter must not hand out a used number).
int nextLoanNoBaseOf({required Company? company, required int maxCached}) =>
    math.max(company?.nextLoanNo ?? 0, maxCached);

/// `cachedNextLoanNo` for a write in [cid]. Waits up to [companyDocWait]
/// for the company doc and the contract listeners when they are not loaded
/// yet; then takes [nextLoanNoBaseOf] the counter (if known) and the cached
/// loan numbers. Never silently 0 while loans exist.
Future<int> resolveCachedNextLoanNo(Ref ref, String cid) async {
  var company = knownCompany(ref.read(activeCompanyProvider), cid);
  final waits = <Future<void>>[
    if (company == null)
      ref.read(activeCompanyProvider.future).then((Company? c) {
        if (c != null && c.id == cid) company = c;
      }),
    if (!_loaded(ref.read(activeContractsProvider)))
      ref.read(activeContractsProvider.future),
    if (!_loaded(ref.read(historyContractsProvider)))
      ref.read(historyContractsProvider.future),
  ];
  if (waits.isNotEmpty) {
    try {
      await Future.wait<void>(waits).timeout(companyDocWait);
    } on Object catch (e) {
      developer.log(
        'Company doc or contracts not loaded; numbering from what is cached',
        name: 'contracts',
        error: e,
      );
    }
  }
  return nextLoanNoBaseOf(company: company, maxCached: maxCachedLoanNo(ref));
}

bool _loaded(AsyncValue<Object?> v) => v.hasValue && !v.isLoading;

/// The same base for the form previews ("Loan #NN"), live.
@riverpod
int nextLoanNoPreviewBase(Ref ref) {
  final cid = ref.watch(activeCompanyIdProvider).value;
  if (cid == null) return 0;
  final company = knownCompany(ref.watch(activeCompanyProvider), cid);
  ref
    ..watch(activeContractsProvider)
    ..watch(historyContractsProvider);
  return nextLoanNoBaseOf(company: company, maxCached: maxCachedLoanNo(ref));
}
