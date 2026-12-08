import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/data/contract_event_repository.dart';
import 'package:nordic_ledger/features/payments/data/payment_repository.dart'
    show PaymentRepository, RecordPaymentCommand;

import 'interest_test_support.dart';

/// Sprint 11b (Task 47): owner actions on the reference interest loan
/// (₹10,000 at 2% a week; 7 Dec ₹200 and 14 Dec ₹400 paid, 21 Dec ₹196
/// missed), on Mon 28 Dec 2026.
void main() {
  late PathRecordingFirestore db;
  late ContractEventRepository repo;
  final today = day(2026, 12, 28);
  final missed = day(2026, 12, 21);

  setUp(() async {
    db = PathRecordingFirestore();
    repo = ContractEventRepository(
      firestore: db,
      clock: clockAt(today),
      uuid: SeqUuid(),
    );
    await seedInterest(db, interestLoan(), txs: referenceTxs());
  });

  Future<ContractEventTarget> target({Role role = Role.owner}) async =>
      ContractEventTarget(
        cid: kCid,
        snapshot: await readInterestSnapshot(db, 'c1'),
        actor: kActor,
        role: role,
      );

  /// The event and activity written by the only batch so far.
  Future<(Map<String, dynamic>, Map<String, dynamic>)> written() async {
    final batches = db.since(0);
    expect(batches, hasLength(1));
    expect(batches.single.paths, <String>[
      'companies/$kCid/contractEvents/id-0',
      'companies/$kCid/activity/id-1',
    ]);
    final e = (await rawDoc(db, 'contractEvents/id-0'))!;
    final a = (await rawDoc(db, 'activity/id-1'))!;
    expect(e['recordedAt'], isA<Timestamp>());
    expect(e['clientRecordedAt'], isA<Timestamp>());
    expect(a['recordedAt'], isA<Timestamp>());
    expect(a['occurredAt'], isA<Timestamp>());
    return (
      <String, dynamic>{...e}
        ..remove('recordedAt')
        ..remove('clientRecordedAt'),
      <String, dynamic>{...a}
        ..remove('recordedAt')
        ..remove('occurredAt'),
    );
  }

  Map<String, dynamic> activityBase(String type, {int? amount}) =>
      <String, dynamic>{
        'type': type,
        'categories': <String>['money'],
        'actorUid': kOwnerUid,
        'actorName': 'Ravi',
        'actorRole': 'owner',
        'deviceId': 'dev-1',
        'subjectKind': 'contract',
        'subjectId': 'c1',
        'subjectLabel': 'Loan #01 · Ravi Kumar',
        'contractId': 'c1',
        'borrowerId': 'b-c1',
        'loanNo': 1,
        'amountPaise': ?amount,
        'schemaVersion': 1,
      };

  const eventBase = <String, dynamic>{
    'contractId': 'c1',
    'borrowerId': 'b-c1',
    'activityId': 'id-1',
    'recordedBy': kOwnerUid,
    'recordedByName': 'Ravi',
    'deviceId': 'dev-1',
    'schemaVersion': 1,
  };

  test('changeRate: event + activity in one batch, exact maps', () async {
    final res = await repo.changeRate(
      await target(),
      effectiveFrom: day(2027, 1, 4),
      newRateBps: 150,
      note: ' Agreed at visit ',
    );
    expect(res.id, 'id-0');
    final (e, a) = await written();
    expect(e, <String, dynamic>{
      ...eventBase,
      'type': 'rateChange',
      'effectiveFrom': '2027-01-04',
      'rateBpsBefore': 200,
      'rateBpsAfter': 150,
      'note': 'Agreed at visit',
    });
    expect(a, <String, dynamic>{
      ...activityBase('interestRateChanged'),
      'reason': 'Agreed at visit',
      'changes': <Map<String, dynamic>>[
        <String, dynamic>{
          'field': 'Rate per period',
          'before': '2%',
          'after': '1.5%',
        },
      ],
      'meta': <String, dynamic>{
        'eventId': 'id-0',
        'effectiveFrom': '2027-01-04',
        'rateBpsBefore': 200,
        'rateBpsAfter': 150,
      },
    });
  });

  test('changeRate validation: past / today / off-schedule date, same rate, '
      'out of range; nothing written', () async {
    Future<void> refused(CivilDate from, int bps, String field) async {
      await expectLater(
        repo.changeRate(await target(), effectiveFrom: from, newRateBps: bps),
        throwsA(
          isA<ValidationFailure>().having(
            (ValidationFailure f) => f.field,
            'field',
            field,
          ),
        ),
      );
    }

    await refused(day(2026, 12, 21), 150, ContractEventFields.effectiveFrom);
    await refused(today, 150, ContractEventFields.effectiveFrom);
    await refused(day(2027, 1, 5), 150, ContractEventFields.effectiveFrom);
    await refused(day(2027, 1, 4), 200, ContractEventFields.interestRateBps);
    await refused(day(2027, 1, 4), 0, ContractEventFields.interestRateBps);
    await refused(day(2027, 1, 4), 5001, ContractEventFields.interestRateBps);
    expect(db.batches, isEmpty);
  });

  test(
    'waiveInterest: the engine amount on the entry; reason required',
    () async {
      await expectLater(
        repo.waiveInterest(await target(), periodDueDate: missed, reason: '  '),
        throwsA(isA<ValidationFailure>()),
      );
      expect(db.batches, isEmpty);
      await repo.waiveInterest(
        await target(),
        periodDueDate: missed,
        reason: 'Hospital bills',
      );
      final (e, a) = await written();
      expect(e, <String, dynamic>{
        ...eventBase,
        'type': 'interestWaive',
        'periodDueDate': '2026-12-21',
        'reason': 'Hospital bills',
      });
      expect(a, <String, dynamic>{
        ...activityBase('interestWaived', amount: 19600),
        'reason': 'Hospital bills',
        'meta': <String, dynamic>{
          'eventId': 'id-0',
          'periodDueDate': '2026-12-21',
        },
      });
    },
  );

  test(
    'capitaliseInterest and deferInterest write their own type only',
    () async {
      await repo.capitaliseInterest(await target(), periodDueDate: missed);
      final (e, a) = await written();
      expect(e, <String, dynamic>{
        ...eventBase,
        'type': 'interestCapitalise',
        'periodDueDate': '2026-12-21',
      });
      expect(a, <String, dynamic>{
        ...activityBase('interestCapitalised', amount: 19600),
        'meta': <String, dynamic>{
          'eventId': 'id-0',
          'periodDueDate': '2026-12-21',
        },
      });

      // A second action on the same period is refused.
      await expectLater(
        repo.deferInterest(await target(), periodDueDate: missed),
        throwsA(isA<ValidationFailure>()),
      );
      expect(db.batches, hasLength(1));
    },
  );

  test('deferInterest: exact maps with a note', () async {
    await repo.deferInterest(
      await target(),
      periodDueDate: missed,
      note: 'Till harvest',
    );
    final (e, a) = await written();
    expect(e, <String, dynamic>{
      ...eventBase,
      'type': 'interestDefer',
      'periodDueDate': '2026-12-21',
      'note': 'Till harvest',
    });
    expect(a['type'], 'interestDeferred');
    expect(a['amountPaise'], 19600);
    expect(a['reason'], 'Till harvest');
  });

  test(
    'period actions only on an overdue period with unpaid interest',
    () async {
      for (final p in <CivilDate>[
        day(2026, 12, 7), // paid
        today, // due today, not overdue
        day(2026, 12, 22), // not a due date
        day(2027, 1, 4), // future
      ]) {
        await expectLater(
          repo.deferInterest(await target(), periodDueDate: p),
          throwsA(
            isA<ValidationFailure>().having(
              (ValidationFailure f) => f.field,
              'field',
              ContractEventFields.periodDueDate,
            ),
          ),
          reason: '$p',
        );
      }
      expect(db.batches, isEmpty);
    },
  );

  test('collectors are refused every action; nothing written', () async {
    final t = await target(role: Role.collector);
    for (final f in <Future<Object?> Function()>[
      () => repo.changeRate(t, effectiveFrom: day(2027, 1, 4), newRateBps: 150),
      () => repo.waiveInterest(t, periodDueDate: missed, reason: 'x'),
      () => repo.capitaliseInterest(t, periodDueDate: missed),
      () => repo.deferInterest(t, periodDueDate: missed),
      () => repo.reverseEvent(t, eventId: 'e1', reason: 'x'),
    ]) {
      await expectLater(f(), throwsA(isA<PermissionDeniedFailure>()));
    }
    expect(db.batches, isEmpty);
  });

  test('an upfront loan has no owner interest actions', () async {
    await seedInterest(
      db,
      interestLoan().copyWith(kind: ContractKind.upfront),
      txs: referenceTxs(),
    );
    await expectLater(
      repo.deferInterest(await target(), periodDueDate: missed),
      throwsA(isA<ValidationFailure>()),
    );
    expect(db.batches, isEmpty);
  });

  group('reverseEvent', () {
    setUp(() async {
      await seedInterest(
        db,
        interestLoan(),
        txs: referenceTxs(),
        events: <ContractEvent>[
          ownerEvent(
            'e1',
            ContractEventType.interestWaive,
            day(2026, 12, 22),
            period: missed,
          ),
          ownerEvent(
            'r1',
            ContractEventType.rateChange,
            day(2026, 12, 22),
            from: day(2027, 1, 4),
            before: 200,
            after: 150,
          ),
        ],
      );
    });

    test(
      'reversal of a waive: original type, meta.reversal, engine amount',
      () async {
        await repo.reverseEvent(
          await target(),
          eventId: 'e1',
          reason: 'Entered by mistake',
        );
        final (e, a) = await written();
        expect(e, <String, dynamic>{
          ...eventBase,
          'type': 'eventReversal',
          'reversesEventId': 'e1',
          'reason': 'Entered by mistake',
        });
        expect(a, <String, dynamic>{
          ...activityBase('interestWaived', amount: 19600),
          'reason': 'Entered by mistake',
          'meta': <String, dynamic>{
            'eventId': 'id-0',
            'reversesEventId': 'e1',
            'reversal': true,
            'periodDueDate': '2026-12-21',
          },
        });
      },
    );

    test('reversal of a rate change shows the rate going back', () async {
      await repo.reverseEvent(await target(), eventId: 'r1', reason: 'Oops');
      final (_, a) = await written();
      expect(a['type'], 'interestRateChanged');
      expect(a['changes'], <Map<String, dynamic>>[
        <String, dynamic>{
          'field': 'Rate per period',
          'before': '1.5%',
          'after': '2%',
        },
      ]);
      expect((a['meta'] as Map<String, dynamic>)['reversal'], isTrue);
      expect(a.containsKey('amountPaise'), isFalse);
    });

    test('unknown, already reversed, or a reversal: refused', () async {
      await expectLater(
        repo.reverseEvent(await target(), eventId: 'nope', reason: 'x'),
        throwsA(isA<NotFoundFailure>()),
      );
      await expectLater(
        repo.reverseEvent(await target(), eventId: 'e1', reason: ' '),
        throwsA(isA<ValidationFailure>()),
      );
      await repo.reverseEvent(await target(), eventId: 'e1', reason: 'x');
      await expectLater(
        repo.reverseEvent(await target(), eventId: 'e1', reason: 'again'),
        throwsA(
          isA<ValidationFailure>().having(
            (ValidationFailure f) => f.message,
            'message',
            'This action has already been reversed.',
          ),
        ),
      );
      await expectLater(
        repo.reverseEvent(await target(), eventId: 'id-0', reason: 'x'),
        throwsA(isA<NotFoundFailure>()),
      );
      expect(db.batches, hasLength(1));
    });

    test('a waive that let the loan close: reversing it reopens the loan '
        '(same batch)', () async {
      // With 21 Dec waived the 28 Dec payoff is ₹9,800 + ₹196.
      final payments = PaymentRepository(
        firestore: db,
        clock: clockAt(today),
        uuid: SeqUuid('p'),
      );
      final paid = await payments.recordPayment(
        RecordPaymentCommand(
          cid: kCid,
          snapshot: await readInterestSnapshot(db, 'c1'),
          amount: r(9996),
          paidOn: today,
          mode: PaymentMode.cash,
          actor: kActor,
        ),
      );
      expect(paid.closed, isTrue);
      expect((await rawDoc(db, 'contracts/c1'))!['status'], 'closed');
      final from = db.batches.length;

      await repo.reverseEvent(await target(), eventId: 'e1', reason: 'x');
      final batches = db.since(from);
      expect(batches, hasLength(1));
      expect(batches.single.paths.take(3), <String>[
        'companies/$kCid/contractEvents/id-0',
        'companies/$kCid/activity/id-1',
        'companies/$kCid/contracts/c1',
      ]);
      final c = (await rawDoc(db, 'contracts/c1'))!;
      expect(c['status'], 'active');
      expect(c['closedAt'], isNull);
      for (final t in await rawAll(db, 'transactions')) {
        expect(t['contractActive'], isTrue, reason: '${t['id']}');
      }
    });
  });

  test('a closed loan refuses new actions other than reversals', () async {
    await seedInterest(
      db,
      interestLoan(status: ContractStatus.closed),
      txs: referenceTxs(),
    );
    await expectLater(
      repo.changeRate(
        await target(),
        effectiveFrom: day(2027, 1, 4),
        newRateBps: 150,
      ),
      throwsA(isA<ValidationFailure>()),
    );
    expect(db.batches, isEmpty);
  });
}
