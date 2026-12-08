import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
import 'package:nordic_ledger/domain/activity/activity_feed.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../ledger/ledger_fixtures.dart';

const ActivityActor owner = ActivityActor(
  uid: 'uid-owner',
  name: 'Ravi',
  role: Role.owner,
  deviceId: 'dev-1',
);
final DateTime now = DateTime.utc(2026, 12, 3, 8, 35);

final Contract loan = makeContract(
  id: 'c1',
  loanNo: 7,
  borrowerName: 'Meena S.',
).copyWith(kind: ContractKind.interest, interestRateBps: 200);

ContractEvent ev(
  ContractEventType type, {
  String id = 'ev-1',
  String activityId = 'act-1',
  int? before = 200,
  int? after = 150,
  String? reason,
  String? note,
  String? reverses,
}) => ContractEvent(
  id: id,
  contractId: 'c1',
  borrowerId: 'b-c1',
  type: type,
  periodDueDate: type.isPeriodAction ? d(2026, 12, 1) : null,
  effectiveFrom: type == ContractEventType.rateChange ? d(2026, 12, 16) : null,
  rateBpsBefore: type == ContractEventType.rateChange ? before : null,
  rateBpsAfter: type == ContractEventType.rateChange ? after : null,
  reversesEventId: reverses,
  reason: reason,
  note: note,
  activityId: activityId,
  recordedBy: 'uid-owner',
  recordedByName: 'Ravi',
  clientRecordedAt: now,
  deviceId: 'dev-1',
);

ContractEvent reversalOf(ContractEvent original) => ev(
  ContractEventType.eventReversal,
  id: 'ev-r',
  activityId: 'act-r',
  reverses: original.id,
  reason: 'Entered by mistake',
);

void main() {
  group('ActivityType (Sprint 11)', () {
    const added = <ActivityType>[
      ActivityType.interestRateChanged,
      ActivityType.interestWaived,
      ActivityType.interestCapitalised,
      ActivityType.interestDeferred,
    ];

    test('money category, owner only, stored as the Dart name', () {
      for (final t in added) {
        expect(t.primaryCategory, ActivityCategory.money);
        expect(t.anyMember, isFalse);
      }
      expect(added.map((ActivityType t) => t.name), <String>[
        'interestRateChanged',
        'interestWaived',
        'interestCapitalised',
        'interestDeferred',
      ]);
    });

    test('labels and tones', () {
      expect(added.map(activityTypeLabel), <String>[
        'Rate changed',
        'Interest waived',
        'Interest added to principal',
        'Interest deferred',
      ]);
      expect(added.map(activityTone), <ActivityTone>[
        ActivityTone.neutral,
        ActivityTone.destructive,
        ActivityTone.neutral,
        ActivityTone.schedule,
      ]);
    });
  });

  group('helpers', () {
    test('activityRatePercent', () {
      expect(activityRatePercent(200), '2%');
      expect(activityRatePercent(150), '1.5%');
      expect(activityRatePercent(125), '1.25%');
      expect(activityRatePercent(5), '0.05%');
      expect(activityRatePercent(5000), '50%');
    });

    test('activityTypeForContractEvent', () {
      expect(
        activityTypeForContractEvent(ContractEventType.rateChange),
        ActivityType.interestRateChanged,
      );
      expect(
        activityTypeForContractEvent(ContractEventType.interestWaive),
        ActivityType.interestWaived,
      );
      expect(
        activityTypeForContractEvent(ContractEventType.interestCapitalise),
        ActivityType.interestCapitalised,
      );
      expect(
        activityTypeForContractEvent(ContractEventType.interestDefer),
        ActivityType.interestDeferred,
      );
      expect(
        () => activityTypeForContractEvent(ContractEventType.eventReversal),
        throwsArgumentError,
      );
    });
  });

  group('ActivityBuilder', () {
    test(
      'interestRateChanged: rate before → after, entry id from the event',
      () {
        final e = ActivityBuilder.interestRateChanged(
          contract: loan,
          event: ev(ContractEventType.rateChange, note: 'Good payer'),
          actor: owner,
          now: now,
        );
        expect(e.id, 'act-1');
        expect(e.type, ActivityType.interestRateChanged);
        expect(e.categories, <ActivityCategory>[ActivityCategory.money]);
        expect(e.subjectKind, ActivitySubjectKind.contract);
        expect(e.subjectId, 'c1');
        expect(e.subjectLabel, 'Loan #07 · Meena S.');
        expect(e.contractId, 'c1');
        expect(e.borrowerId, 'b-c1');
        expect(e.loanNo, 7);
        expect(e.amount, isNull);
        expect(e.reason, 'Good payer');
        expect(e.changes, const <ActivityChange>[
          ActivityChange(field: 'Rate per period', before: '2%', after: '1.5%'),
        ]);
        expect(e.meta, <String, dynamic>{
          'eventId': 'ev-1',
          'effectiveFrom': '2026-12-16',
          'rateBpsBefore': 200,
          'rateBpsAfter': 150,
        });
        expect(
          activitySummary(e),
          'Changed rate on Loan #07 · Meena S. · 2% → 1.5%',
        );
      },
    );

    test('a rate change without both rates has no change row', () {
      for (final pair in <List<int?>>[
        <int?>[null, 150],
        <int?>[200, null],
      ]) {
        final e = ActivityBuilder.interestRateChanged(
          contract: loan,
          event: ev(
            ContractEventType.rateChange,
            before: pair[0],
            after: pair[1],
          ),
          actor: owner,
          now: now,
        );
        expect(e.changes, isNull);
      }
    });

    test('interestWaived with an amount and a reason', () {
      final e = ActivityBuilder.interestWaived(
        contract: loan,
        event: ev(ContractEventType.interestWaive, reason: 'Hospital'),
        actor: owner,
        now: now,
        amount: rs(200),
      );
      expect(e.type, ActivityType.interestWaived);
      expect(e.amount, rs(200));
      expect(e.reason, 'Hospital');
      expect(e.changes, isNull);
      expect(e.meta, <String, dynamic>{
        'eventId': 'ev-1',
        'periodDueDate': '2026-12-01',
      });
      expect(activitySummary(e), 'Waived ₹200 interest on Loan #07 · Meena S.');
    });

    test('interestCapitalised without an amount', () {
      final e = ActivityBuilder.interestCapitalised(
        contract: loan,
        event: ev(ContractEventType.interestCapitalise),
        actor: owner,
        now: now,
      );
      expect(e.type, ActivityType.interestCapitalised);
      expect(e.amount, isNull);
      expect(e.reason, isNull);
      expect(
        activitySummary(e),
        'Added interest to principal on Loan #07 · Meena S.',
      );
      final withAmount = ActivityBuilder.interestCapitalised(
        contract: loan,
        event: ev(ContractEventType.interestCapitalise),
        actor: owner,
        now: now,
        amount: rs(150),
      );
      expect(
        activitySummary(withAmount),
        'Added ₹150 interest to principal on Loan #07 · Meena S.',
      );
    });

    test('interestDeferred', () {
      final e = ActivityBuilder.interestDeferred(
        contract: loan,
        event: ev(ContractEventType.interestDefer),
        actor: owner,
        now: now,
        amount: rs(200),
      );
      expect(e.type, ActivityType.interestDeferred);
      expect(
        activitySummary(e),
        'Deferred ₹200 interest on Loan #07 · Meena S.',
      );
    });

    test('a factory refuses an event of another type', () {
      final wrong = ev(ContractEventType.interestDefer);
      expect(
        () => ActivityBuilder.interestRateChanged(
          contract: loan,
          event: wrong,
          actor: owner,
          now: now,
        ),
        throwsArgumentError,
      );
      expect(
        () => ActivityBuilder.interestWaived(
          contract: loan,
          event: wrong,
          actor: owner,
          now: now,
        ),
        throwsArgumentError,
      );
      expect(
        () => ActivityBuilder.interestCapitalised(
          contract: loan,
          event: wrong,
          actor: owner,
          now: now,
        ),
        throwsArgumentError,
      );
      expect(
        () => ActivityBuilder.interestDeferred(
          contract: loan,
          event: ev(ContractEventType.interestWaive),
          actor: owner,
          now: now,
        ),
        throwsArgumentError,
      );
    });

    group('contractEventReversed', () {
      test('rate change: same type, meta.reversal, rate going back', () {
        final original = ev(ContractEventType.rateChange);
        final e = ActivityBuilder.contractEventReversed(
          contract: loan,
          original: original,
          reversal: reversalOf(original),
          actor: owner,
          now: now,
        );
        expect(e.id, 'act-r');
        expect(e.type, ActivityType.interestRateChanged);
        expect(e.reason, 'Entered by mistake');
        expect(e.changes, const <ActivityChange>[
          ActivityChange(field: 'Rate per period', before: '1.5%', after: '2%'),
        ]);
        expect(e.meta, <String, dynamic>{
          'eventId': 'ev-r',
          'reversesEventId': 'ev-1',
          'reversal': true,
          'effectiveFrom': '2026-12-16',
          'rateBpsBefore': 200,
          'rateBpsAfter': 150,
        });
        expect(
          activitySummary(e),
          'Reversed rate change on Loan #07 · Meena S. · 1.5% → 2%',
        );
      });

      test('each period action', () {
        final cases = <ContractEventType, (ActivityType, String)>{
          ContractEventType.interestWaive: (
            ActivityType.interestWaived,
            'Reversed interest waiver on Loan #07 · Meena S.',
          ),
          ContractEventType.interestCapitalise: (
            ActivityType.interestCapitalised,
            'Reversed interest added to principal on Loan #07 · Meena S.',
          ),
          ContractEventType.interestDefer: (
            ActivityType.interestDeferred,
            'Reversed interest deferral on Loan #07 · Meena S.',
          ),
        };
        for (final entry in cases.entries) {
          final original = ev(entry.key);
          final e = ActivityBuilder.contractEventReversed(
            contract: loan,
            original: original,
            reversal: reversalOf(original),
            actor: owner,
            now: now,
            amount: rs(200),
          );
          expect(e.type, entry.value.$1);
          expect(e.amount, rs(200));
          expect(e.meta, <String, dynamic>{
            'eventId': 'ev-r',
            'reversesEventId': 'ev-1',
            'reversal': true,
            'periodDueDate': '2026-12-01',
          });
          expect(activitySummary(e), entry.value.$2);
        }
      });

      test(
        'refuses a non-reversal, a mismatched id, or reversing a reversal',
        () {
          final original = ev(ContractEventType.interestDefer);
          expect(
            () => ActivityBuilder.contractEventReversed(
              contract: loan,
              original: original,
              reversal: ev(ContractEventType.interestWaive),
              actor: owner,
              now: now,
            ),
            throwsArgumentError,
          );
          expect(
            () => ActivityBuilder.contractEventReversed(
              contract: loan,
              original: original,
              reversal: ev(
                ContractEventType.eventReversal,
                id: 'ev-r',
                reverses: 'ev-other',
              ),
              actor: owner,
              now: now,
            ),
            throwsArgumentError,
          );
          final firstReversal = reversalOf(original);
          expect(
            () => ActivityBuilder.contractEventReversed(
              contract: loan,
              original: firstReversal,
              reversal: ev(
                ContractEventType.eventReversal,
                id: 'ev-r2',
                reverses: 'ev-r',
              ),
              actor: owner,
              now: now,
            ),
            throwsArgumentError,
          );
        },
      );
    });
  });

  test('a money amount formats with Indian grouping', () {
    final e = ActivityBuilder.interestWaived(
      contract: loan,
      event: ev(ContractEventType.interestWaive, reason: 'r'),
      actor: owner,
      now: now,
      amount: const Money(12345600),
    );
    expect(
      activitySummary(e),
      'Waived ₹1,23,456 interest on Loan #07 · Meena S.',
    );
  });
}
