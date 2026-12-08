import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart';

/// Sprint 11c fix pass (attempt 2): a rate change starts from the period
/// after the one running today, never the running one.
///
/// Device case (Loan #04): ₹10,000 at 2% a week, disbursed Tue 8 Dec 2026,
/// first due Tue 15 Dec; ₹400 paid on 8 Dec (₹200 interest + ₹200
/// principal), so the 15 Dec period is paid and principal is ₹9,800.
void main() {
  final tue = interestLoan(
    weekday: 2,
    firstDue: day(2026, 12, 15),
    disbursedOn: day(2026, 12, 8),
  );
  final paid = <LedgerTransaction>[itx('p1', 400, day(2026, 12, 8))];

  ContractEvent rate(String id, CivilDate from, int bps) => iev(
    id,
    ContractEventType.rateChange,
    DateTime.utc(2026, 12, 8, 6, 30),
    from: from,
    before: 200,
    after: bps,
  );

  group('interestCurrentPeriodDue', () {
    test('first due on or after today; d_1 before the first due', () {
      expect(
        interestCurrentPeriodDue(tue, day(2026, 12, 8)),
        day(2026, 12, 15),
      );
      expect(
        interestCurrentPeriodDue(tue, day(2026, 11, 1)),
        day(2026, 12, 15),
      );
      // On a due date that period is still the running one.
      expect(
        interestCurrentPeriodDue(tue, day(2026, 12, 15)),
        day(2026, 12, 15),
      );
      expect(
        interestCurrentPeriodDue(tue, day(2026, 12, 16)),
        day(2026, 12, 22),
      );
    });
  });

  group('interestRateChangeDates', () {
    test('the next three periods after the running one', () {
      expect(interestRateChangeDates(tue, day(2026, 12, 8)), <CivilDate>[
        day(2026, 12, 22),
        day(2026, 12, 29),
        day(2027, 1, 5),
      ]);
      expect(
        interestRateChangeDates(tue, day(2026, 12, 15), count: 1),
        <CivilDate>[day(2026, 12, 22)],
      );
    });
  });

  group('InterestProjection current / upcoming rate', () {
    test('no change: current period rate, no upcoming change', () {
      final ip = replay(tue, paid, day(2026, 12, 8));
      expect(ip.currentPeriodDue, day(2026, 12, 15));
      expect(ip.rateBpsFor(ip.currentPeriodDue), 200);
      expect(ip.upcomingRateChange, isNull);
      expect(ip.principalOutstanding, r(9800));
    });

    test('a change from 22 Dec keeps 2% for the running period', () {
      final ip = replay(tue, paid, day(2026, 12, 8), <ContractEvent>[
        rate('e1', day(2026, 12, 22), 150),
      ]);
      expect(ip.rateBpsFor(ip.currentPeriodDue), 200);
      expect(ip.upcomingRateChange, (day(2026, 12, 22), 150));
      // The paid 15 Dec period still carries ₹200 interest.
      expect(ip.periods.first.dueDate, day(2026, 12, 15));
      expect(ip.periods.first.interest, r(200));
    });

    test('a change already in effect is not upcoming', () {
      final ip = replay(tue, paid, day(2026, 12, 23), <ContractEvent>[
        rate('e1', day(2026, 12, 22), 150),
      ]);
      expect(ip.currentPeriodDue, day(2026, 12, 29));
      expect(ip.rateBpsFor(ip.currentPeriodDue), 150);
      expect(ip.upcomingRateChange, isNull);
    });

    test('a later change back to the current rate is skipped', () {
      final ip = replay(tue, paid, day(2026, 12, 8), <ContractEvent>[
        rate('e1', day(2026, 12, 22), 200),
        rate('e2', day(2026, 12, 29), 175),
      ]);
      expect(ip.upcomingRateChange, (day(2026, 12, 29), 175));
    });
  });
}
