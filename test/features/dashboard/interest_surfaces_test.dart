import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/dashboard/presentation/widgets/collections_chart.dart';

import '../../domain/ledger/interest_fixtures.dart';
import '../../domain/ledger/ledger_fixtures.dart'
    show makeContract, rs, scheduleFor;

/// Sprint 11d (Task 50 A): interest-loan periods reach the calendar, the
/// overdue tracker, notifications and the collections chart through
/// [projectAny] / [toContractProjection]; the dashboard's Interest earned
/// gate; the chart caption when nothing was due.
void main() {
  // Tue 22 Dec 2026: the reference loan paid 7 Dec ₹200 and 14 Dec ₹400;
  // the Mon 21 Dec period (₹196 interest) is 1 day late.
  final today = day(2026, 12, 22);
  final missed = day(2026, 12, 21);
  final loan = interestLoan();
  final txs = <LedgerTransaction>[
    itx('tx-d', 10000, day(2026, 11, 30), type: TxType.disbursement),
    ...referencePayments(withLast: false),
  ];

  PortfolioMetrics metricsFor(
    List<Contract> contracts, {
    List<LedgerTransaction> transactions = const <LedgerTransaction>[],
    List<Installment> installments = const <Installment>[],
  }) {
    final projections = <ContractProjection>[
      for (final c in contracts)
        projectAny(
          contract: c,
          installments: <Installment>[
            for (final i in installments)
              if (i.contractId == c.id) i,
          ],
          transactions: <LedgerTransaction>[
            for (final t in transactions)
              if (t.contractId == c.id) t,
          ],
          today: today,
        ),
    ];
    return computePortfolio(
      projections: projections,
      allTransactions: transactions,
      today: today,
      contractsById: <String, Contract>{for (final c in contracts) c.id: c},
    );
  }

  group('interest-loan periods through the adapter', () {
    final m = metricsFor(<Contract>[loan], transactions: txs);

    test('calendar: the missed period is a row of its day, flagged as '
        'interest and never an installment', () {
      final items = m.dayItems(missed);
      expect(items, hasLength(1));
      final item = items.single;
      expect(item.contractId, 'c1');
      expect(item.isInterest, isTrue);
      expect(item.isExtension, isFalse);
      expect(item.status, RowStatus.overdue);
      expect(item.remaining, r(196));
      final day = m
          .calendarBuckets(2026, 12)
          .firstWhere((CalendarDay c) => c.date == missed);
      expect(day.hasOverdueDot, isTrue);
      expect(day.overdue, r(196));
    });

    test('overdue tracker lists the late period', () {
      final item = m.overdueList.single;
      expect(item.contractId, 'c1');
      expect(item.dueDate, missed);
      expect(item.daysOverdue, 1);
      expect(item.amount, r(196));
      expect(item.isInterest, isTrue);
      expect(m.totalOverdue, r(196));
    });

    test('notifications: the late period produces an overdue nudge', () {
      final plan = planCollectionNotifications(
        prefs: const NotificationPrefs(),
        today: today,
        nowMinuteOfDay: 0,
        rows: m.dueItemsBetween(
          today,
          today.addDays(notificationWindowDays - 1),
        ),
        overdue: m.overdueList,
        companyName: 'Sri Lakshmi Finance',
      );
      expect(
        plan.where(
          (PlannedNotification n) => n.kind == NotificationKind.overdue,
        ),
        isNotEmpty,
      );
    });

    test('collections chart counts interest periods as due', () {
      final buckets = m.collectionsSeries(ChartPeriod.weeks8);
      final current = buckets.last;
      expect(current.isCurrent, isTrue);
      // Week of Mon 21 Dec: the ₹196 period is due, nothing collected.
      expect(current.start, missed);
      expect(current.due, r(196));
      expect(current.collected, Money.zero);
      final totals = SeriesTotals.of(buckets);
      expect(totals.due.isPositive, isTrue);
      expect(totals.collected, r(600));
      expect(
        collectionsSummary('8 weeks', totals),
        startsWith('8 weeks collection rate '),
      );
    });

    test('Interest earned shows for a company with an interest loan', () {
      expect(m.interestLoanCount, 1);
      expect(m.showsInterestEarned, isTrue);
      expect(m.interestEarnedThisMonth.isPositive, isTrue);
    });
  });

  test('upfront-only companies do not get Interest earned', () {
    final c = makeContract(id: 'u1', sanctioned: rs(30000), upfrontInput: 0);
    final m = metricsFor(<Contract>[c], installments: scheduleFor(c));
    expect(m.interestLoanCount, 0);
    expect(m.interestEarned, Money.zero);
    expect(m.showsInterestEarned, isFalse);
    expect(m.dueItemsBetween(day(2020, 1, 1), day(2030, 1, 1)), isNotEmpty);
    expect(
      m
          .dueItemsBetween(day(2020, 1, 1), day(2030, 1, 1))
          .any((DueRowItem i) => i.isInterest),
      isFalse,
    );
  });

  group('collectionsSummary', () {
    SeriesTotals t(int dueRs, int collectedRs) =>
        SeriesTotals(due: r(dueRs), collected: r(collectedRs));

    test('something due: the rate and both amounts', () {
      expect(
        collectionsSummary('8 weeks', t(400, 300)),
        '8 weeks collection rate 75% · ₹300 of ₹400',
      );
    });

    test('nothing due, cash collected: no rate', () {
      expect(
        collectionsSummary('8 weeks', t(0, 400)),
        '₹400 collected · nothing was due',
      );
    });

    test('nothing due or collected', () {
      expect(
        collectionsSummary('6 months', t(0, 0)),
        'Nothing due or collected in 6 months',
      );
    });
  });
}
