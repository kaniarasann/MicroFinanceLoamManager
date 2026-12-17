import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart' as ifx;
import 'ledger_fixtures.dart';

// A promise covers everything unpaid by its date (option 2): overdue + due
// today + the dues that fall due before the promised date.
void main() {
  group('upfront weekly reference loan (₹10,000 weekly from Tue 31 Oct)', () {
    final c = makeContract();
    final inst = scheduleFor(c);
    final today = d(2023, 11, 14); // 31 Oct + 7 Nov overdue, 14 Nov today

    Money through(CivilDate on, [List<LedgerTransaction> txs = const []]) =>
        promisableThrough(
          contract: c,
          installments: inst,
          transactions: txs,
          promisedOn: on,
        );

    test('promised today = overdue + due today', () {
      expect(through(today), rs(30000));
      expect(through(today), promisableAmount(project(c, const [], today)));
    });

    test('no weekly due before the date: unchanged', () {
      expect(through(d(2023, 11, 20)), rs(30000));
    });

    test('a weekly due on the promised date is included', () {
      expect(through(d(2023, 11, 21)), rs(40000));
    });

    test('payments made so far reduce it', () {
      final paid = <LedgerTransaction>[tx('c1', rs(15000), d(2023, 11, 14))];
      expect(through(d(2023, 11, 21), paid), rs(25000));
    });
  });

  group('upfront daily loan', () {
    final c = makeContract(
      frequency: Frequency.daily,
      weekday: null,
      installment: rs(1000),
      sanctioned: rs(30000),
      firstDue: d(2023, 11, 10),
    );
    final inst = scheduleFor(c);

    test('every daily due up to the date is included', () {
      final today = d(2023, 11, 14); // 10–13 overdue, 14 today
      Money through(int days) => promisableThrough(
        contract: c,
        installments: inst,
        transactions: const [],
        promisedOn: today.addDays(days),
      );
      expect(through(0), rs(5000));
      expect(through(1), rs(6000));
      expect(through(7), rs(12000));
    });
  });

  group('interest loan, daily at 1% on ₹10,000', () {
    final c = ifx.interestLoan(
      frequency: Frequency.daily,
      weekday: null,
      rateBps: 100,
      firstDue: ifx.day(2023, 11, 10),
      disbursedOn: ifx.day(2023, 11, 9),
    );

    Money through(CivilDate on) => promisableThrough(
      contract: c,
      installments: const [],
      transactions: const [],
      promisedOn: on,
    );

    test('adds one period of interest per day to the date', () {
      final today = ifx.day(2023, 11, 14); // 10–13 overdue, 14 today
      final now = promisableAmount(
        projectAny(
          contract: c,
          installments: const [],
          transactions: const [],
          today: today,
        ),
      );
      expect(now, ifx.r(500));
      expect(through(today), now);
      expect(through(today.addDays(3)), ifx.r(800));
    });
  });

  group('a promise sized with the cap covers dues as they fall due', () {
    final c = makeContract();
    final recorded = d(2023, 11, 14);
    final promised = d(2023, 11, 21);
    final p = Promise(
      id: 'pr1',
      type: PromiseType.promise,
      contractId: 'c1',
      borrowerId: 'b-c1',
      loanNo: 1,
      promisedOn: promised,
      amount: rs(40000),
      reasonCode: PromiseReason.notHome,
      recordedOnDate: recorded,
      activityId: 'a-pr1',
      recordedBy: 'uid-col',
      recordedByName: 'Suresh',
      clientRecordedAt: DateTime.utc(2023, 11, 14, 6),
    );

    PromiseView at(CivilDate today, [List<LedgerTransaction> txs = const []]) =>
        promiseViewFor(project(c, txs, today), <Promise>[p], txs, today);

    test('nothing shows overdue up to the promised date', () {
      expect(at(recorded).effectiveOverdue, Money.zero);
      expect(at(recorded).held, rs(30000));
      // 21 Nov: 31 Oct, 7 Nov, 14 Nov overdue + 21 Nov due today.
      final onDate = at(promised);
      expect(onDate.effectiveOverdue, Money.zero);
      expect(onDate.held, rs(40000));
      expect(onDate.outcomes['pr1'], PromiseOutcome.open);
    });

    test('kept once the whole promised total is paid in the window', () {
      final paid = <LedgerTransaction>[tx('c1', rs(40000), d(2023, 11, 20))];
      expect(at(promised, paid).outcomes['pr1'], PromiseOutcome.kept);
    });

    test('broken after the date when only the old overdue was paid', () {
      final paid = <LedgerTransaction>[tx('c1', rs(30000), d(2023, 11, 15))];
      final after = at(d(2023, 11, 22), paid);
      expect(after.outcomes['pr1'], PromiseOutcome.broken);
      expect(after.effectiveOverdue, rs(10000));
    });
  });
}
