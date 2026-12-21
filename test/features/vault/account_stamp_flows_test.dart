import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/contracts/application/contract_draft.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/contracts/data/contract_repository.dart';
import 'package:nordic_ledger/features/payments/application/payment_providers.dart';
import 'package:nordic_ledger/features/rollover/application/rollover_providers.dart';
import 'package:nordic_ledger/features/vault/application/account_stamp.dart';

import '../payments/payment_test_support.dart';

// Task 9 (Sprint 4): `accountId` through the loan and payment write paths
// (E-1, E-2, Gate 1). Each case drives the real use-case (`*Actions`)
// over fake Firestore and reads the raw tx docs back.

const String _hdfc = 'hdfc';
const String _sbi = 'sbi';

/// Tue 5 Dec 2023: inside the 30-day backdate window of the small loan.
final CivilDate _today = d(2023, 12, 5);

Company _vault({String? defaultBank = _hdfc}) => companyDoc().copyWith(
  vaultEnabled: true,
  defaultBankAccountId: defaultBank,
);

ProviderContainer _container(
  FakeFirebaseFirestore db, {
  Role role = Role.owner,
  Company? company,
  Stream<Company?>? companyStream,
}) {
  final c = ProviderContainer(
    overrides: <Override>[
      if (companyStream == null)
        ...contractOverrides(db, role: role, today: _today, company: company)
      else ...<Override>[
        ...borrowerOverrides(db, role: role, clock: clockAt(_today)),
        activeCompanyProvider.overrideWith((Ref ref) => companyStream),
      ],
    ],
  );
  addTearDown(c.dispose);
  return c;
}

Future<ContractView> _view(FakeFirebaseFirestore db, String id) async {
  final s = await readSnapshot(db, id);
  return ContractView(
    projection: projectAny(
      contract: s.contract,
      installments: s.installments,
      transactions: s.transactions,
      today: _today,
    ),
    installments: s.installments,
    transactions: s.transactions,
  );
}

Future<void> _seed(FakeFirebaseFirestore db, {String id = 'c1'}) async {
  final l = smallLoan();
  await seedLoan(
    db,
    l.contract.copyWith(
      id: id,
      loanNo: id == 'c1' ? 1 : 2,
      borrowerId: anita().id,
    ),
    txs: <LedgerTransaction>[
      for (final t in l.txs) t.copyWith(id: '${t.id}-$id', contractId: id),
    ],
  );
}

Future<List<Map<String, dynamic>>> _txs(
  FakeFirebaseFirestore db,
  TxType type,
) async => <Map<String, dynamic>>[
  for (final d
      in (await db.collection('companies/$kCid/transactions').get()).docs)
    if (d.data()['type'] == type.name && !d.id.startsWith('tx-'))
      <String, dynamic>{...d.data(), 'id': d.id},
];

Future<Map<String, dynamic>> _onePayment(
  FakeFirebaseFirestore db, {
  required Role role,
  required PaymentMode mode,
  Company? company,
  String? picked,
}) async {
  await _seed(db);
  final c = _container(db, role: role, company: company);
  await c
      .read(paymentActionsProvider)
      .record(
        view: await _view(db, 'c1'),
        amount: rs(1000),
        paidOn: _today,
        mode: mode,
        accountId: picked,
      );
  final pays = await _txs(db, TxType.payment);
  expect(pays, hasLength(1));
  return pays.single;
}

ContractDraft _draft({required int sanctionedRs}) => ContractDraft(
  frequency: Frequency.weekly,
  weekday: 2,
  firstDueDate: d(2023, 12, 12),
  disbursedOn: _today,
  sanctioned: rs(sanctionedRs),
  upfrontInput: 0,
  installmentAmount: rs(10000),
);

void main() {
  late FakeFirebaseFirestore db;

  setUp(() => db = FakeFirebaseFirestore());

  group('E-2: no Vault set up', () {
    for (final role in <Role>[Role.owner, Role.collector]) {
      test('a ${role.name} payment writes no accountId key, even if one is '
          'passed', () async {
        final p = await _onePayment(
          db,
          role: role,
          mode: PaymentMode.upi,
          picked: _sbi,
        );
        expect(p.containsKey('accountId'), isFalse);
      });
    }

    test('a new loan writes no accountId key on its disbursement', () async {
      await seedCompany(db);
      final c = _container(db);
      await c
          .read(contractActionsProvider)
          .create(borrower: anita(), draft: _draft(sanctionedRs: 30000));
      final disb = await _txs(db, TxType.disbursement);
      expect(disb, hasLength(1));
      expect(disb.single.containsKey('accountId'), isFalse);
    });
  });

  group('E-1: owner picks', () {
    test('an untouched UPI payment gets the default bank; a cash one Cash; '
        'a pick wins', () async {
      expect(
        (await _onePayment(
          db,
          role: Role.owner,
          mode: PaymentMode.upi,
          company: _vault(),
        ))['accountId'],
        _hdfc,
      );
      db = FakeFirebaseFirestore();
      expect(
        (await _onePayment(
          db,
          role: Role.owner,
          mode: PaymentMode.cash,
          company: _vault(),
        ))['accountId'],
        cashAccountId,
      );
      db = FakeFirebaseFirestore();
      expect(
        (await _onePayment(
          db,
          role: Role.owner,
          mode: PaymentMode.cash,
          company: _vault(),
          picked: _sbi,
        ))['accountId'],
        _sbi,
      );
    });

    test('UPI with no bank account goes to Cash', () async {
      final p = await _onePayment(
        db,
        role: Role.owner,
        mode: PaymentMode.bank,
        company: _vault(defaultBank: null),
      );
      expect(p['accountId'], cashAccountId);
    });

    test('new upfront loan: Cash by default, the pick when given', () async {
      await seedCompany(db);
      final c = _container(db, company: _vault());
      final actions = c.read(contractActionsProvider);
      await actions.create(
        borrower: anita(),
        draft: _draft(sanctionedRs: 30000),
      );
      await actions.create(
        borrower: anita(),
        draft: _draft(sanctionedRs: 40000),
        accountId: _sbi,
      );
      final byAmount = <int, Object?>{
        for (final t in await _txs(db, TxType.disbursement))
          t['amountPaise']! as int: t['accountId'],
      };
      expect(byAmount, <int, Object?>{
        rs(30000).paise: cashAccountId,
        rs(40000).paise: _sbi,
      });
    });

    test(
      'new interest loan: the pick is stamped on its disbursement',
      () async {
        await seedCompany(db);
        final c = _container(db, company: _vault());
        await c
            .read(contractActionsProvider)
            .createInterestLoan(
              borrower: anita(),
              sanctioned: rs(100000),
              interestRateBps: 300,
              repaymentStyle: RepaymentStyle.openEnded,
              frequency: Frequency.monthly,
              preferredMonthDay: 5,
              firstDueDate: d(2024, 1, 5),
              disbursedOn: _today,
              accountId: _hdfc,
            );
        final disb = await _txs(db, TxType.disbursement);
        expect(disb.single['accountId'], _hdfc);
      },
    );
  });

  group('collector stamps silently (Gate 1)', () {
    test('UPI → the default bank; the picked id is ignored', () async {
      final p = await _onePayment(
        db,
        role: Role.collector,
        mode: PaymentMode.upi,
        company: _vault(),
        picked: _sbi,
      );
      expect(p['accountId'], _hdfc);
    });

    test('cash → Cash', () async {
      final p = await _onePayment(
        db,
        role: Role.collector,
        mode: PaymentMode.cash,
        company: _vault(),
      );
      expect(p['accountId'], cashAccountId);
    });

    test('bank with no default bank → Cash (defaultAccountFor)', () async {
      final p = await _onePayment(
        db,
        role: Role.collector,
        mode: PaymentMode.bank,
        company: _vault(defaultBank: null),
      );
      expect(p['accountId'], cashAccountId);
    });

    test(
      'a save before the company doc loads still waits and stamps',
      () async {
        await _seed(db);
        final company = StreamController<Company?>();
        addTearDown(company.close);
        final c = _container(
          db,
          role: Role.collector,
          companyStream: company.stream,
        );
        // The provider says "off" while loading; the save path must not.
        expect(c.read(accountStampProvider), AccountStamp.off);
        final saving = c
            .read(paymentActionsProvider)
            .record(
              view: await _view(db, 'c1'),
              amount: rs(1000),
              paidOn: _today,
              mode: PaymentMode.upi,
            );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        company.add(_vault());
        await saving;
        expect((await _txs(db, TxType.payment)).single['accountId'], _hdfc);
      },
    );

    // Sprint 4 Tester bug 1: after a company switch Riverpod keeps the
    // previous company's doc while the new one loads. Neither the provider
    // nor a save may use it.
    for (final arrives in <bool>[true, false]) {
      test(
        'after a switch, the previous company\'s bank is never stamped '
        '(new doc ${arrives ? 'arrives without a Vault' : 'never arrives'})',
        () async {
          await _seed(db);
          final next = StreamController<Company?>();
          addTearDown(next.close);
          final c = ProviderContainer(
            overrides: <Override>[
              ...borrowerOverrides(
                db,
                role: Role.collector,
                clock: clockAt(_today),
              ),
              activeCompanyProvider.overrideWith(
                (Ref ref) => ref.watch(_switchedProvider)
                    ? next.stream
                    : Stream<Company?>.value(_vault(defaultBank: 'bank-of-a')),
              ),
            ],
          );
          addTearDown(c.dispose);
          final keep = c.listen(activeCompanyProvider, (_, _) {});
          addTearDown(keep.close);
          await c.read(activeCompanyProvider.future);
          expect(c.read(accountStampProvider).defaultBankId, 'bank-of-a');

          c.read(_switchedProvider.notifier).flip();
          await Future<void>.delayed(Duration.zero);
          expect(c.read(activeCompanyProvider).isLoading, isTrue);
          expect(c.read(accountStampProvider), AccountStamp.off);

          final saving = c
              .read(paymentActionsProvider)
              .record(
                view: await _view(db, 'c1'),
                amount: rs(1000),
                paidOn: _today,
                mode: PaymentMode.upi,
              );
          if (arrives) {
            await Future<void>.delayed(const Duration(milliseconds: 20));
            next.add(companyDoc());
          }
          await saving;
          final pay = (await _txs(db, TxType.payment)).single;
          expect(pay.containsKey('accountId'), isFalse);
        },
      );
    }
  });

  test('combined payment: one account copied onto every part', () async {
    await _seed(db);
    await _seed(db, id: 'c2');
    final c = _container(db, company: _vault());
    await c
        .read(paymentActionsProvider)
        .recordCombined(
          borrower: anita(),
          parts: <(ContractView, Money)>[
            (await _view(db, 'c1'), rs(1000)),
            (await _view(db, 'c2'), rs(2000)),
          ],
          paidOn: _today,
          mode: PaymentMode.upi,
          accountId: _sbi,
        );
    final pays = await _txs(db, TxType.payment);
    expect(pays, hasLength(2));
    expect(
      pays.map((Map<String, dynamic> p) => p['accountId']).toSet(),
      <Object?>{_sbi},
    );
    expect(
      pays.map((Map<String, dynamic> p) => p['groupId']).toSet(),
      hasLength(1),
    );
  });

  test(
    'combined payment by a collector: the default bank on every part',
    () async {
      await _seed(db);
      await _seed(db, id: 'c2');
      final c = _container(db, role: Role.collector, company: _vault());
      await c
          .read(paymentActionsProvider)
          .recordCombined(
            borrower: anita(),
            parts: <(ContractView, Money)>[
              (await _view(db, 'c1'), rs(1000)),
              (await _view(db, 'c2'), rs(2000)),
            ],
            paidOn: _today,
            mode: PaymentMode.upi,
          );
      final pays = await _txs(db, TxType.payment);
      expect(
        pays.map((Map<String, dynamic> p) => p['accountId']).toList(),
        <Object?>[_hdfc, _hdfc],
      );
    },
  );

  group('rollover', () {
    test('net cash > 0: the new disbursement carries the pick; the '
        'settlement carries none', () async {
      await _seed(db);
      final c = _container(db, company: _vault());
      await c
          .read(rolloverActionsProvider)
          .rollover(
            view: await _view(db, 'c1'),
            draft: _draft(sanctionedRs: 50000),
            accountId: _sbi,
          );
      final disb = await _txs(db, TxType.disbursement);
      expect(disb.single['amountPaise'], rs(20000).paise);
      expect(disb.single['accountId'], _sbi);
      final settle = await _txs(db, TxType.rolloverSettlement);
      expect(settle.single.containsKey('accountId'), isFalse);
    });

    test('net cash ₹0: no disbursement, so no account anywhere', () async {
      await _seed(db);
      final c = _container(db, company: _vault());
      await c
          .read(rolloverActionsProvider)
          .rollover(
            view: await _view(db, 'c1'),
            draft: _draft(sanctionedRs: 30000),
            accountId: _sbi,
          );
      expect(await _txs(db, TxType.disbursement), isEmpty);
      final all =
          (await db.collection('companies/$kCid/transactions').get()).docs;
      expect(all.where((d) => d.data().containsKey('accountId')), isEmpty);
    });
  });

  group('onboarding auto-stamp (computed once at plan time)', () {
    final today = d(2026, 11, 24);
    OnboardContractCommand cmd({required bool stamp}) => OnboardContractCommand(
      cid: kCid,
      borrower: anita(),
      sanctioned: rs(100000),
      upfrontMode: UpfrontMode.flat,
      upfrontInput: 0,
      installmentAmount: rs(10000),
      frequency: Frequency.weekly,
      preferredWeekday: 2,
      firstDueDate: d(2026, 9, 1),
      disbursedOn: d(2026, 8, 25),
      cachedNextLoanNo: 3,
      actor: kActor,
      role: Role.owner,
      today: today,
      stampAccounts: stamp,
      defaultBankAccountId: stamp ? _hdfc : null,
      pastPayments: <PastPaymentInput>[
        for (var i = 0; i < 5; i++)
          PastPaymentInput(
            paidOn: d(2026, 9, 1).addDays(7 * i),
            amount: rs(10000),
            mode: i.isEven ? PaymentMode.cash : PaymentMode.upi,
          ),
      ],
    );

    Future<List<Map<String, dynamic>>> onboard(bool stamp) async {
      await seedCompany(db);
      // Two payments per batch: batch 1 + a queue the resumer replays.
      final repo = ContractRepository(
        firestore: db,
        clock: clockAt(today),
        batchMaxItems: 2,
      );
      final r = await repo.onboardContract(cmd(stamp: stamp));
      final queue =
          (await db.doc('companies/$kCid/onboardingQueues/${r.id}').get())
              .data()!;
      final entries = (queue['entries']! as List<Object?>)
          .cast<Map<String, dynamic>>();
      expect(entries, isNotEmpty);
      if (stamp) {
        expect(
          entries.map((Map<String, dynamic> e) => e['k']).toList(),
          <String>[
            for (final e in entries) e['m'] == 'cash' ? cashAccountId : _hdfc,
          ],
        );
      } else {
        expect(
          entries.any((Map<String, dynamic> e) => e.containsKey('k')),
          isFalse,
        );
      }
      await repo.resumeOnboarding(
        ResumeOnboardingCommand(
          cid: kCid,
          contractId: r.id,
          actor: kActor,
          role: Role.owner,
        ),
      );
      return <Map<String, dynamic>>[
        for (final d
            in (await db.collection('companies/$kCid/transactions').get()).docs)
          d.data(),
      ];
    }

    test('Vault set up: disbursement → Cash, payments by mode, resumed '
        'chunks included', () async {
      final txs = await onboard(true);
      expect(txs, hasLength(6));
      for (final t in txs) {
        final want = t['type'] == 'disbursement' || t['mode'] == 'cash'
            ? cashAccountId
            : _hdfc;
        expect(t['accountId'], want, reason: '$t');
      }
    });

    test('no Vault: no accountId anywhere, no `k` in the queue', () async {
      final txs = await onboard(false);
      expect(txs, hasLength(6));
      expect(
        txs.any((Map<String, dynamic> t) => t.containsKey('accountId')),
        isFalse,
      );
    });

    test('a queued entry round-trips its account', () {
      final e = QueuedPayment(
        id: 'q1',
        paidOn: d(2026, 9, 1),
        amount: rs(100),
        mode: PaymentMode.upi,
        accountId: _hdfc,
      );
      expect(e.toMap()['k'], _hdfc);
      expect(QueuedPayment.fromMap(e.toMap()).accountId, _hdfc);
      final none = QueuedPayment(
        id: 'q2',
        paidOn: d(2026, 9, 1),
        amount: rs(100),
        mode: PaymentMode.cash,
      );
      expect(none.toMap().containsKey('k'), isFalse);
      expect(QueuedPayment.fromMap(none.toMap()).accountId, isNull);
    });
  });

  group('AccountStamp.stampFor', () {
    test('off ignores a pick; silent ignores a pick; picker takes it', () {
      expect(AccountStamp.off.stampFor(TxType.payment, picked: _sbi), isNull);
      const silent = AccountStamp(
        mode: AccountStampMode.silent,
        defaultBankId: _hdfc,
      );
      expect(
        silent.stampFor(
          TxType.payment,
          paymentMode: PaymentMode.upi,
          picked: _sbi,
        ),
        _hdfc,
      );
      const picker = AccountStamp(
        mode: AccountStampMode.picker,
        defaultBankId: _hdfc,
      );
      expect(picker.stampFor(TxType.disbursement, picked: _sbi), _sbi);
      expect(picker.stampFor(TxType.disbursement), cashAccountId);
    });
  });

  test('a TypedRefs payment read keeps the stamp', () async {
    await _onePayment(
      db,
      role: Role.owner,
      mode: PaymentMode.upi,
      company: _vault(),
    );
    final typed = await TypedRefs(db).transactions(kCid).get();
    expect(
      typed.docs
          .map((d) => d.data())
          .where((LedgerTransaction t) => t.type == TxType.payment)
          .single
          .accountId,
      _hdfc,
    );
  });
}

/// Flips the active company once (Sprint 4 Tester bug 1 regression).
final NotifierProvider<_Switched, bool> _switchedProvider =
    NotifierProvider<_Switched, bool>(_Switched.new);

class _Switched extends Notifier<bool> {
  @override
  bool build() => false;

  void flip() => state = true;
}
