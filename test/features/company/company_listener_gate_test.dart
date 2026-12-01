// Regression tests for the 2026-11-30 E2E bug: right after "Create company
// & continue" the company-scoped listeners were attached before the
// register batch reached the server and got PERMISSION_DENIED. The
// keepAlive `activeCompanyProvider` never re-attached, `nextLoanNo` stayed
// at the cached 0, and a new loan and an onboarded loan both got #01.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/sync/resilient_stream.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/core/time/today_provider.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/auth/application/device_id_provider.dart';
import 'package:nordic_ledger/features/auth/application/session_controller.dart';
import 'package:nordic_ledger/features/borrowers/application/borrower_providers.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/contracts/application/contract_draft.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/contracts/application/ledger_providers.dart';
import 'package:nordic_ledger/features/contracts/application/loan_number.dart';
import 'package:nordic_ledger/features/contracts/application/onboarding_resumer.dart';
import 'package:nordic_ledger/features/contracts/data/ledger_snapshot_repository.dart';
import 'package:nordic_ledger/features/contracts/data/onboarding_queue.dart';
import 'package:nordic_ledger/features/dashboard/application/portfolio_providers.dart';
import 'package:nordic_ledger/features/onboarding/application/onboarding_providers.dart';
import 'package:nordic_ledger/features/onboarding/data/company_repository.dart';

import '../../domain/ledger/ledger_fixtures.dart';
import '../auth/auth_fakes.dart';
import '../borrowers/borrower_test_support.dart' show borrowerDoc;
import '../onboarding/onboarding_test_support.dart';

const String _uid = 'uid-asha';

FirebaseException _denied() => FirebaseException(
  plugin: 'cloud_firestore',
  code: 'permission-denied',
  message: 'Missing or insufficient permissions.',
);

/// The real repository on fake Firestore, plus: a register that can be held
/// before the "server ack", a count of company-doc attaches, and an
/// optional scripted company-doc stream.
final class _CompanyRepo extends CompanyRepository {
  _CompanyRepo(AuthHarness h, {this.scripted = false})
    : super(firestore: h.db, clock: h.clock);

  final bool scripted;
  Completer<void>? ack;
  final Map<String, int> companyAttaches = <String, int>{};
  final List<StreamController<Company?>> companyStreams =
      <StreamController<Company?>>[];

  @override
  Future<String> registerCompany({
    required String uid,
    required String name,
    String? city,
    String? phoneE164,
    required String ownerDisplayName,
    String? ownerPhoneE164,
    String? companyId,
    String deviceId = '',
  }) async {
    final cid = await super.registerCompany(
      uid: uid,
      name: name,
      city: city,
      phoneE164: phoneE164,
      ownerDisplayName: ownerDisplayName,
      ownerPhoneE164: ownerPhoneE164,
      companyId: companyId,
    );
    // Docs are in the (local) cache; the "server ack" comes later.
    await ack?.future;
    return cid;
  }

  @override
  Stream<Company?> watchCompany(String cid) {
    companyAttaches[cid] = (companyAttaches[cid] ?? 0) + 1;
    if (!scripted) return super.watchCompany(cid);
    final c = StreamController<Company?>();
    companyStreams.add(c);
    return c.stream;
  }
}

/// Counts ledger listener attaches per company.
final class _LedgerRepo extends LedgerSnapshotRepository {
  _LedgerRepo(AuthHarness h) : super(firestore: h.db);

  final List<String> attaches = <String>[];

  @override
  Stream<List<Contract>> watchActiveContracts(String cid) {
    attaches.add('contracts:$cid');
    return super.watchActiveContracts(cid);
  }

  @override
  Stream<List<Installment>> watchActiveInstallments(String cid) {
    attaches.add('installments:$cid');
    return super.watchActiveInstallments(cid);
  }

  @override
  Stream<List<LedgerTransaction>> watchActiveTransactions(String cid) {
    attaches.add('transactions:$cid');
    return super.watchActiveTransactions(cid);
  }

  @override
  Stream<List<Contract>> watchHistoryContracts(String cid) {
    attaches.add('history:$cid');
    return super.watchHistoryContracts(cid);
  }

  @override
  Stream<PendingQueues> watchPendingOnboardingQueues(String cid) {
    attaches.add('queues:$cid');
    return super.watchPendingOnboardingQueues(cid);
  }
}

Future<ProviderContainer> _start(
  AuthHarness h,
  _CompanyRepo repo,
  _LedgerRepo ledger,
) async {
  final c = ProviderContainer(
    overrides: <Override>[
      ...h.overrides,
      companyRepositoryProvider.overrideWithValue(repo),
      ledgerSnapshotRepositoryProvider.overrideWithValue(ledger),
      listenerRetryBackoffProvider.overrideWithValue((_) => Duration.zero),
      memberRetryBackoffProvider.overrideWithValue((_) => Duration.zero),
      deviceIdProvider.overrideWith((Ref ref) async => 'dev-1'),
      ledgerActorNameProvider.overrideWithValue('Asha'),
    ],
  );
  addTearDown(c.dispose);
  // What the shell keeps alive (dashboard, borrowers, resumer).
  c
    ..listen(sessionControllerProvider, (_, _) {})
    ..listen(companyAccessGuardProvider, (_, _) {})
    ..listen(companyGateProvider, (_, _) {})
    ..listen(activeCompanyProvider, (_, _) {})
    ..listen(activeContractsProvider, (_, _) {})
    ..listen(activeInstallmentsProvider, (_, _) {})
    ..listen(activeTransactionsProvider, (_, _) {})
    ..listen(historyContractsProvider, (_, _) {})
    ..listen(borrowersProvider, (_, _) {})
    ..listen(pendingOnboardingQueuesProvider, (_, _) {});
  await pumpEventQueue();
  return c;
}

Future<String> _register(ProviderContainer c) => c
    .read(companyActionsProvider)
    .registerCompany(name: 'Test Finance', ownerDisplayName: 'Asha');

Future<List<int>> _loanNos(AuthHarness h, String cid) async {
  final s = await h.db.collection('companies/$cid/contracts').get();
  return s.docs.map((d) => d.data()['loanNo'] as int).toList()..sort();
}

ContractDraft _terms(CivilDate on) => ContractDraft(
  sanctioned: rs(10000),
  upfrontInput: rs(500).paise,
  installmentAmount: rs(1000),
  frequency: Frequency.weekly,
  weekday: on.addDays(7).weekday,
  firstDueDate: on.addDays(7),
  disbursedOn: on,
);

Future<void> _createLoan(ProviderContainer c, Borrower b) async {
  final today = c.read(todayProvider);
  await c
      .read(contractActionsProvider)
      .create(borrower: b, draft: _terms(today));
  await pumpEventQueue();
}

Future<void> _onboardLoan(ProviderContainer c, Borrower b) async {
  final today = c.read(todayProvider);
  final disbursed = today.addDays(-14);
  await c
      .read(contractActionsProvider)
      .onboard(
        borrower: b,
        sanctioned: rs(10000),
        upfrontMode: UpfrontMode.flat,
        upfrontInput: rs(500).paise,
        installmentAmount: rs(1000),
        frequency: Frequency.weekly,
        preferredWeekday: disbursed.addDays(7).weekday,
        disbursedOn: disbursed,
        firstDueDate: disbursed.addDays(7),
        pastPayments: const <PastPaymentInput>[],
      );
  await pumpEventQueue();
}

void main() {
  group('resilientStream', () {
    test('re-attaches after an error, keeps values flowing, no error '
        'forwarded', () async {
      final sources = <StreamController<int>>[];
      final delays = <int>[];
      final values = <int>[];
      final errors = <Object>[];
      final sub = resilientStream<int>(
        attach: () {
          final s = StreamController<int>();
          sources.add(s);
          return s.stream;
        },
        backoff: (int a) {
          delays.add(a);
          return Duration.zero;
        },
      ).listen(values.add, onError: errors.add);
      addTearDown(sub.cancel);
      await pumpEventQueue();
      sources.last.add(1);
      sources.last.addError(_denied());
      await pumpEventQueue();
      sources.last.add(2);
      await pumpEventQueue();
      expect(values, <int>[1, 2]);
      expect(errors, isEmpty);
      expect(sources, hasLength(2));
      expect(delays, <int>[0]);
    });

    test('bounded: gives up after maxAttempts consecutive failures and '
        'forwards the error', () async {
      var attaches = 0;
      final errors = <Object>[];
      final done = Completer<void>();
      resilientStream<int>(
        attach: () {
          attaches++;
          return Stream<int>.error(_denied());
        },
        backoff: (_) => Duration.zero,
        maxAttempts: 3,
      ).listen(null, onError: errors.add, onDone: done.complete);
      await done.future;
      expect(attaches, 4, reason: 'first attach + 3 retries');
      expect(errors, hasLength(1));
    });

    test('a cache value then a denial does not reset the backoff', () async {
      final delays = <int>[];
      var n = 0;
      final sub = resilientStream<int>(
        attach: () async* {
          yield n++;
          throw _denied();
        },
        backoff: (int a) {
          delays.add(a);
          return Duration.zero;
        },
        maxAttempts: 4,
      ).listen(null, onError: (_) {});
      addTearDown(sub.cancel);
      await pumpEventQueue();
      expect(delays, <int>[0, 1, 2, 3]);
    });
  });

  group('company-scoped listeners after register', () {
    late AuthHarness h;

    setUp(() => h = AuthHarness(signedIn: kAsha));

    test('nothing company-scoped is attached while the register batch is '
        'pending; everything attaches after the ack', () async {
      final repo = _CompanyRepo(h)..ack = Completer<void>();
      final ledger = _LedgerRepo(h);
      final c = await _start(h, repo, ledger);

      final registering = _register(c);
      await pumpEventQueue();
      final cid = c.read(pendingRegistrationsProvider).single;
      // The local cache already made it the active company...
      expect(c.read(activeCompanyIdProvider).value, cid);
      // ...but no listener on it exists yet.
      expect(repo.companyAttaches[cid], isNull);
      expect(ledger.attaches.where((String a) => a.endsWith(cid)), isEmpty);
      expect(c.read(activeCompanyProvider).isLoading, isTrue);
      expect(c.read(activeContractsProvider).isLoading, isTrue);

      repo.ack!.complete();
      expect(await registering, cid);
      await pumpEventQueue();

      expect(repo.companyAttaches[cid], 1);
      expect(
        ledger.attaches.where((String a) => a.endsWith(cid)).toSet(),
        <String>{
          'contracts:$cid',
          'installments:$cid',
          'transactions:$cid',
          'history:$cid',
          'queues:$cid',
        },
      );
      expect(c.read(activeCompanyProvider).value?.id, cid);
      expect(c.read(activeCompanyProvider).value?.nextLoanNo, 0);
    });

    test('activeCompany recovers after a PERMISSION_DENIED listener '
        'error', () async {
      await OnboardingFixtures.company(h.db, cid: 'a', name: 'A Co');
      await OnboardingFixtures.membership(h.db, uid: _uid, cid: 'a', name: 'A');
      final repo = _CompanyRepo(h, scripted: true);
      final c = await _start(h, repo, _LedgerRepo(h));
      Company doc(int next) => Company(
        id: 'a',
        name: 'A Co',
        nameLower: 'a co',
        ownerUids: const <String>[_uid],
        nextLoanNo: next,
        createdBy: _uid,
        createdAt: DateTime.utc(2026, 11),
      );

      expect(repo.companyAttaches['a'], 1);
      repo.companyStreams.last.add(doc(0)); // cache
      await pumpEventQueue();
      repo.companyStreams.last.addError(_denied()); // server not ready
      unawaited(repo.companyStreams.last.close()); // the SDK closes it
      await pumpEventQueue();

      expect(repo.companyAttaches['a'], 2, reason: 're-attached');
      expect(c.read(activeCompanyProvider).hasError, isFalse);
      expect(c.read(activeCompanyProvider).value?.nextLoanNo, 0);

      repo.companyStreams.last.add(doc(4)); // server
      await pumpEventQueue();
      expect(c.read(activeCompanyProvider).value?.nextLoanNo, 4);
    });

    test('register, then immediately a new loan and an onboarded loan: '
        '#01 and #02', () async {
      final c = await _start(h, _CompanyRepo(h), _LedgerRepo(h));
      final cid = await _register(c);
      final b = borrowerDoc('b1', 'Anita Sharma', '+919845012890');

      await _createLoan(c, b);
      await _onboardLoan(c, b);

      expect(await _loanNos(h, cid), <int>[1, 2]);
    });

    test('dead company listener stuck at the cached nextLoanNo 0: loans '
        'are still numbered #01, #02, #03 from the cached contracts', () async {
      // The prod failure: the company doc listener delivered the cached
      // doc once and then died (the counter never moves past 0).
      final repo = _CompanyRepo(h, scripted: true);
      final c = await _start(h, repo, _LedgerRepo(h));
      final cid = await _register(c);
      await pumpEventQueue();
      final cached = (await h.db.doc('companies/$cid').get()).data()!;
      expect(cached['nextLoanNo'], 0);
      repo.companyStreams.last.add(
        Company(
          id: cid,
          name: 'Test Finance',
          nameLower: 'test finance',
          ownerUids: const <String>[_uid],
          nextLoanNo: 0,
          createdBy: _uid,
          createdAt: DateTime.utc(2026, 11),
        ),
      );
      await pumpEventQueue();
      final b = borrowerDoc('b1', 'Anita Sharma', '+919845012890');

      await _createLoan(c, b);
      await _onboardLoan(c, b);
      await _createLoan(c, b);

      expect(c.read(activeCompanyProvider).value?.nextLoanNo, 0);
      expect(await _loanNos(h, cid), <int>[1, 2, 3]);
      expect(c.read(nextLoanNoPreviewBaseProvider), 3);
    });
  });

  group('nextLoanNoBaseOf', () {
    Company co(int n) => Company(
      id: 'x',
      name: 'X',
      nameLower: 'x',
      ownerUids: const <String>[],
      nextLoanNo: n,
      createdBy: 'u',
      createdAt: DateTime.utc(2026, 11),
    );

    test('max of the counter and the cached loan numbers', () {
      expect(nextLoanNoBaseOf(company: null, maxCached: 0), 0);
      expect(nextLoanNoBaseOf(company: null, maxCached: 2), 2);
      expect(nextLoanNoBaseOf(company: co(5), maxCached: 2), 5);
      expect(nextLoanNoBaseOf(company: co(0), maxCached: 1), 1);
    });

    test('knownCompany ignores another company, loading and errors', () {
      expect(knownCompany(AsyncData<Company?>(co(1)), 'x')?.nextLoanNo, 1);
      expect(knownCompany(AsyncData<Company?>(co(1)), 'y'), isNull);
      expect(knownCompany(const AsyncLoading<Company?>(), 'x'), isNull);
      expect(
        knownCompany(AsyncError<Company?>(_denied(), StackTrace.empty), 'x'),
        isNull,
      );
    });
  });
}
