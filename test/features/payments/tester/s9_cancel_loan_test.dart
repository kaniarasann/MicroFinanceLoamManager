// Tester, Sprint 9 Task 17b "Cancel a loan entered by mistake".
//
// Independent of the developer suites: the repository write and guard,
// the exclusion of a cancelled loan from every figure (compared with a
// world where the loan never existed), the borrower list badge, the
// profile's Cancelled tab and the dialog at the responsive widths.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/auth/application/auth_providers.dart';
import 'package:nordic_ledger/features/auth/data/secure_key_value_store.dart';
import 'package:nordic_ledger/features/borrowers/application/borrower_providers.dart';
import 'package:nordic_ledger/features/dashboard/application/portfolio_providers.dart';
import 'package:nordic_ledger/features/notifications/application/notification_providers.dart';
import 'package:nordic_ledger/features/notifications/data/local_notification_gateway.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart';

import '../../auth/auth_fakes.dart';
import '../../borrowers/borrowers_screen_test.dart' as bs show pumpBorrowers;
import '../../contracts/contract_widget_harness.dart'
    as ch
    show pumpContracts, pumpFrames;
import '../payment_test_support.dart';

Key k(String v) => ValueKey<String>(v);

FixedClock get clock7Nov => FixedClock.ist(2023, 11, 7, 7);

/// C9: ₹20,000 weekly ₹2,000 from Tue 31 Oct for [borrowerId], nothing
/// paid (31 Oct overdue, 7 Nov due today).
Contract c9For(String borrowerId) => contractFor(
  borrowerId,
  'c9',
  loanNo: 9,
  sanctionedRs: 20000,
  installmentRs: 2000,
  firstDue: d(2023, 10, 31),
);

LedgerSeed addC9(LedgerSeed seed, {String borrowerId = 'b1'}) {
  final c9 = c9For(borrowerId);
  seed.contracts.add(c9);
  seed.transactions.add(
    txFor(c9, 't-c9-disb', 20000, d(2023, 10, 24), type: TxType.disbursement),
  );
  return seed;
}

Future<void> cancelViaRepo(FakeFirebaseFirestore db, String id) async {
  final repo = PaymentRepository(firestore: db, clock: clock7Nov);
  await repo.cancelLoan(
    CancelLoanCommand(
      cid: kCid,
      snapshot: await readSnapshot(db, id),
      reason: 'Entered by mistake',
      actor: kActor,
      role: Role.owner,
    ),
  );
}

Future<void> pumpAsync() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

typedef World = ({ProviderContainer c, InMemoryNotificationGateway gw});

Future<World> boot(FakeFirebaseFirestore db) async {
  final gw = InMemoryNotificationGateway();
  final c = ProviderContainer(
    overrides: <Override>[
      ...borrowerOverrides(db, clock: clock7Nov),
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(signedIn: kAsha),
      ),
      secureKeyValueStoreProvider.overrideWithValue(
        InMemorySecureKeyValueStore(),
      ),
      biometricServiceProvider.overrideWithValue(FakeBiometricService()),
      localNotificationGatewayProvider.overrideWithValue(gw),
      notificationDebounceProvider.overrideWithValue(Duration.zero),
    ],
  );
  addTearDown(c.dispose);
  c
    ..listen(collectionNotificationSchedulerProvider, (_, _) {})
    ..listen(portfolioProvider, (_, _) {})
    ..listen(borrowerItemsProvider, (_, _) {})
    ..listen(borrowerSummaryProvider('b1'), (_, _) {});
  await pumpAsync();
  return (c: c, gw: gw);
}

List<String> plans(InMemoryNotificationGateway gw) => <String>[
  for (final s in gw.scheduled)
    '${s.plan.kind.name}|${s.plan.date}|${s.plan.title}|${s.plan.body}|'
        '${s.plan.contractId}',
]..sort();

void main() {
  group('T17b repository: cancel and its guard', () {
    late FakeFirebaseFirestore db;
    late PaymentRepository repo;

    setUp(() {
      db = FakeFirebaseFirestore();
      repo = PaymentRepository(
        firestore: db,
        clock: clockAt(d(2023, 11, 7)),
        commitGrace: const Duration(milliseconds: 20),
      );
    });

    CancelLoanCommand cmd(
      ContractSnapshot s, {
      String reason = 'Entered by mistake',
      Role? role = Role.owner,
    }) => CancelLoanCommand(
      cid: kCid,
      snapshot: s,
      reason: reason,
      actor: kActor,
      role: role,
    );

    Future<void> expectRefused(
      Future<Object?> Function() run,
      Matcher failure,
    ) async {
      final before = await rawContract(db, 'c1');
      final txBefore = (await rawDocs(db, 'transactions', 'c1')).length;
      await expectLater(run(), throwsA(failure));
      final after = await rawContract(db, 'c1');
      expect(after['status'], before['status']);
      expect(after['cancelledReason'], isNull);
      expect(await rawDocs(db, 'transactions', 'c1'), hasLength(txBefore));
    }

    Matcher blockedWith(String message) => isA<ValidationFailure>().having(
      (ValidationFailure f) => f.message,
      'message',
      message,
    );

    test('1 happy: status cancelled, cancelledBy / Name / Reason (trimmed), '
        'every doc inactive, no tx deleted or added', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final instBefore = await rawDocs(db, 'installments', 'c1');
      await repo.cancelLoan(
        cmd(await readSnapshot(db, 'c1'), reason: '\t Entered twice \n'),
      );
      final c = await rawContract(db, 'c1');
      expect(c['status'], 'cancelled');
      expect(c['cancelledBy'], kOwnerUid);
      expect(c['cancelledByName'], kActor.name);
      expect(c['cancelledReason'], 'Entered twice');
      expect(c['totalPaidPaise'], 0);
      final inst = await rawDocs(db, 'installments', 'c1');
      final txs = await rawDocs(db, 'transactions', 'c1');
      expect(inst, hasLength(instBefore.length));
      expect(txs.map((Map<String, dynamic> t) => t['type']), <String>[
        'disbursement',
      ]);
      expect(
        <Map<String, dynamic>>[
          ...inst,
          ...txs,
        ].every((Map<String, dynamic> x) => x['contractActive'] == false),
        isTrue,
      );
    });

    test('2a blocked: a live payment exists', () async {
      final l = smallLoan(paidRs: 10000);
      await seedLoan(db, l.contract, txs: l.txs);
      final s = await readSnapshot(db, 'c1');
      await expectRefused(
        () => repo.cancelLoan(cmd(s)),
        blockedWith(cancelLoanPaymentsMessage),
      );
    });

    test('2b blocked: a waiver exists', () async {
      final l = smallLoan();
      await seedLoan(
        db,
        l.contract.copyWith(totalWaived: rs(500)),
        txs: <LedgerTransaction>[
          ...l.txs,
          tx('c1', rs(500), d(2023, 11, 1), type: TxType.waiver, id: 'w1'),
        ],
      );
      final s = await readSnapshot(db, 'c1');
      await expectRefused(
        () => repo.cancelLoan(cmd(s)),
        blockedWith(cancelLoanPaymentsMessage),
      );
    });

    test('2c blocked: a rolledOver (old) loan', () async {
      final l = smallLoan(status: ContractStatus.rolledOver);
      await seedLoan(db, l.contract, txs: l.txs);
      final s = await readSnapshot(db, 'c1');
      await expectRefused(
        () => repo.cancelLoan(cmd(s)),
        blockedWith('A rolled-over loan cannot be cancelled.'),
      );
    });

    test('2d blocked: a rolled-into (new) loan', () async {
      final l = smallLoan();
      await seedLoan(
        db,
        l.contract.copyWith(rolledOverFromContractId: 'c0'),
        txs: l.txs,
      );
      final s = await readSnapshot(db, 'c1');
      await expectRefused(
        () => repo.cancelLoan(cmd(s)),
        blockedWith('A rolled-over loan cannot be cancelled.'),
      );
    });

    test('2e blocked: a closed loan (nothing paid)', () async {
      final l = smallLoan(status: ContractStatus.closed);
      await seedLoan(db, l.contract, txs: l.txs);
      final s = await readSnapshot(db, 'c1');
      await expectRefused(
        () => repo.cancelLoan(cmd(s)),
        blockedWith('Only an active loan can be cancelled.'),
      );
    });

    test('2f blocked: already cancelled (a second cancel)', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      await repo.cancelLoan(cmd(await readSnapshot(db, 'c1')));
      final s = await readSnapshot(db, 'c1');
      await expectLater(
        repo.cancelLoan(cmd(s, reason: 'Again')),
        throwsA(blockedWith('This loan is already cancelled.')),
      );
      expect(
        (await rawContract(db, 'c1'))['cancelledReason'],
        'Entered by mistake',
      );
    });

    test('2g blocked: a collector (and no role)', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final s = await readSnapshot(db, 'c1');
      for (final r in <Role?>[Role.collector, null]) {
        await expectRefused(
          () => repo.cancelLoan(cmd(s, role: r)),
          isA<PermissionDeniedFailure>(),
        );
      }
    });

    test('2h blocked: an empty or whitespace reason', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final s = await readSnapshot(db, 'c1');
      for (final r in <String>['', ' ', '\t', '\n  \t']) {
        await expectRefused(
          () => repo.cancelLoan(cmd(s, reason: r)),
          isA<ValidationFailure>(),
        );
      }
    });

    test('2i blocked: a reason over 200 characters', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final s = await readSnapshot(db, 'c1');
      await expectRefused(
        () => repo.cancelLoan(cmd(s, reason: 'x' * 201)),
        isA<ValidationFailure>(),
      );
    });

    test('2i control: exactly 200 characters is accepted', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      await repo.cancelLoan(
        cmd(await readSnapshot(db, 'c1'), reason: 'x' * 200),
      );
      expect((await rawContract(db, 'c1'))['status'], 'cancelled');
    });

    test('3 after reversing the only payment, cancel is allowed', () async {
      final l = smallLoan(paidRs: 10000);
      await seedLoan(db, l.contract, txs: l.txs);
      expect(
        cancelLoanBlocker(await readSnapshot(db, 'c1')),
        cancelLoanPaymentsMessage,
      );
      await repo.reversePayment(
        ReversePaymentCommand(
          cid: kCid,
          snapshot: await readSnapshot(db, 'c1'),
          transactionId: 'tx-p1',
          reason: 'Wrong loan',
          today: d(2023, 11, 7),
          actor: kActor,
        ),
      );
      final s = await readSnapshot(db, 'c1');
      expect(entriesBlockingCancelLoan(s), isEmpty);
      expect(cancelLoanBlocker(s), isNull);
      await repo.cancelLoan(cmd(s));
      final c = await rawContract(db, 'c1');
      expect(c['status'], 'cancelled');
      final types = (await rawDocs(
        db,
        'transactions',
        'c1',
      )).map((Map<String, dynamic> t) => t['type'] as String).toList()..sort();
      expect(types, <String>['disbursement', 'payment', 'reversal']);
    });
  });

  group('T17b exclusion: same figures as if the loan never existed', () {
    late World control;
    late World cancelled;

    setUp(() async {
      final dbA = FakeFirebaseFirestore();
      await aggregatesFixture().writeTo(dbA);
      control = await boot(dbA);
      final dbB = FakeFirebaseFirestore();
      await addC9(aggregatesFixture()).writeTo(dbB);
      cancelled = await boot(dbB);
      // Control check: before the cancel, C9 shows up.
      expect(
        cancelled.c.read(portfolioProvider).requireValue.totalOverdue,
        greaterThan(
          control.c.read(portfolioProvider).requireValue.totalOverdue,
        ),
      );
      await cancelViaRepo(dbB, 'c9');
      await pumpAsync();
    });

    test('4a net disbursed, receivable, collected, waived and overdue '
        'unchanged', () {
      final a = control.c.read(portfolioProvider).requireValue;
      final b = cancelled.c.read(portfolioProvider).requireValue;
      expect(b.totalNetDisbursed, a.totalNetDisbursed);
      expect(b.sanctionedReceivable, a.sanctionedReceivable);
      expect(b.totalCollected, a.totalCollected);
      expect(b.totalWaived, a.totalWaived);
      expect(b.totalOverdue, a.totalOverdue);
      expect(b.overdueInstallmentCount, a.overdueInstallmentCount);
      expect(b.maxDaysOverdue, a.maxDaysOverdue);
      expect(b.todayDue.amountDue, a.todayDue.amountDue);
      expect(b.overdueList.length, a.overdueList.length);
    });

    test('4b its rows are gone from the calendar', () {
      final a = control.c.read(portfolioProvider).requireValue;
      final b = cancelled.c.read(portfolioProvider).requireValue;
      expect(
        b
            .dueItemsBetween(d(2023, 10, 1), d(2024, 6, 30))
            .where((DueRowItem r) => r.contractId == 'c9'),
        isEmpty,
      );
      for (final m in <int>[10, 11, 12]) {
        final ba = a.calendarBuckets(2023, m);
        final bb = b.calendarBuckets(2023, m);
        expect(
          <Money>[for (final x in bb) x.scheduled + x.settled],
          <Money>[for (final x in ba) x.scheduled + x.settled],
          reason: 'month $m',
        );
      }
    });

    test('4c its reminders are gone from the notification plan', () {
      expect(cancelled.gw.scheduled, isNotEmpty);
      expect(
        cancelled.gw.scheduled.where(
          (ScheduledNotification s) => s.plan.contractId == 'c9',
        ),
        isEmpty,
      );
      expect(plans(cancelled.gw), plans(control.gw));
    });

    test('4d profile summary: not active, not closed, only cancelled; '
        'lifetime lent unchanged', () {
      final a = control.c.read(borrowerSummaryProvider('b1')).requireValue;
      final b = cancelled.c.read(borrowerSummaryProvider('b1')).requireValue;
      expect(
        b.active.map((ContractProjection p) => p.contract.id),
        isNot(contains('c9')),
      );
      expect(b.closed.map((Contract x) => x.id), isNot(contains('c9')));
      expect(b.cancelled.map((Contract x) => x.id), <String>['c9']);
      expect(a.cancelled, isEmpty);
      expect(b.lifetimeLent, a.lifetimeLent);
    });
  });

  test('4e borrower list badge: a borrower whose only loan was cancelled '
      'shows no overdue / due-this-week badge and 0 active', () async {
    final db = FakeFirebaseFirestore();
    await addC9(listFixture(), borrowerId: 'b3').writeTo(db);
    final w = await boot(db);
    BorrowerListStats b3() => w.c
        .read(borrowerItemsProvider)
        .requireValue
        .firstWhere((BorrowerListItem i) => i.borrower.id == 'b3')
        .stats;
    expect(b3().standing, Standing.overdue, reason: 'control');
    await cancelViaRepo(db, 'c9');
    await pumpAsync();
    final s = b3();
    expect(s.activeCount, 0);
    expect(s.outstanding, Money.zero);
    expect(s.standing, Standing.none);
    expect(s.maxDaysOverdue, 0);
    expect(s.dueThisWeek, isFalse);
  });

  group('T17b responsive: borrower profile with 4 tabs', () {
    LedgerSeed seedCancelled() {
      final seed = listFixture();
      final c9 = c9For('b1').copyWith(
        status: ContractStatus.cancelled,
        cancelledBy: kOwnerUid,
        cancelledByName: 'Ravi',
        cancelledReason: 'Entered by mistake',
      );
      seed.contracts.add(c9);
      seed.transactions.add(
        txFor(
          c9,
          't-c9-disb',
          20000,
          d(2023, 10, 24),
          type: TxType.disbursement,
        ),
      );
      return seed;
    }

    Future<void> open(WidgetTester tester, String id) async {
      await tester.tap(find.byKey(k('borrower_row_$id')));
      await tester.pumpAndSettle();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    for (final (double w, double scale) in <(double, double)>[
      (360, 1.3),
      (1024, 1),
    ]) {
      testWidgets('4f/6 @$w ×$scale: Active / Closed hide it, Cancelled (1) '
          'lists it, no overflow', (WidgetTester tester) async {
        await bs.pumpBorrowers(
          tester,
          width: w,
          seed: seedCancelled(),
          textScale: scale,
        );
        await open(tester, 'b1');
        expect(tester.takeException(), isNull);
        expect(find.text('Active (2)'), findsOneWidget);
        expect(find.text('Closed (1)'), findsOneWidget);
        expect(find.text('Cancelled (1)'), findsOneWidget);
        expect(find.textContaining(RegExp('^Loan #09 · ₹')), findsNothing);
        await tester.ensureVisible(find.text('Closed (1)'));
        await tester.tap(find.text('Closed (1)'));
        await tester.pumpAndSettle();
        expect(find.textContaining(RegExp('^Loan #09 · ₹')), findsNothing);
        await tester.ensureVisible(find.text('Cancelled (1)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancelled (1)'));
        await tester.pumpAndSettle();
        expect(find.byKey(k('cancelled_card_c9')), findsOneWidget);
        expect(find.textContaining(RegExp('^Loan #09 · ₹')), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Back to Active: the cancelled card leaves again.
        await tester.ensureVisible(find.text('Active (2)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Active (2)'));
        await tester.pumpAndSettle();
        expect(find.byKey(k('cancelled_card_c9')), findsNothing);
      });
    }

    testWidgets('4f the Cancelled tab is absent when N = 0 (another '
        'borrower of the same company)', (WidgetTester tester) async {
      await bs.pumpBorrowers(tester, width: 400, seed: seedCancelled());
      await open(tester, 'b2');
      expect(find.textContaining('Cancelled'), findsNothing);
    });
  });

  group('T17b responsive: the cancel dialog', () {
    LedgerSeed mistake() {
      final c = contractFor(
        'b1',
        'c7',
        loanNo: 7,
        sanctionedRs: 30000,
        installmentRs: 10000,
        firstDue: d(2023, 10, 31),
      );
      return LedgerSeed()
        ..borrowers.add(anita())
        ..contracts.add(c)
        ..transactions.add(
          txFor(c, 'c7-d', 30000, d(2023, 10, 24), type: TxType.disbursement),
        );
    }

    Future<void> openDialog(WidgetTester tester) async {
      await tester.tap(find.byKey(k('contract_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(k('cancel_loan')));
      await tester.pumpAndSettle();
      expect(find.byKey(k('cancel_loan_dialog')), findsOneWidget);
    }

    for (final w in <double>[400, 1024]) {
      testWidgets('6 @$w: fits, ≥48dp actions, the reason is capped at 200 '
          'and a confirmed cancel writes it', (WidgetTester tester) async {
        final db = await ch.pumpContracts(
          tester,
          initial: '/contracts/c7',
          width: w,
          height: 800,
          seed: mistake(),
        );
        await openDialog(tester);
        expect(tester.takeException(), isNull);
        // The dialog surface (the AlertDialog widget itself fills the
        // route; its Material is the visible card).
        final dialog = tester.getRect(
          find
              .descendant(
                of: find.byType(AlertDialog),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(dialog.left, greaterThanOrEqualTo(0));
        expect(dialog.right, lessThanOrEqualTo(w));
        final confirm = find.byKey(k('cancel_loan_confirm'));
        expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
        await tester.enterText(find.byKey(k('cancel_loan_reason')), '   ');
        await tester.pump();
        expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
        await tester.enterText(find.byKey(k('cancel_loan_reason')), 'y' * 250);
        await tester.pump();
        expect(
          tester
              .widget<TextField>(find.byKey(k('cancel_loan_reason')))
              .controller!
              .text,
          hasLength(200),
        );
        expect(
          tester.getSize(find.byKey(k('cancel_loan_keep'))).height,
          greaterThanOrEqualTo(48),
        );
        expect(tester.getSize(confirm).height, greaterThanOrEqualTo(48));
        await tester.tap(confirm);
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await ch.pumpFrames(tester);
        }
        expect(find.byKey(k('cancel_loan_dialog')), findsNothing);
        late Map<String, dynamic> raw;
        await tester.runAsync(() async {
          raw = (await db.doc('companies/$kCid/contracts/c7').get()).data()!;
        });
        expect(raw['status'], 'cancelled');
        expect((raw['cancelledReason'] as String).length, 200);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Bug T17b-2: @1024 the dialog surface is at most 560 wide', (
      WidgetTester tester,
    ) async {
      await ch.pumpContracts(
        tester,
        initial: '/contracts/c7',
        width: 1024,
        height: 800,
        seed: mistake(),
      );
      await openDialog(tester);
      final surface = tester.getRect(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(surface.width, lessThanOrEqualTo(560));
    });

    testWidgets(
      'Bug T17b-1: a 200-grapheme Tamil reason passes the dialog but is '
      'over the 200 code points the rules allow',
      (WidgetTester tester) async {
        final db = await ch.pumpContracts(
          tester,
          initial: '/contracts/c7',
          height: 800,
          seed: mistake(),
        );
        await openDialog(tester);
        // "கி" is one grapheme but two code points.
        await tester.enterText(find.byKey(k('cancel_loan_reason')), 'கி' * 200);
        await tester.pump();
        await tester.tap(find.byKey(k('cancel_loan_confirm')));
        for (var i = 0; i < 3; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await ch.pumpFrames(tester);
        }
        late Map<String, dynamic> raw;
        await tester.runAsync(() async {
          raw = (await db.doc('companies/$kCid/contracts/c7').get()).data()!;
        });
        final stored = raw['cancelledReason'] as String?;
        // The server rule requires <= 200 code points; the client must
        // not write (and queue) more than that.
        expect(stored == null || stored.runes.length <= 200, isTrue);
      },
    );
  });
}
