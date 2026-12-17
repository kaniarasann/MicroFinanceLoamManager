// Extra phone numbers (2026-12-15, Sprint 2 Task 3): BorrowerRepository
// writes `otherPhones` (normalised, validated), logs one activity entry per
// action with an "Other numbers" change, and clears with FieldValue.delete.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/data/borrower_repository.dart';

import '../../helpers/activity_recording.dart';
import 'borrower_test_support.dart';

const List<BorrowerPhone> _two = <BorrowerPhone>[
  BorrowerPhone(e164: '090000 00001', label: ' Shop '),
  BorrowerPhone(e164: '+91 80000 00002', label: ''),
];

void main() {
  late PathRecordingFirestore db;
  late BorrowerRepository repo;

  setUp(() {
    db = PathRecordingFirestore();
    repo = BorrowerRepository(
      firestore: db,
      clock: FixedClock.ist(2026, 12, 16, 10),
      commitGrace: const Duration(milliseconds: 50),
    );
  });

  Future<Map<String, dynamic>> raw(String id) async =>
      (await db.doc('companies/$kCid/borrowers/$id').get()).data()!;

  Future<Borrower> read(String id) async =>
      (await TypedRefs(db).borrower(kCid, id).get()).data()!;

  /// The single activity doc of the batches since [from]; its batch also
  /// writes the borrower.
  Future<Map<String, dynamic>> one(int from, String borrowerId) async {
    final sent = db.since(from);
    final withActivity = <PathRecordingBatch>[
      for (final b in sent)
        if (b.activity.isNotEmpty) b,
    ];
    expect(withActivity, hasLength(1));
    final b = withActivity.single;
    expect(b.activity, hasLength(1));
    expect(b.writes('borrowers/$borrowerId'), isTrue);
    expect(b.ops, 2);
    final id = b.activity.single.split('/').last;
    return (await activityDocs(
      db,
      kCid,
    )).singleWhere((Map<String, dynamic> m) => m['id'] == id);
  }

  List<Map<dynamic, dynamic>> changes(
    Map<String, dynamic> a,
  ) => <Map<dynamic, dynamic>>[
    for (final c in a['changes'] as List<dynamic>) c as Map<dynamic, dynamic>,
  ];

  Future<String> create({List<BorrowerPhone>? otherPhones}) async {
    final from = db.batches.length;
    final created = await repo.createBorrower(
      cid: kCid,
      name: 'Meena S.',
      phone: '9845012890',
      otherPhones: otherPhones,
      actor: kOwnerActor,
    );
    final a = await one(from, created.id);
    expect(a['type'], 'borrowerAdded');
    return created.id;
  }

  test('create with 2 numbers writes the normalised list of maps', () async {
    final id = await create(otherPhones: _two);
    final m = await raw(id);
    expect(m['otherPhones'], <Map<String, dynamic>>[
      <String, dynamic>{'e164': '+919000000001', 'label': 'Shop'},
      <String, dynamic>{'e164': '+918000000002'},
    ]);
    expect(m['schemaVersion'], 1);
    expect((await read(id)).otherPhones, const <BorrowerPhone>[
      BorrowerPhone(e164: '+919000000001', label: 'Shop'),
      BorrowerPhone(e164: '+918000000002'),
    ]);
  });

  test('create with none or an empty list omits the field', () async {
    final a = await create();
    final b = await create(otherPhones: const <BorrowerPhone>[]);
    expect((await raw(a)).containsKey('otherPhones'), isFalse);
    expect((await raw(b)).containsKey('otherPhones'), isFalse);
  });

  test('create rejects invalid numbers with nothing written', () async {
    final from = db.batches.length;
    for (final bad in <List<BorrowerPhone>>[
      const <BorrowerPhone>[BorrowerPhone(e164: '12345')],
      const <BorrowerPhone>[BorrowerPhone(e164: '98450 12890')],
      const <BorrowerPhone>[
        BorrowerPhone(e164: '9000000001'),
        BorrowerPhone(e164: '+919000000001'),
      ],
      <BorrowerPhone>[BorrowerPhone(e164: '9000000001', label: 'x' * 31)],
      const <BorrowerPhone>[
        BorrowerPhone(e164: '9000000001'),
        BorrowerPhone(e164: '9000000002'),
        BorrowerPhone(e164: '9000000003'),
        BorrowerPhone(e164: '9000000004'),
      ],
    ]) {
      await expectLater(
        repo.createBorrower(
          cid: kCid,
          name: 'Meena S.',
          phone: '9845012890',
          otherPhones: bad,
          actor: kOwnerActor,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    }
    expect(db.since(from), isEmpty);
    expect(
      (await db.collection('companies/$kCid/borrowers').get()).docs,
      isEmpty,
    );
  });

  test('the failure names the row field', () async {
    await expectLater(
      repo.createBorrower(
        cid: kCid,
        name: 'Meena S.',
        phone: '9845012890',
        otherPhones: const <BorrowerPhone>[
          BorrowerPhone(e164: '9000000001'),
          BorrowerPhone(e164: '9845012890'),
        ],
        actor: kOwnerActor,
      ),
      throwsA(
        isA<ValidationFailure>()
            .having((ValidationFailure f) => f.field, 'field', 'otherPhone.1')
            .having(
              (ValidationFailure f) => f.message,
              'message',
              'Same as the main number',
            ),
      ),
    );
  });

  group('edit', () {
    Future<Map<String, dynamic>> edit(
      String id, {
      List<BorrowerPhone>? otherPhones,
      String phone = '9845012890',
      String? notes,
    }) async {
      final from = db.batches.length;
      await repo.updateBorrower(
        cid: kCid,
        before: await read(id),
        name: 'Meena S.',
        phone: phone,
        notes: notes,
        otherPhones: otherPhones,
        actor: kOwnerActor,
      );
      return one(from, id);
    }

    test('adding numbers logs one "Other numbers" change', () async {
      final id = await create();
      final a = await edit(id, otherPhones: _two);
      expect(a['type'], 'borrowerEdited');
      expect(changes(a), <Map<String, dynamic>>[
        <String, dynamic>{
          'field': 'Other numbers',
          'before': 'None',
          'after': '+91 90000 00001 (Shop), +91 80000 00002',
        },
      ]);
      expect((await raw(id))['otherPhones'], hasLength(2));
    });

    test('removing one number writes the shorter list', () async {
      final id = await create(otherPhones: _two);
      final a = await edit(
        id,
        otherPhones: const <BorrowerPhone>[
          BorrowerPhone(e164: '+918000000002'),
        ],
      );
      expect(changes(a).single['after'], '+91 80000 00002');
      expect(
        changes(a).single['before'],
        '+91 90000 00001 (Shop), +91 80000 00002',
      );
      expect((await raw(id))['otherPhones'], <Map<String, dynamic>>[
        <String, dynamic>{'e164': '+918000000002'},
      ]);
    });

    test('clearing all numbers deletes the field', () async {
      final id = await create(otherPhones: _two);
      final a = await edit(id, otherPhones: const <BorrowerPhone>[]);
      expect(changes(a).single, <String, dynamic>{
        'field': 'Other numbers',
        'before': '+91 90000 00001 (Shop), +91 80000 00002',
        'after': 'None',
      });
      expect((await raw(id)).containsKey('otherPhones'), isFalse);
      expect((await read(id)).otherPhones, isNull);
      expect(
        BorrowerRepository.otherPhonesValue(const <BorrowerPhone>[]),
        FieldValue.delete(),
      );
      expect(BorrowerRepository.otherPhonesValue(null), FieldValue.delete());
    });

    test(
      'an unchanged list (or null) writes no "Other numbers" change',
      () async {
        final id = await create(otherPhones: _two);
        // Same numbers, typed differently: no change at all, nothing written.
        final from = db.batches.length;
        await repo.updateBorrower(
          cid: kCid,
          before: await read(id),
          name: 'Meena S.',
          phone: '9845012890',
          otherPhones: const <BorrowerPhone>[
            BorrowerPhone(e164: '9000000001', label: 'Shop'),
            BorrowerPhone(e164: '8000000002'),
          ],
          actor: kOwnerActor,
        );
        expect(db.since(from), isEmpty);
        // Another field changes, the list is kept (null): one change only.
        final a = await edit(id, notes: 'Pays on Fridays');
        expect(
          changes(a).map((Map<dynamic, dynamic> c) => c['field']),
          <String>['Notes'],
        );
        expect((await raw(id))['otherPhones'], hasLength(2));
      },
    );

    test('edit validation throws with nothing written', () async {
      final id = await create(otherPhones: _two);
      final from = db.batches.length;
      await expectLater(
        repo.updateBorrower(
          cid: kCid,
          before: await read(id),
          name: 'Meena S.',
          phone: '9845012890',
          otherPhones: const <BorrowerPhone>[
            BorrowerPhone(e164: '9000000001'),
            BorrowerPhone(e164: '9000000001'),
          ],
          actor: kOwnerActor,
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (ValidationFailure f) => f.field,
            'field',
            'otherPhone.1',
          ),
        ),
      );
      // A new main number equal to a kept extra number is rejected too.
      await expectLater(
        repo.updateBorrower(
          cid: kCid,
          before: await read(id),
          name: 'Meena S.',
          phone: '9000000001',
          actor: kOwnerActor,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(db.since(from), isEmpty);
    });
  });

  test('the location-only update does not touch otherPhones', () async {
    final id = await create(otherPhones: _two);
    final before = await read(id);
    final from = db.batches.length;
    await repo.setBorrowerLocation(
      cid: kCid,
      borrower: before,
      location: BorrowerLocation(
        lat: 13.08,
        lng: 80.27,
        accuracyM: 12,
        capturedAt: DateTime.utc(2026, 12, 16, 4),
        capturedBy: kOwnerUid,
        capturedByName: 'Ravi',
      ),
      actor: kOwnerActor,
    );
    final a = await one(from, id);
    expect(a['type'], 'borrowerLocationSet');
    expect((await raw(id))['otherPhones'], hasLength(2));
  });
}
