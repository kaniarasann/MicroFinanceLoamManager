import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/contracts/application/ledger_providers.dart';
import 'package:nordic_ledger/features/dashboard/application/portfolio_providers.dart';

import 'interest_test_support.dart';

/// Sprint 11b (Task 47): events reach the projections, the memo keys on
/// them, and the interest providers.
void main() {
  final today = day(2026, 12, 28);
  final missed = day(2026, 12, 21);
  final waive = ownerEvent(
    'e1',
    ContractEventType.interestWaive,
    day(2026, 12, 22),
    period: missed,
  );

  group('ProjectionMemo', () {
    test('a new event re-projects only its contract; the same events hit '
        'the cache', () {
      final memo = ProjectionMemo();
      final c1 = interestLoan();
      final c2 = interestLoan(id: 'c2', loanNo: 2);
      final txs = <LedgerTransaction>[
        ...referenceTxs(),
        itx('q1', 200, day(2026, 12, 7), contractId: 'c2'),
      ];
      final a = memo.project(
        contracts: <Contract>[c1, c2],
        installments: const <Installment>[],
        transactions: txs,
        today: today,
      );
      expect(memo.computeCount, 2);
      expect(a['c1']!.interest!.overdueInterest, r(196));

      final b = memo.project(
        contracts: <Contract>[c1, c2],
        installments: const <Installment>[],
        transactions: txs,
        events: <ContractEvent>[waive],
        today: today,
      );
      expect(memo.computeCount, 3, reason: 'only c1 recomputed');
      expect(identical(b['c2'], a['c2']), isTrue);
      expect(b['c1']!.interest!.overdueInterest, Money.zero);
      expect(b['c1']!.interest!.interestWaived, r(196));

      final c = memo.project(
        contracts: <Contract>[c1, c2],
        installments: const <Installment>[],
        transactions: txs,
        events: <ContractEvent>[waive],
        today: today,
      );
      expect(memo.computeCount, 3);
      expect(identical(c['c1'], b['c1']), isTrue);
    });
  });

  group('providers', () {
    late PathRecordingFirestore db;
    late ProviderContainer container;

    setUp(() async {
      db = PathRecordingFirestore();
      await seedInterest(db, interestLoan(), txs: referenceTxs());
      container = ProviderContainer(
        overrides: contractOverrides(db, today: today),
      );
      addTearDown(container.dispose);
    });

    test('activeProjections follows the events listener', () async {
      container.listen(activeProjectionsProvider, (_, _) {});
      await settle();
      final before = container.read(activeProjectionsProvider).requireValue;
      expect(before['c1']!.overdueAmount, r(196));

      await TypedRefs(db).contractEvent(kCid, 'e1').set(waive);
      await settle();
      final after = container.read(activeProjectionsProvider).requireValue;
      expect(after['c1']!.overdueAmount, Money.zero);
      expect(after['c1']!.interest!.interestWaived, r(196));
    });

    test(
      'interestProjection and payoff for one contract; events included',
      () async {
        container
          ..listen(interestProjectionProvider('c1'), (_, _) {})
          ..listen(payoffProvider('c1'), (_, _) {});
        await settle();
        expect(container.read(payoffProvider('c1')).value, r(10192));
        final ip = container.read(interestProjectionProvider('c1')).value!;
        expect(ip.principalOutstanding, r(9800));

        await TypedRefs(db).contractEvent(kCid, 'e1').set(waive);
        await settle();
        expect(container.read(payoffProvider('c1')).value, r(9996));
        expect(
          container
              .read(interestProjectionProvider('c1'))
              .value!
              .interestWaived,
          r(196),
        );
      },
    );

    test('ContractEventActions writes through the live view', () async {
      container.listen(contractViewProvider('c1'), (_, _) {});
      await settle();
      final view = container.read(contractViewProvider('c1')).value!;
      await container
          .read(contractEventActionsProvider)
          .deferInterest(view: view, periodDueDate: missed, note: 'Harvest');
      final events = await rawAll(db, 'contractEvents');
      expect(events.single['type'], 'interestDefer');
      final activity = await rawAll(db, 'activity');
      expect(activity.single['id'], events.single['activityId']);
      await settle();
      expect(
        container.read(contractViewProvider('c1')).value!.events,
        hasLength(1),
      );
    });

    test(
      'payoff of an upfront loan is its outstanding; missing is null',
      () async {
        await seedLoanUpfront(db);
        container
          ..listen(payoffProvider('u1'), (_, _) {})
          ..listen(payoffProvider('nope'), (_, _) {})
          ..listen(interestProjectionProvider('u1'), (_, _) {});
        await settle();
        expect(container.read(payoffProvider('u1')).value, r(30000));
        expect(container.read(interestProjectionProvider('u1')).value, isNull);
        expect(container.read(payoffProvider('nope')).hasValue, isTrue);
        expect(container.read(payoffProvider('nope')).value, isNull);
      },
    );

    test(
      'a closed interest loan counts in interest earned (full replay)',
      () async {
        // Closed on 28 Dec: ₹10,192 = ₹392 interest + ₹9,800 principal.
        final closed = interestLoan(status: ContractStatus.closed);
        await TypedRefs(db).contract(kCid, 'c1').set(closed);
        final refs = TypedRefs(db);
        for (final t in <LedgerTransaction>[
          ...referenceTxs(),
          itx('p4', 10192, today),
        ]) {
          await refs
              .transaction(kCid, t.id)
              .set(t.copyWith(contractActive: false));
        }
        container.listen(portfolioProvider, (_, _) {});
        await settle();
        final m = container.read(portfolioProvider).requireValue;
        // 7 Dec ₹200 + 14 Dec ₹200 + 28 Dec ₹392.
        expect(m.interestEarned, r(792));
        expect(m.principalRecovered, r(10000));
        expect(m.excessToReview, isEmpty);
      },
    );
  });
}

/// A ₹30,000 upfront loan `u1` with nothing paid.
Future<void> seedLoanUpfront(PathRecordingFirestore db) async {
  final refs = TypedRefs(db);
  final c = makeContract(id: 'u1', sanctioned: rs(30000), upfrontInput: 0);
  await refs.contract(kCid, 'u1').set(c);
  for (final i in scheduleFor(c)) {
    await refs.installment(kCid, i.id).set(i);
  }
}
