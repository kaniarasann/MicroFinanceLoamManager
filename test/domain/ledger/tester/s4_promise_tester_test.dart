import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/routing/app_router.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/notifications/application/notification_providers.dart';

import '../ledger_fixtures.dart';
import '../promise_fixtures.dart';

// Tester, Sprint 4 (promise to pay): gaps not covered by the team's tests.
//
// Upfront reference loan: ₹10,000 weekly from Tue 31 Oct 2023. On Tue 14
// Nov: 31 Oct + 7 Nov overdue (₹20,000), 14 Nov due today. Promise recorded
// on 14 Nov for 16 Nov covering ₹30,000.
final CivilDate _rec = d(2023, 11, 14);
final CivilDate _on = d(2023, 11, 16);

Promise _promise() => promiseDoc(
  'p1',
  contractId: 'c1',
  amount: rs(30000),
  recordedOn: _rec,
  promisedOn: _on,
);

Promise _withdrawal() => Promise(
  id: 'w1',
  type: PromiseType.withdrawal,
  contractId: 'c1',
  borrowerId: 'b-c1',
  loanNo: 1,
  withdrawsId: 'p1',
  recordedOnDate: _rec,
  activityId: 'a-w1',
  recordedBy: 'uid-col',
  recordedByName: 'Suresh',
  clientRecordedAt: DateTime.utc(2023, 11, 14, 7),
);

PortfolioMetrics _metricsOn(CivilDate today, List<Promise> promises) {
  final p = project(makeContract(id: 'c1'), const <LedgerTransaction>[], today);
  final view = promiseViewFor(p, promises, const <LedgerTransaction>[], today);
  return computePortfolio(
    projections: <ContractProjection>[p],
    allTransactions: const <LedgerTransaction>[],
    today: today,
    contractsById: <String, Contract>{'c1': p.contract},
    promiseViews: <String, PromiseView>{'c1': view},
  );
}

void main() {
  group('B-6 promise reminder deep link', () {
    test('promise kind opens Record Payment for its loan, with company', () {
      final n = PlannedNotification(
        id: promiseIdBase,
        kind: NotificationKind.promise,
        date: _on,
        time: DigestTime.fallback,
        title: 't',
        body: 'b',
        contractId: 'c1',
        companyId: 'co1',
      );
      final payload = notificationPayload(n);
      expect(
        payload,
        AppRoutes.withCompany(AppRoutes.recordPayment('c1'), 'co1'),
      );
      expect(AppRoutes.isNotificationTarget(payload), isTrue);
    });
  });

  group('B-5 outcome drives the overlay', () {
    test('open on the promised date: held (overdue KPI 0)', () {
      final m = _metricsOn(_on, <Promise>[_promise()]);
      expect(m.promisedCount, 1);
      expect(m.promisedLoans.single.promisedOn, _on);
    });

    test('broken the next day: back to Overdue, days from original dues', () {
      final day = d(2023, 11, 17);
      final m = _metricsOn(day, <Promise>[_promise()]);
      final raw = _metricsOn(day, const <Promise>[]);
      expect(m.promisedCount, 0);
      expect(m.promisedLoans, isEmpty);
      expect(m.totalOverdue, raw.totalOverdue);
      expect(m.totalOverdue.isPositive, isTrue);
      // 31 Oct → 17 Nov = 17 days, counted from the original due date.
      expect(m.maxDaysOverdue, 17);
    });

    test('withdrawn: back to Overdue immediately (same day)', () {
      final m = _metricsOn(_rec, <Promise>[_promise(), _withdrawal()]);
      final raw = _metricsOn(_rec, const <Promise>[]);
      expect(m.promisedCount, 0);
      expect(m.totalOverdue, rs(20000));
      expect(m.totalOverdue, raw.totalOverdue);
      expect(m.maxDaysOverdue, 14);
    });
  });
}
