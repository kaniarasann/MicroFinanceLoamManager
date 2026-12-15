// Sprint 9b Task 25 (+ Task 31 write path): borrower, invite, member,
// company and account-exit flows write exactly one activity doc in the
// same batch / transaction as the action; no-op edits write nothing.
import 'dart:math';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/data/borrower_repository.dart';
import 'package:nordic_ledger/features/company/data/members_repository.dart';
import 'package:nordic_ledger/features/onboarding/data/company_repository.dart';
import 'package:nordic_ledger/features/onboarding/data/invite_repository.dart';
import 'package:nordic_ledger/features/settings/application/account_exit.dart';
import 'package:nordic_ledger/features/settings/data/account_repository.dart';

import '../../helpers/activity_recording.dart';
import '../onboarding/onboarding_test_support.dart';

const String _cid = 'cid-a';
const ActivityActor _ravi = ActivityActor(
  uid: 'ravi',
  name: 'Ravi Kumar',
  role: Role.owner,
  deviceId: 'dev-1',
);

final class _FirstCode implements Random {
  @override
  int nextInt(int max) => 0;
  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0;
}

void main() {
  late PathRecordingFirestore db;
  final clock = FixedClock.ist(2026, 11, 30, 10);

  setUp(() async {
    db = PathRecordingFirestore();
    await OnboardingFixtures.company(db, cid: _cid, owners: <String>['ravi']);
    await OnboardingFixtures.membership(
      db,
      uid: 'ravi',
      cid: _cid,
      name: 'Sri Lakshmi Finance',
    );
    await db.doc('companies/$_cid/members/ravi').update(<String, Object?>{
      'displayName': 'Ravi Kumar',
    });
  });

  /// The one activity doc of the batches since [from], which must also
  /// write [commitPoint].
  Future<Map<String, dynamic>> one(int from, String commitPoint) async {
    final sent = db.since(from);
    final with_ = sent.where((PathRecordingBatch b) => b.activity.isNotEmpty);
    expect(with_, hasLength(1));
    expect(with_.single.activity, hasLength(1));
    expect(with_.single.writes(commitPoint), isTrue);
    final id = with_.single.activity.single.split('/').last;
    final cid = with_.single.activity.single.split('/')[1];
    return (await activityDocs(
      db,
      cid,
    )).singleWhere((Map<String, dynamic> m) => m['id'] == id);
  }

  group('borrowers', () {
    BorrowerRepository repo() => BorrowerRepository(
      firestore: db,
      clock: clock,
      commitGrace: const Duration(milliseconds: 50),
    );

    test(
      'add / edit (before → after) / archive: one entry each, 2 ops',
      () async {
        var from = db.batches.length;
        final created = await repo().createBorrower(
          cid: _cid,
          name: 'Meena S.',
          phone: '9845012890',
          actor: _ravi,
        );
        var a = await one(from, 'borrowers/${created.id}');
        expect(db.since(from).single.ops, 2);
        expect(a['type'], 'borrowerAdded');
        expect(a['categories'], <String>['borrowers']);
        expect(a['subjectLabel'], 'Meena S.');
        expect(a['borrowerId'], created.id);

        final before = (await TypedRefs(
          db,
        ).borrower(_cid, created.id).get()).data()!;
        from = db.batches.length;
        await repo().updateBorrower(
          cid: _cid,
          before: before,
          name: 'Meena Suresh',
          phone: '9845012890',
          locality: 'Adyar',
          actor: _ravi,
        );
        a = await one(from, 'borrowers/${created.id}');
        expect(a['type'], 'borrowerEdited');
        expect(a['changes'], <Map<String, dynamic>>[
          <String, dynamic>{
            'field': 'Name',
            'before': 'Meena S.',
            'after': 'Meena Suresh',
          },
          <String, dynamic>{'field': 'Locality', 'after': 'Adyar'},
        ]);

        // Same values again: nothing written at all.
        final now = (await TypedRefs(
          db,
        ).borrower(_cid, created.id).get()).data()!;
        from = db.batches.length;
        final outcome = await repo().updateBorrower(
          cid: _cid,
          before: now,
          name: ' Meena Suresh ',
          phone: '+91 98450 12890',
          locality: 'Adyar',
          notes: '  ',
          actor: _ravi,
        );
        expect(outcome, WriteOutcome.synced);
        expect(db.since(from), isEmpty);

        from = db.batches.length;
        await repo().archiveBorrower(_cid, now, actor: _ravi);
        a = await one(from, 'borrowers/${created.id}');
        expect(a['type'], 'borrowerArchived');
        expect(await activityDocs(db, _cid), hasLength(3));
      },
    );

    test('a long field is capped at 120 characters in changes', () async {
      final created = await repo().createBorrower(
        cid: _cid,
        name: 'Meena',
        phone: '9845012890',
        actor: _ravi,
      );
      final before = (await TypedRefs(
        db,
      ).borrower(_cid, created.id).get()).data()!;
      final from = db.batches.length;
      await repo().updateBorrower(
        cid: _cid,
        before: before,
        name: 'Meena',
        phone: '9845012890',
        notes: 'n' * 500,
        actor: _ravi,
      );
      final a = await one(from, 'borrowers/${created.id}');
      final change = (a['changes'] as List<dynamic>).single as Map;
      expect((change['after'] as String).runes.length, 120);
      // The borrower keeps the full note.
      expect(
        (await TypedRefs(db).borrower(_cid, created.id).get()).data()!.notes,
        'n' * 500,
      );
    });
  });

  group('invites', () {
    InviteRepository repo() =>
        InviteRepository(firestore: db, clock: clock, random: _FirstCode());

    test('create: invite + inviteSent in one batch', () async {
      final from = db.batches.length;
      final invite = await repo().createInvite(
        cid: _cid,
        uid: 'ravi',
        inviteeName: 'Suresh',
        inviteePhoneE164: '9845012891',
        role: Role.collector,
        deviceId: 'dev-1',
      );
      final a = await one(from, 'invites/${invite.id}');
      expect(a['type'], 'inviteSent');
      expect(a['actorName'], 'Ravi Kumar');
      expect(a['subjectKind'], 'invite');
      expect(a['subjectLabel'], 'Suresh (collector)');
      expect(a['deviceId'], 'dev-1');
      expect((a['meta'] as Map)['resend'], isNull);
    });

    test('revoke: one inviteRevoked; resend of an expired invite: ONE '
        'inviteSent{resend} and no revoke entry', () async {
      await OnboardingFixtures.invite(
        db,
        code: 'K7Q2MD',
        companyId: _cid,
        expiresAt: clock.nowIst().toUtc().add(const Duration(days: 3)),
      );
      final pending = (await TypedRefs(db).invite('K7Q2MD').get()).data()!;
      var from = db.batches.length;
      await repo().revokeInvite(pending, actor: _ravi);
      var a = await one(from, 'invites/K7Q2MD');
      expect(a['type'], 'inviteRevoked');
      expect(a['subjectLabel'], 'Meena (collector)');

      await OnboardingFixtures.invite(
        db,
        code: 'P3RX9M',
        companyId: _cid,
        expiresAt: clock.nowIst().toUtc().subtract(const Duration(days: 1)),
      );
      final expired = (await TypedRefs(db).invite('P3RX9M').get()).data()!;
      from = db.batches.length;
      final fresh = await repo().resendInvite(expired, uid: 'ravi');
      expect(db.since(from), hasLength(2)); // create batch + revoke batch
      a = await one(from, 'invites/${fresh.id}');
      expect(a['type'], 'inviteSent');
      expect((a['meta'] as Map)['resend'], true);
      expect(
        (await TypedRefs(db).invite('P3RX9M').get()).data()!.status,
        InviteStatus.revoked,
      );
    });

    test(
      'accept: one memberJoined by the invitee inside the transaction',
      () async {
        await OnboardingFixtures.invite(
          db,
          code: 'K7Q2MD',
          companyId: _cid,
          expiresAt: clock.nowIst().toUtc().add(const Duration(days: 3)),
        );
        await repo().accept('K7Q2MD', uid: 'meena', deviceId: 'dev-9');
        final all = await activityDocs(db, _cid);
        expect(all, hasLength(1));
        final a = all.single;
        expect(a['type'], 'memberJoined');
        expect(a['actorUid'], 'meena');
        expect(a['actorRole'], 'collector');
        expect(a['actorName'], 'Meena');
        expect(a['subjectId'], 'meena');
        expect(a['deviceId'], 'dev-9');
        expect(a['meta'], <String, dynamic>{
          'role': 'collector',
          'inviteCode': 'K7Q2MD',
        });
      },
    );
  });

  group('members', () {
    setUp(() async {
      await OnboardingFixtures.membership(
        db,
        uid: 'meena',
        cid: _cid,
        name: 'Sri Lakshmi Finance',
        role: 'collector',
      );
    });
    MembersRepository repo() => MembersRepository(
      firestore: db,
      clock: clock,
      commitGrace: const Duration(milliseconds: 50),
    );

    test(
      'role change: one memberRoleChanged with role before → after',
      () async {
        final from = db.batches.length;
        await repo().changeRole(_cid, 'meena', Role.owner, actor: _ravi);
        final a = await one(from, 'members/meena');
        expect(db.since(from).single.ops, 4);
        expect(a['type'], 'memberRoleChanged');
        expect(a['changes'], <Map<String, dynamic>>[
          <String, dynamic>{
            'field': 'Role',
            'before': 'Collector',
            'after': 'Owner',
          },
        ]);
        // No change → no write.
        final again = db.batches.length;
        await repo().changeRole(_cid, 'meena', Role.owner, actor: _ravi);
        expect(db.since(again), isEmpty);
      },
    );

    test('remove: one memberRemoved', () async {
      final from = db.batches.length;
      await repo().removeMember(_cid, 'meena', actor: _ravi);
      final a = await one(from, 'members/meena');
      expect(a['type'], 'memberRemoved');
      expect(a['subjectLabel'], 'meena (collector)');
    });

    test('the last-owner guard writes nothing', () async {
      final from = db.batches.length;
      await expectLater(
        repo().removeMember(_cid, 'ravi', actor: _ravi),
        throwsA(isA<ValidationFailure>()),
      );
      expect(db.since(from), isEmpty);
    });
  });

  group('company', () {
    CompanyRepository repo() => CompanyRepository(
      firestore: db,
      clock: clock,
      commitGrace: const Duration(milliseconds: 50),
    );

    test('register: companyCreated is the feed\'s first entry, in the '
        'register batch', () async {
      final from = db.batches.length;
      final cid = await repo().registerCompany(
        uid: 'neha',
        name: ' Neha Finance ',
        ownerDisplayName: 'Neha',
        deviceId: 'dev-3',
      );
      final a = await one(from, 'companies/$cid/members/neha');
      expect(db.since(from).single.ops, 5);
      expect(a['type'], 'companyCreated');
      expect(a['actorUid'], 'neha');
      expect(a['actorRole'], 'owner');
      expect(a['subjectKind'], 'company');
      expect(a['subjectLabel'], 'Neha Finance');
    });

    test('rename (Task 31): company + own membership + one '
        'companySettingsChanged, before → after', () async {
      final from = db.batches.length;
      final changed = await repo().renameCompany(
        cid: _cid,
        before: 'Sri Lakshmi Finance',
        name: '  Sri Lakshmi Capital ',
        actor: _ravi,
      );
      expect(changed, isTrue);
      final a = await one(from, 'companies/$_cid');
      expect(db.since(from).single.ops, 3);
      expect(a['type'], 'companySettingsChanged');
      expect(a['categories'], <String>['team']);
      expect(a['changes'], <Map<String, dynamic>>[
        <String, dynamic>{
          'field': 'Company name',
          'before': 'Sri Lakshmi Finance',
          'after': 'Sri Lakshmi Capital',
        },
      ]);
      final company = (await db.doc('companies/$_cid').get()).data()!;
      expect(company['name'], 'Sri Lakshmi Capital');
      expect(company['nameLower'], 'sri lakshmi capital');
      expect(
        (await db.doc('users/ravi/memberships/$_cid').get())['companyName'],
        'Sri Lakshmi Capital',
      );
    });

    test('rename to the same name writes nothing; a bad name throws', () async {
      final from = db.batches.length;
      expect(
        await repo().renameCompany(
          cid: _cid,
          before: 'Sri Lakshmi Finance',
          name: ' Sri Lakshmi Finance ',
          actor: _ravi,
        ),
        isFalse,
      );
      await expectLater(
        repo().renameCompany(
          cid: _cid,
          before: 'Sri Lakshmi Finance',
          name: 'A',
          actor: _ravi,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(db.since(from), isEmpty);
    });
  });

  group('account exit', () {
    test('one memberLeft per company left; none for close or stale', () async {
      for (final cid in <String>['co-leave', 'co-co-owner', 'co-close']) {
        await OnboardingFixtures.company(
          db,
          cid: cid,
          owners: cid == 'co-co-owner'
              ? <String>['me', 'asha']
              : cid == 'co-close'
              ? <String>['me']
              : <String>['asha'],
        );
      }
      final plan = AccountExitPlan('me', const <CompanyExitFacts>[
        CompanyExitFacts(
          companyId: 'co-leave',
          companyName: 'Leave Co',
          readable: true,
          ownerUids: <String>['asha'],
        ),
        CompanyExitFacts(
          companyId: 'co-co-owner',
          companyName: 'Co-owner Co',
          readable: true,
          ownerUids: <String>['me', 'asha'],
        ),
        CompanyExitFacts(
          companyId: 'co-close',
          companyName: 'Close Co',
          readable: true,
          ownerUids: <String>['me'],
        ),
        CompanyExitFacts(companyId: 'co-stale', companyName: 'Stale Co'),
      ]);
      final from = db.batches.length;
      await AccountRepository(
        firestore: db,
        clock: clock,
      ).commitExit('me', plan, actorName: 'Me', deviceId: 'dev-4');
      expect(db.since(from), hasLength(1));
      final batch = db.since(from).single;
      expect(batch.activity, hasLength(2));
      final leave = (await activityDocs(db, 'co-leave')).single;
      expect(leave['type'], 'memberLeft');
      expect(leave['actorRole'], 'collector');
      expect(leave['actorName'], 'Me');
      final coOwner = (await activityDocs(db, 'co-co-owner')).single;
      expect(coOwner['actorRole'], 'owner');
      expect(await activityDocs(db, 'co-close'), isEmpty);
      expect(await activityDocs(db, 'co-stale'), isEmpty);
    });
  });

  test('fake store sanity: activityDocs reads an empty company', () async {
    expect(await activityDocs(FakeFirebaseFirestore(), 'x'), isEmpty);
  });
}
