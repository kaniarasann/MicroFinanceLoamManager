import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/activity_writer.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
import 'package:nordic_ledger/domain/activity/activity_feed.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../ledger/ledger_fixtures.dart';

const ActivityActor collector = ActivityActor(
  uid: 'uid-col',
  name: 'Suresh',
  role: Role.collector,
  deviceId: 'dev-2',
);
final DateTime now = DateTime.utc(2026, 12, 14, 5, 30);

final Contract loan = makeContract(
  id: 'c1',
  loanNo: 4,
  borrowerName: 'Suresh Verma',
);

Promise promise({PromiseReason reason = PromiseReason.notHome, String? text}) =>
    Promise(
      id: 'pr-1',
      type: PromiseType.promise,
      contractId: 'c1',
      borrowerId: 'b-c1',
      loanNo: 4,
      promisedOn: d(2026, 12, 16),
      amount: rs(3500),
      reasonCode: reason,
      reasonText: text,
      recordedOnDate: d(2026, 12, 14),
      activityId: 'act-1',
      recordedBy: 'uid-col',
      recordedByName: 'Suresh',
      clientRecordedAt: now,
    );

Promise withdrawal({String? note, String target = 'pr-1'}) => Promise(
  id: 'wd-1',
  type: PromiseType.withdrawal,
  contractId: 'c1',
  borrowerId: 'b-c1',
  loanNo: 4,
  withdrawsId: target,
  note: note,
  recordedOnDate: d(2026, 12, 14),
  activityId: 'act-2',
  recordedBy: 'uid-col',
  recordedByName: 'Suresh',
  clientRecordedAt: now,
);

void main() {
  group('ActivityType (Sprint 12)', () {
    test('both promise types are money, any member, stored by name', () {
      for (final t in <ActivityType>[
        ActivityType.promiseRecorded,
        ActivityType.promiseWithdrawn,
      ]) {
        expect(t.primaryCategory, ActivityCategory.money);
        expect(t.anyMember, isTrue);
      }
      expect(ActivityType.promiseRecorded.name, 'promiseRecorded');
      expect(ActivityType.promiseWithdrawn.name, 'promiseWithdrawn');
    });
  });

  group('ActivityBuilder.promiseRecorded', () {
    test('the stored map has exactly the keys the rules accept', () {
      final e = ActivityBuilder.promiseRecorded(
        contract: loan,
        promise: promise(),
        actor: collector,
        now: now,
      );
      final m = ActivityWriter.toFirestore(e);
      expect(m.keys.toSet(), <String>{
        'type',
        'categories',
        'actorUid',
        'actorName',
        'actorRole',
        'occurredAt',
        'recordedAt',
        'deviceId',
        'subjectKind',
        'subjectId',
        'subjectLabel',
        'contractId',
        'borrowerId',
        'loanNo',
        'amountPaise',
        'meta',
        'schemaVersion',
      });
      expect(e.id, 'act-1');
      expect(m['type'], 'promiseRecorded');
      expect(m['categories'], <String>['money']);
      expect(m['subjectKind'], 'contract');
      expect(m['subjectId'], 'c1');
      expect(m['subjectLabel'], 'Loan #04 · Suresh Verma');
      expect(m['amountPaise'], 350000);
      expect(m['meta'], <String, dynamic>{
        'promiseId': 'pr-1',
        'promisedOn': '2026-12-16',
        'reasonCode': 'notHome',
      });
    });

    test('the free text is the reason', () {
      final e = ActivityBuilder.promiseRecorded(
        contract: loan,
        promise: promise(reason: PromiseReason.other, text: 'Shop closed'),
        actor: collector,
        now: now,
      );
      expect(e.reason, 'Shop closed');
    });

    test('refuses a withdrawal or another loan', () {
      expect(
        () => ActivityBuilder.promiseRecorded(
          contract: loan,
          promise: withdrawal(),
          actor: collector,
          now: now,
        ),
        throwsArgumentError,
      );
      expect(
        () => ActivityBuilder.promiseRecorded(
          contract: makeContract(id: 'c2'),
          promise: promise(),
          actor: collector,
          now: now,
        ),
        throwsArgumentError,
      );
    });
  });

  group('ActivityBuilder.promiseWithdrawn', () {
    test('names the withdrawn promise, no amount, note as reason', () {
      final e = ActivityBuilder.promiseWithdrawn(
        contract: loan,
        original: promise(),
        withdrawal: withdrawal(note: 'Paid at office'),
        actor: collector,
        now: now,
      );
      final m = ActivityWriter.toFirestore(e);
      expect(e.id, 'act-2');
      expect(m['type'], 'promiseWithdrawn');
      expect(m['categories'], <String>['money']);
      expect(m.containsKey('amountPaise'), isFalse);
      expect(m['reason'], 'Paid at office');
      expect(m['meta'], <String, dynamic>{
        'promiseId': 'pr-1',
        'promisedOn': '2026-12-16',
        'reasonCode': 'notHome',
        'withdrawalId': 'wd-1',
      });
    });

    test('refuses a withdrawal of another promise or loan', () {
      expect(
        () => ActivityBuilder.promiseWithdrawn(
          contract: loan,
          original: promise(),
          withdrawal: withdrawal(target: 'pr-9'),
          actor: collector,
          now: now,
        ),
        throwsArgumentError,
      );
      expect(
        () => ActivityBuilder.promiseWithdrawn(
          contract: loan,
          original: promise(),
          withdrawal: promise(),
          actor: collector,
          now: now,
        ),
        throwsArgumentError,
      );
      expect(
        () => ActivityBuilder.promiseWithdrawn(
          contract: makeContract(id: 'c2'),
          original: promise(),
          withdrawal: withdrawal(),
          actor: collector,
          now: now,
        ),
        throwsArgumentError,
      );
    });
  });

  group('feed labels', () {
    final recorded = ActivityBuilder.promiseRecorded(
      contract: loan,
      promise: promise(),
      actor: collector,
      now: now,
    );
    final other = ActivityBuilder.promiseRecorded(
      contract: loan,
      promise: promise(reason: PromiseReason.other, text: 'Shop closed'),
      actor: collector,
      now: now,
    );
    final withdrawn = ActivityBuilder.promiseWithdrawn(
      contract: loan,
      original: promise(reason: PromiseReason.travelling),
      withdrawal: withdrawal(),
      actor: collector,
      now: now,
    );

    test('type labels, tones', () {
      expect(
        activityTypeLabel(ActivityType.promiseRecorded),
        'Promise recorded',
      );
      expect(
        activityTypeLabel(ActivityType.promiseWithdrawn),
        'Promise withdrawn',
      );
      expect(activityEventLabel(recorded), 'Promise recorded');
      expect(activityTone(ActivityType.promiseRecorded), ActivityTone.schedule);
      expect(activityTone(ActivityType.promiseWithdrawn), ActivityTone.neutral);
    });

    test('summary: "Promise recorded · ₹3,500 by 16 Dec on Loan #04 · …"', () {
      expect(
        activitySummary(recorded),
        'Promise recorded · ₹3,500 by 16 Dec on Loan #04 · Suresh Verma',
      );
      expect(
        activitySummary(withdrawn),
        'Promise withdrawn on Loan #04 · Suresh Verma',
      );
    });

    test('summary without a date in meta', () {
      final bare = recorded.copyWith(meta: <String, dynamic>{'promiseId': 'x'});
      expect(
        activitySummary(bare),
        'Promise recorded · ₹3,500 on Loan #04 · Suresh Verma',
      );
    });

    test('brief: the quick-pick reason; "other" leaves it to the reason', () {
      expect(activityInterestBrief(recorded), 'Not at home');
      expect(activityInterestBrief(other), isNull);
      expect(other.reason, 'Shop closed');
      expect(
        activityInterestBrief(withdrawn),
        'Was due by 16 Dec · Travelling',
      );
      expect(
        activityInterestBrief(
          withdrawn.copyWith(meta: <String, dynamic>{'promiseId': 'pr-1'}),
        ),
        isNull,
      );
    });

    test('detail lines: promised by + reason', () {
      expect(activityInterestDetails(recorded), const <ActivityDetailLine>[
        ActivityDetailLine('Promised by', text: '16 Dec 2026'),
        ActivityDetailLine('Reason', text: 'Not at home'),
      ]);
      expect(activityInterestDetails(other), const <ActivityDetailLine>[
        ActivityDetailLine('Promised by', text: '16 Dec 2026'),
      ]);
    });

    test('reason labels; unknown or missing codes read as none', () {
      expect(PromiseReason.values.map(promiseReasonLabel), <String>[
        'Not at home',
        'Salary/payment delayed',
        'Sick / emergency',
        'Travelling',
        'Other',
      ]);
      expect(
        activityPromiseReason(
          recorded.copyWith(meta: <String, dynamic>{'reasonCode': 'nope'}),
        ),
        isNull,
      );
      expect(activityPromiseReason(recorded.copyWith(meta: null)), isNull);
    });
  });
}
