import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart';

/// 200 daily open-ended interest loans × 365 periods, with ~330 payments
/// each (every 11th day missed): the replay runs in under 50 ms (§3
/// Performance). The adapter's cost is printed alongside.
void main() {
  test('200 interest loans × 365 daily periods < 50 ms', () {
    final first = day(2026, 1, 1);
    final today = day(2026, 12, 31);
    final contracts = <Contract>[];
    final txs = <String, List<LedgerTransaction>>{};
    for (var i = 0; i < 200; i++) {
      final c = interestLoan(
        id: 'c$i',
        loanNo: i + 1,
        sanctionedRs: 100000,
        rateBps: 20, // 0.2% a day: ₹200 on ₹1,00,000.
        frequency: Frequency.daily,
        firstDue: first,
        disbursedOn: first.addDays(-1),
      );
      contracts.add(c);
      txs[c.id] = <LedgerTransaction>[
        for (var k = 0; k < 365; k++)
          if (k % 11 != 10)
            itx('c$i-$k', 230 + i % 7, first.addDays(k), contractId: c.id),
      ];
    }

    List<InterestProjection> replayAll() => <InterestProjection>[
      for (final c in contracts)
        projectInterestLoan(
          contract: c,
          transactions: txs[c.id]!,
          events: const <ContractEvent>[],
          today: today,
        ),
    ];

    replayAll(); // Warm-up (JIT).
    // Best of 5: the suite runs files in parallel, so a single sample can
    // land on a GC pause or a busy core.
    var best = 1 << 30;
    var bestAdapter = 1 << 30;
    var out = <InterestProjection>[];
    for (var i = 0; i < 5; i++) {
      final sw = Stopwatch()..start();
      out = replayAll();
      final replayMs = sw.elapsedMilliseconds;
      sw.reset();
      for (final ip in out) {
        toContractProjection(ip);
      }
      final adapterMs = sw.elapsedMilliseconds;
      if (replayMs < best) best = replayMs;
      if (adapterMs < bestAdapter) bestAdapter = adapterMs;
    }

    // ignore: avoid_print
    print(
      'interest benchmark: 200 loans × ${out.first.periods.length} daily '
      'periods → replay $best ms, adapter $bestAdapter ms',
    );
    expect(out.first.periods.length, greaterThanOrEqualTo(365));
    expect(out.first.allocations, hasLength(332));
    expect(best, lessThan(50));
  });
}
