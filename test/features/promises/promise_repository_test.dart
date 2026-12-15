import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/firebase/firestore_paths.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/promises/data/promise_repository.dart';
import 'package:uuid/data.dart';
import 'package:uuid/uuid.dart';

import '../../domain/ledger/interest_fixtures.dart' as ifx;
import '../../domain/ledger/ledger_fixtures.dart';

const String _cid = 'co1';

// Upfront reference loan (ledger_fixtures): on Tue 14 Nov 2023 rows 31 Oct
// + 7 Nov are overdue (₹20,000) and 14 Nov is due today (₹10,000).
final CivilDate _today = d(2023, 11, 14);

const LedgerActor _owner = LedgerActor(
  uid: 'uid-owner',
  name: 'Ravi',
  deviceId: 'dev-1',
);
const LedgerActor _collector = LedgerActor(
  uid: 'uid-col',
  name: 'Suresh',
  deviceId: 'dev-2',
  role: Role.collector,
);
const LedgerActor _collector2 = LedgerActor(
  uid: 'uid-col2',
  name: 'Meena',
  deviceId: 'dev-3',
  role: Role.collector,
);

final RegExp _uuidV4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

/// Batches apply to the local store; [offline] ones never get a server ack.
final class _Db extends FakeFirebaseFirestore {
  bool offline = false;
  int batches = 0;

  @override
  WriteBatch batch() {
    batches++;
    return _Batch(super.batch(), this);
  }
}

final class _Batch implements WriteBatch {
  _Batch(this._inner, this._db);
  final WriteBatch _inner;
  final _Db _db;

  @override
  Future<void> commit() {
    final applied = _inner.commit();
    return _db.offline ? Completer<void>().future : applied;
  }

  @override
  void delete(DocumentReference<Object?> document) => _inner.delete(document);

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) =>
      _inner.set(document, data, options);

  @override
  void update<T>(DocumentReference<T> document, T data) =>
      _inner.update(document, data);
}

/// Hands out the same ids again after [reset] (a retried batch).
final class _ReplayUuid extends Uuid {
  int n = 0;
  void reset() => n = 0;

  @override
  // The deprecated `options` parameter is part of the overridden signature.
  // ignore: deprecated_member_use
  String v4({Map<String, dynamic>? options, V4Options? config}) => 'id-${n++}';
}

void main() {
  late _Db db;
  late PromiseRepository repo;
  final contract = makeContract();
  final projection = project(contract, const <LedgerTransaction>[], _today);

  PromiseRepository repoAt(CivilDate day, {Uuid uuid = const Uuid()}) =>
      PromiseRepository(
        firestore: db,
        clock: FixedClock.ist(day.year, day.month, day.day, 11),
        uuid: uuid,
        commitGrace: const Duration(milliseconds: 20),
      );

  setUp(() {
    db = _Db();
    repo = repoAt(_today);
  });

  RecordPromiseCommand cmd({
    Contract? c,
    ContractProjection? p,
    CivilDate? promisedOn,
    Money? amount,
    PromiseReason reason = PromiseReason.notHome,
    String? reasonText,
    Promise? open,
    LedgerActor actor = _collector,
  }) => RecordPromiseCommand(
    cid: _cid,
    contract: c ?? contract,
    projection: p ?? projection,
    promisedOn: promisedOn ?? d(2023, 11, 16),
    amount: amount ?? rs(3500),
    reasonCode: reason,
    reasonText: reasonText,
    openPromise: open,
    actor: actor,
  );

  Future<List<Map<String, dynamic>>> all(
    String col,
  ) async => <Map<String, dynamic>>[
    for (final s in (await db.collection('companies/$_cid/$col').get()).docs)
      <String, dynamic>{'_id': s.id, ...s.data()},
  ];

  Future<Promise> readPromise(String id) async {
    final s = await db.doc(FirestorePaths.promise(_cid, id)).get();
    final data = <String, dynamic>{...s.data()!};
    for (final k in <String>['recordedAt', 'clientRecordedAt']) {
      final v = data[k];
      if (v is Timestamp) data[k] = v.toDate().toUtc().toIso8601String();
    }
    return Promise.fromJson(<String, dynamic>{...data, 'id': id});
  }

  Future<void> expectNothingWritten() async {
    expect(await all('promises'), isEmpty);
    expect(await all('activity'), isEmpty);
  }

  group('record', () {
    test('writes the promise and exactly one activity in one batch', () async {
      final r = await repo.record(
        cmd(reasonText: '  Gone to the market  ', amount: rs(3500)),
      );
      expect(r.outcome, WriteOutcome.synced);
      expect(r.id, matches(_uuidV4));
      expect(db.batches, 1);

      final promises = await all('promises');
      final acts = await all('activity');
      expect(promises, hasLength(1));
      expect(acts, hasLength(1));
      final p = promises.single;
      expect(p['_id'], r.id);
      expect(p['type'], 'promise');
      expect(p['contractId'], 'c1');
      expect(p['borrowerId'], 'b-c1');
      expect(p['loanNo'], 1);
      expect(p['promisedOn'], '2023-11-16');
      expect(p['amountPaise'], 350000);
      expect(p['reasonCode'], 'notHome');
      expect(p['reasonText'], 'Gone to the market');
      expect(p['recordedOnDate'], '2023-11-14');
      expect(p['recordedBy'], 'uid-col');
      expect(p['recordedByName'], 'Suresh');
      expect(p['recordedAt'], isA<Timestamp>());
      expect(p['clientRecordedAt'], isA<Timestamp>());
      expect(p['schemaVersion'], 1);
      expect(p['activityId'], matches(_uuidV4));
      expect(p['activityId'], isNot(r.id));
      for (final k in <String>['id', 'deviceId', 'withdrawsId', 'note']) {
        expect(p.containsKey(k), isFalse, reason: k);
      }

      final a = acts.single;
      expect(a['_id'], p['activityId']);
      expect(a['type'], 'promiseRecorded');
      expect(a['categories'], <String>['money']);
      expect(a['actorUid'], 'uid-col');
      expect(a['actorName'], 'Suresh');
      expect(a['actorRole'], 'collector');
      expect(a['deviceId'], 'dev-2');
      expect(a['subjectKind'], 'contract');
      expect(a['subjectId'], 'c1');
      expect(a['subjectLabel'], 'Loan #01 · Anita Sharma');
      expect(a['contractId'], 'c1');
      expect(a['borrowerId'], 'b-c1');
      expect(a['loanNo'], 1);
      expect(a['amountPaise'], 350000);
      expect(a['reason'], 'Gone to the market');
      expect(a['meta'], <String, dynamic>{
        'promiseId': r.id,
        'promisedOn': '2023-11-16',
        'reasonCode': 'notHome',
      });
      expect(a['schemaVersion'], 1);
    });

    test('a quick-pick reason with blank text stores no reasonText', () async {
      final r = await repo.record(cmd(reasonText: '   '));
      final p = (await all('promises')).single;
      expect(p.containsKey('reasonText'), isFalse);
      final a = (await all('activity')).single;
      expect(a.containsKey('reason'), isFalse);
      expect((await readPromise(r.id)).reasonText, isNull);
    });

    test('the doc reads back as the model (codec round trip)', () async {
      final r = await repo.record(
        cmd(reason: PromiseReason.other, reasonText: 'Shop closed'),
      );
      final p = await readPromise(r.id);
      expect(p.id, r.id);
      expect(p.type, PromiseType.promise);
      expect(p.amount, rs(3500));
      expect(p.promisedOn, d(2023, 11, 16));
      expect(p.reasonCode, PromiseReason.other);
      expect(p.reasonText, 'Shop closed');
      expect(p.recordedOnDate, _today);
      expect(p.recordedAt, isNotNull);
    });

    test('owner on an interest loan (B-7)', () async {
      final c = ifx.interestLoan();
      final t = ifx.day(2026, 12, 21);
      final p = projectAny(
        contract: c,
        installments: const <Installment>[],
        transactions: const <LedgerTransaction>[],
        today: t,
      );
      final cap = promisableAmount(p);
      expect(cap, p.overdueAmount + ifx.r(200));
      final r = await repoAt(
        t,
      ).record(cmd(c: c, p: p, promisedOn: t, amount: cap, actor: _owner));
      final a = (await all('activity')).single;
      expect(a['actorRole'], 'owner');
      expect(a['amountPaise'], cap.paise);
      expect((await readPromise(r.id)).recordedOnDate, t);
    });

    test('boundaries: today, today + 7 and the full amount due pass', () async {
      await repo.record(cmd(promisedOn: _today, amount: rs(30000)));
      await repo.record(cmd(promisedOn: _today.addDays(7), amount: rs(1)));
      expect(await all('promises'), hasLength(2));
      expect(await all('activity'), hasLength(2));
    });

    test('offline: queued, with both docs in the local cache', () async {
      db.offline = true;
      final r = await repo.record(cmd());
      expect(r.outcome, WriteOutcome.queued);
      expect(await all('promises'), hasLength(1));
      expect(await all('activity'), hasLength(1));
    });

    test(
      'a retried batch (same ids) leaves one promise and one entry',
      () async {
        final ids = _ReplayUuid();
        final r1 = await repoAt(_today, uuid: ids).record(cmd());
        ids.reset();
        final r2 = await repoAt(_today, uuid: ids).record(cmd());
        expect(r2.id, r1.id);
        expect(await all('promises'), hasLength(1));
        expect(await all('activity'), hasLength(1));
      },
    );

    group('guards (nothing written)', () {
      Future<void> refuses(
        RecordPromiseCommand c,
        String message, {
        String? field,
      }) async {
        await expectLater(
          repo.record(c),
          throwsA(
            isA<ValidationFailure>()
                .having(
                  (ValidationFailure f) => f.userMessage,
                  'message',
                  message,
                )
                .having(
                  (ValidationFailure f) => f.field,
                  'field',
                  field ?? anything,
                ),
          ),
        );
        await expectNothingWritten();
      }

      test('the loan is not active', () async {
        await refuses(
          cmd(c: makeContract(status: ContractStatus.closed)),
          'This loan is not active. A promise can only be recorded on an '
          'active loan.',
          field: promiseContractField,
        );
      });

      test('a promise is already open', () async {
        final open = Promise(
          id: 'p-open',
          type: PromiseType.promise,
          contractId: 'c1',
          borrowerId: 'b-c1',
          loanNo: 1,
          promisedOn: d(2023, 11, 15),
          amount: rs(100),
          reasonCode: PromiseReason.travelling,
          recordedOnDate: _today,
          activityId: 'a-open',
          recordedBy: 'uid-col',
          recordedByName: 'Suresh',
          clientRecordedAt: DateTime.utc(2023, 11, 14, 5),
        );
        await refuses(
          cmd(open: open),
          'A promise is already open for this loan.',
          field: promiseContractField,
        );
      });

      test('the date is before today', () async {
        await refuses(
          cmd(promisedOn: _today.addDays(-1)),
          'Promise date must be within 7 days.',
          field: LedgerFields.promisedOn,
        );
      });

      test('the date is after today + 7', () async {
        await refuses(
          cmd(promisedOn: _today.addDays(8)),
          'Promise date must be within 7 days.',
          field: LedgerFields.promisedOn,
        );
      });

      test('the amount is zero', () async {
        await refuses(
          cmd(amount: Money.zero),
          'Amount must be more than ₹0.',
          field: LedgerFields.amount,
        );
      });

      test('the amount is negative', () async {
        await refuses(
          cmd(amount: const Money(-100)),
          'Amount must be more than ₹0.',
          field: LedgerFields.amount,
        );
      });

      test('the amount is more than overdue + due today', () async {
        await refuses(
          cmd(amount: rs(30000) + const Money(1)),
          "Amount is more than what's due.",
          field: LedgerFields.amount,
        );
      });

      test('nothing is due', () async {
        final early = project(
          contract,
          const <LedgerTransaction>[],
          d(2023, 10, 30),
        );
        expect(promisableAmount(early), Money.zero);
        await refuses(
          cmd(p: early, amount: rs(1)),
          "Amount is more than what's due.",
        );
      });

      test('reason "other" with blank text', () async {
        await refuses(
          cmd(reason: PromiseReason.other, reasonText: '  '),
          'Add a reason.',
          field: LedgerFields.reasonText,
        );
      });

      test('reason text over 200 characters', () async {
        await refuses(
          cmd(reasonText: 'x' * 201),
          'Keep the reason within 200 characters.',
          field: LedgerFields.reasonText,
        );
      });
    });
  });

  group('withdraw', () {
    Future<Promise> recorded({LedgerActor by = _collector}) async {
      final r = await repo.record(cmd(actor: by));
      return readPromise(r.id);
    }

    WithdrawPromiseCommand wd(
      Promise p, {
      LedgerActor actor = _collector,
      PromiseOutcome outcome = PromiseOutcome.open,
      String? note,
      Contract? c,
    }) => WithdrawPromiseCommand(
      cid: _cid,
      contract: c ?? contract,
      promise: p,
      outcome: outcome,
      actor: actor,
      note: note,
    );

    test('the recorder withdraws: a withdrawal doc and one activity', () async {
      final p = await recorded();
      final before = db.batches;
      final r = await repo.withdraw(wd(p, note: ' Paid at the office '));
      expect(r.outcome, WriteOutcome.synced);
      expect(r.id, matches(_uuidV4));
      expect(db.batches, before + 1);

      final docs = await all('promises');
      expect(docs, hasLength(2));
      final w = docs.singleWhere((Map<String, dynamic> m) => m['_id'] == r.id);
      expect(w['type'], 'withdrawal');
      expect(w['withdrawsId'], p.id);
      expect(w['note'], 'Paid at the office');
      expect(w['contractId'], 'c1');
      expect(w['borrowerId'], 'b-c1');
      expect(w['loanNo'], 1);
      expect(w['recordedOnDate'], '2023-11-14');
      expect(w['recordedBy'], 'uid-col');
      for (final k in <String>[
        'promisedOn',
        'amountPaise',
        'reasonCode',
        'reasonText',
        'deviceId',
      ]) {
        expect(w.containsKey(k), isFalse, reason: k);
      }

      final acts = await all('activity');
      expect(acts, hasLength(2));
      final a = acts.singleWhere(
        (Map<String, dynamic> m) => m['_id'] == w['activityId'],
      );
      expect(a['type'], 'promiseWithdrawn');
      expect(a['categories'], <String>['money']);
      expect(a['contractId'], 'c1');
      expect(a.containsKey('amountPaise'), isFalse);
      expect(a['reason'], 'Paid at the office');
      expect(a['meta'], <String, dynamic>{
        'promiseId': p.id,
        'promisedOn': '2023-11-16',
        'reasonCode': 'notHome',
        'withdrawalId': r.id,
      });

      // The overlay now reads it as withdrawn.
      final withdrawal = await readPromise(r.id);
      final v = promiseViewFor(
        projection,
        <Promise>[p, withdrawal],
        const <LedgerTransaction>[],
        _today,
      );
      expect(v.outcomes[p.id], PromiseOutcome.withdrawn);
      expect(v.open, isNull);
    });

    test("an owner withdraws a collector's promise", () async {
      final p = await recorded();
      final r = await repo.withdraw(wd(p, actor: _owner));
      final w = await readPromise(r.id);
      expect(w.recordedBy, 'uid-owner');
      expect(w.note, isNull);
      final a = (await all(
        'activity',
      )).singleWhere((Map<String, dynamic> m) => m['_id'] == w.activityId);
      expect(a['actorRole'], 'owner');
      expect(a.containsKey('reason'), isFalse);
    });

    test('offline: queued', () async {
      final p = await recorded();
      db.offline = true;
      final r = await repo.withdraw(wd(p));
      expect(r.outcome, WriteOutcome.queued);
      expect(await all('promises'), hasLength(2));
    });

    group('guards (nothing more written)', () {
      Future<void> refuses(WithdrawPromiseCommand c, Matcher failure) async {
        final promises = (await all('promises')).length;
        final acts = (await all('activity')).length;
        await expectLater(repo.withdraw(c), throwsA(failure));
        expect(await all('promises'), hasLength(promises));
        expect(await all('activity'), hasLength(acts));
      }

      for (final o in <PromiseOutcome>[
        PromiseOutcome.kept,
        PromiseOutcome.broken,
        PromiseOutcome.withdrawn,
      ]) {
        test('the promise is ${o.name}', () async {
          final p = await recorded();
          await refuses(
            wd(p, outcome: o),
            isA<ValidationFailure>().having(
              (ValidationFailure f) => f.userMessage,
              'message',
              'Only an open promise can be withdrawn.',
            ),
          );
        });
      }

      test('another collector (not the recorder)', () async {
        final p = await recorded();
        await refuses(
          wd(p, actor: _collector2),
          isA<PermissionDeniedFailure>(),
        );
      });

      test('a note over 200 characters', () async {
        final p = await recorded();
        await refuses(
          wd(p, note: 'n' * 201),
          isA<ValidationFailure>()
              .having((ValidationFailure f) => f.field, 'field', 'note')
              .having(
                (ValidationFailure f) => f.userMessage,
                'message',
                'Keep the note within 200 characters.',
              ),
        );
      });

      test('a promise of another loan', () async {
        final p = await recorded();
        await refuses(wd(p, c: makeContract(id: 'c2')), isA<NotFoundFailure>());
      });

      test('a withdrawal doc passed as the promise', () async {
        final p = await recorded();
        final r = await repo.withdraw(wd(p));
        final w = await readPromise(r.id);
        await refuses(wd(w), isA<NotFoundFailure>());
      });
    });
  });

  group('watchCompanyPromises', () {
    test('only docs recorded on or after since, company scoped', () async {
      final r1 = await repoAt(d(2023, 11, 1)).record(
        cmd(
          promisedOn: d(2023, 11, 2),
          p: project(contract, const <LedgerTransaction>[], d(2023, 11, 1)),
          amount: rs(1),
        ),
      );
      final r2 = await repo.record(cmd());
      await repo.record(
        RecordPromiseCommand(
          cid: 'other',
          contract: contract,
          projection: projection,
          promisedOn: _today,
          amount: rs(1),
          reasonCode: PromiseReason.travelling,
          openPromise: null,
          actor: _owner,
        ),
      );
      final all = await repo.watchCompanyPromises(_cid, d(2023, 11, 1)).first;
      expect(all.map((Promise p) => p.id).toSet(), <String>{r1.id, r2.id});
      final recent = await repo
          .watchCompanyPromises(_cid, d(2023, 11, 2))
          .first;
      expect(recent.map((Promise p) => p.id), <String>[r2.id]);
      expect(recent.single.recordedAt, isNotNull);
      expect(PromiseRepository.listenDays, 400);
    });
  });
}
