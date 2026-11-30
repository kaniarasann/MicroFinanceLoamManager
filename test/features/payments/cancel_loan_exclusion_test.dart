import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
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

import '../auth/auth_fakes.dart';
import 'payment_test_support.dart';

/// Task 17b: a cancelled loan leaves the dashboard KPIs, today's list,
/// the calendar, the overdue tracker, the reminders and the borrower
/// list figures, and shows up in the borrower's Cancelled tab.
///
/// Fixture: the aggregates fixture (C1 ₹10,000 + C2 ₹5,000 due today, C2's
/// 31 Oct ₹5,000 overdue) plus C9, Loan #09 entered by mistake for the same
/// borrower: ₹20,000 weekly ₹2,000 from Tue 31 Oct, nothing paid, so its
/// 31 Oct row is overdue and its 7 Nov row is due today.
LedgerSeed seedWithMistake() {
  final seed = aggregatesFixture();
  final c9 = contractFor(
    'b1',
    'c9',
    loanNo: 9,
    sanctionedRs: 20000,
    installmentRs: 2000,
    firstDue: d(2023, 10, 31),
  );
  seed.contracts.add(c9);
  seed.transactions.add(
    txFor(c9, 't-c9-disb', 20000, d(2023, 10, 24), type: TxType.disbursement),
  );
  return seed;
}

Future<void> pumpAsync() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late InMemoryNotificationGateway gateway;
  late ProviderContainer c;

  setUp(() async {
    db = FakeFirebaseFirestore();
    await seedWithMistake().writeTo(db);
    gateway = InMemoryNotificationGateway();
    c = ProviderContainer(
      overrides: <Override>[
        ...borrowerOverrides(db, clock: FixedClock.ist(2023, 11, 7, 7)),
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: kAsha),
        ),
        secureKeyValueStoreProvider.overrideWithValue(
          InMemorySecureKeyValueStore(),
        ),
        biometricServiceProvider.overrideWithValue(FakeBiometricService()),
        localNotificationGatewayProvider.overrideWithValue(gateway),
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
  });

  List<ScheduledNotification> of(NotificationKind k) => <ScheduledNotification>[
    for (final s in gateway.scheduled)
      if (s.plan.kind == k) s,
  ];

  Future<void> cancelC9() async {
    final repo = PaymentRepository(
      firestore: db,
      clock: FixedClock.ist(2023, 11, 7, 7),
    );
    await repo.cancelLoan(
      CancelLoanCommand(
        cid: kCid,
        snapshot: await readSnapshot(db, 'c9'),
        reason: 'Entered by mistake',
        actor: kActor,
        role: Role.owner,
      ),
    );
    await pumpAsync();
  }

  test('before the cancel, C9 is everywhere (control)', () async {
    final m = c.read(portfolioProvider).requireValue;
    expect(m.todayDue.amountDue, inr(17000));
    expect(m.totalOverdue, inr(7000));
    expect(m.totalNetDisbursed.paise, greaterThan(0));
    expect(
      of(NotificationKind.digest).first.plan.body,
      '3 collections due today · ₹17,000',
    );
    final b1 = c
        .read(borrowerItemsProvider)
        .requireValue
        .firstWhere((BorrowerListItem i) => i.borrower.id == 'b1');
    expect(b1.stats.activeCount, 3);
  });

  test('after the cancel: KPIs, today, calendar, overdue and reminders '
      'drop C9; the borrower list ignores it; the profile lists it under '
      'Cancelled only', () async {
    final before = c.read(portfolioProvider).requireValue;
    await cancelC9();
    final m = c.read(portfolioProvider).requireValue;

    // Dashboard KPIs and today.
    expect(m.todayDue.amountDue, inr(15000));
    expect(
      m.todayDue.items.any((TodayDueItem i) => i.contractId == 'c9'),
      isFalse,
    );
    expect(m.totalNetDisbursed, before.totalNetDisbursed - c9NetDisbursed());
    expect(m.totalCollected, before.totalCollected);
    // Overdue tracker.
    expect(m.totalOverdue, inr(5000));
    expect(m.overdueList.any((OverdueItem o) => o.contractId == 'c9'), isFalse);
    expect(
      c
          .read(overdueLoansProvider)!
          .any((OverdueLoan l) => l.contractId == 'c9'),
      isFalse,
    );
    // Calendar.
    final nov = m.calendarBuckets(2023, 11);
    final day7 = nov.firstWhere((CalendarDay x) => x.date == d(2023, 11, 7));
    expect(day7.scheduled + day7.settled, inr(15000));
    expect(
      m
          .dueItemsBetween(d(2023, 10, 1), d(2024, 3, 31))
          .any((DueRowItem r) => r.contractId == 'c9'),
      isFalse,
    );
    // Reminders re-planned without C9.
    expect(
      of(NotificationKind.digest).first.plan.body,
      '2 collections due today · ₹15,000',
    );
    expect(
      of(NotificationKind.overdue).first.plan.body,
      '1 overdue · ₹5,000 · highest 7 days',
    );
    // Borrower list counts / badges.
    final b1 = c
        .read(borrowerItemsProvider)
        .requireValue
        .firstWhere((BorrowerListItem i) => i.borrower.id == 'b1');
    expect(b1.stats.activeCount, 2);
    // Borrower profile: not Active, not Closed, but Cancelled.
    final s = c.read(borrowerSummaryProvider('b1')).requireValue;
    expect(
      s.active.map((ContractProjection p) => p.contract.id),
      isNot(contains('c9')),
    );
    expect(s.closed.map((Contract x) => x.id), isNot(contains('c9')));
    expect(s.cancelled.map((Contract x) => x.id), <String>['c9']);
    expect(s.cancelled.single.cancelledReason, 'Entered by mistake');
    expect(s.lifetimeLent, inr(180000));
    // Attempt 2: the borrower Ledger tab drops the cancelled loan's entries
    // (they stay on its own detail page); Collected is unchanged.
    expect(s.ledger.any((LedgerEntry e) => e.tx.contractId == 'c9'), isFalse);
    expect(s.ledger.any((LedgerEntry e) => e.tx.id == 't-c1-disb'), isTrue);
    expect(s.collected, inr(45000));
  });
}

Money c9NetDisbursed() => contractFor(
  'b1',
  'c9',
  loanNo: 9,
  sanctionedRs: 20000,
  installmentRs: 2000,
  firstDue: d(2023, 10, 31),
).netDisbursed;
