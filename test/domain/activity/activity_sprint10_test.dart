import 'package:flutter_test/flutter_test.dart';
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
const ActivityActor collector = ActivityActor(
  uid: 'uid-col',
  name: 'Suresh',
  role: Role.collector,
  deviceId: 'dev-2',
);
final DateTime now = DateTime.utc(2026, 12, 2, 8, 35);

BorrowerLocation _loc(int accuracyM, {double lat = 12.971599}) =>
    BorrowerLocation(
      lat: lat,
      lng: 77.594566,
      accuracyM: accuracyM,
      capturedAt: now,
      capturedBy: 'uid-col',
      capturedByName: 'Suresh',
    );

Borrower _borrower({BorrowerLocation? location, String notes = ''}) => Borrower(
  id: 'b1',
  name: 'Meena S.',
  nameLower: 'meena s.',
  phoneE164: '+919845012890',
  notes: notes,
  location: location,
  createdBy: 'uid-owner',
  createdAt: now,
  updatedAt: now,
);

Attachment _att(AttachmentParentKind kind, {String fileName = 'Deed.pdf'}) =>
    Attachment(
      id: 'att-9',
      parentKind: kind,
      parentId: kind == AttachmentParentKind.borrower ? 'b1' : 'tx-p',
      contractId: kind == AttachmentParentKind.borrower ? null : 'c1',
      borrowerId: 'b1',
      txId: kind == AttachmentParentKind.transaction ? 'tx-p' : null,
      kind: AttachmentKind.pdf,
      contentType: 'application/pdf',
      fileName: fileName,
      sizeBytes: 100,
      storagePath: 'companies/co/attachments/att-9',
      createdBy: 'uid-col',
      createdByName: 'Suresh',
      clientCreatedAt: now,
      deviceId: 'dev-2',
    );

void main() {
  final c = makeContract(loanNo: 24, borrowerName: 'Meena S.');
  final pay = tx(c.id, rs(2500), d(2026, 12, 2), id: 'tx-p');

  group('types', () {
    test('categories and member gates', () {
      expect(
        ActivityType.attachmentAdded.primaryCategory,
        ActivityCategory.money,
      );
      expect(
        ActivityType.attachmentRemoved.primaryCategory,
        ActivityCategory.money,
      );
      expect(
        ActivityType.borrowerLocationSet.primaryCategory,
        ActivityCategory.borrowers,
      );
      expect(ActivityType.attachmentAdded.anyMember, isTrue);
      expect(ActivityType.borrowerLocationSet.anyMember, isTrue);
      expect(ActivityType.attachmentRemoved.anyMember, isFalse);
    });

    test('stored names', () {
      expect(ActivityType.attachmentAdded.name, 'attachmentAdded');
      expect(ActivityType.attachmentRemoved.name, 'attachmentRemoved');
      expect(ActivityType.borrowerLocationSet.name, 'borrowerLocationSet');
    });

    test('labels and tones', () {
      expect(
        activityTypeLabel(ActivityType.attachmentAdded),
        'Attachment added',
      );
      expect(
        activityTypeLabel(ActivityType.attachmentRemoved),
        'Attachment removed',
      );
      expect(
        activityTypeLabel(ActivityType.borrowerLocationSet),
        'Location saved',
      );
      expect(activityTone(ActivityType.attachmentAdded), ActivityTone.neutral);
      expect(
        activityTone(ActivityType.attachmentRemoved),
        ActivityTone.destructive,
      );
      expect(
        activityTone(ActivityType.borrowerLocationSet),
        ActivityTone.neutral,
      );
    });
  });

  group('borrowerLocationChange', () {
    test('no change', () {
      expect(borrowerLocationChange(null, null), isNull);
      expect(borrowerLocationChange(_loc(12), _loc(12)), isNull);
    });

    test('none → set', () {
      final ch = borrowerLocationChange(null, _loc(12))!;
      expect(ch.field, 'Home location');
      expect(ch.before, 'none');
      expect(ch.after, 'set (±12 m)');
    });

    test('set → updated', () {
      final ch = borrowerLocationChange(_loc(12), _loc(8, lat: 12.9))!;
      expect(ch.before, 'set (±12 m)');
      expect(ch.after, 'updated (±8 m)');
    });

    test('set → removed', () {
      final ch = borrowerLocationChange(_loc(12), null)!;
      expect(ch.before, 'set (±12 m)');
      expect(ch.after, 'removed');
    });

    test('never contains raw coordinates', () {
      for (final ch in <ActivityChange?>[
        borrowerLocationChange(null, _loc(12)),
        borrowerLocationChange(_loc(12), _loc(8, lat: 13.1)),
        borrowerLocationChange(_loc(12), null),
      ]) {
        expect('${ch!.before} ${ch.after}', isNot(contains('12.97')));
        expect('${ch.before} ${ch.after}', isNot(contains('77.59')));
      }
    });
  });

  test('borrowerDiff includes Home location after Notes', () {
    final changes = borrowerDiff(
      _borrower(),
      _borrower(notes: 'Stall', location: _loc(12)),
    );
    expect(changes.map((ActivityChange c) => c.field), <String>[
      'Notes',
      'Home location',
    ]);
    expect(
      borrowerDiff(_borrower(location: _loc(5)), _borrower(location: _loc(5))),
      isEmpty,
    );
  });

  group('borrowerLocationSet', () {
    test('a collector saves a location', () {
      final e = ActivityBuilder.borrowerLocationSet(
        id: 'a1',
        borrower: _borrower(),
        location: _loc(12),
        actor: collector,
        now: now,
      )!;
      expect(e.type, ActivityType.borrowerLocationSet);
      expect(e.categories, <ActivityCategory>[ActivityCategory.borrowers]);
      expect(e.subjectKind, ActivitySubjectKind.borrower);
      expect(e.subjectId, 'b1');
      expect(e.borrowerId, 'b1');
      expect(e.actorRole, Role.collector);
      expect(e.changes, const <ActivityChange>[
        ActivityChange(
          field: 'Home location',
          before: 'none',
          after: 'set (±12 m)',
        ),
      ]);
      expect(activitySummary(e), 'Saved the home location of Meena S.');
    });

    test('update and remove summaries', () {
      final updated = ActivityBuilder.borrowerLocationSet(
        id: 'a2',
        borrower: _borrower(location: _loc(12)),
        location: _loc(8, lat: 12.5),
        actor: owner,
        now: now,
      )!;
      expect(activitySummary(updated), 'Updated the home location of Meena S.');
      final removed = ActivityBuilder.borrowerLocationSet(
        id: 'a3',
        borrower: _borrower(location: _loc(12)),
        location: null,
        actor: owner,
        now: now,
      )!;
      expect(activitySummary(removed), 'Removed the home location of Meena S.');
    });

    test('no change writes nothing', () {
      expect(
        ActivityBuilder.borrowerLocationSet(
          id: 'a4',
          borrower: _borrower(location: _loc(12)),
          location: _loc(12),
          actor: owner,
          now: now,
        ),
        isNull,
      );
    });
  });

  group('attachmentAdded', () {
    test('on a payment: contract subject, money + loans, meta.txId', () {
      final e = ActivityBuilder.attachmentAdded(
        id: 'a1',
        parentKind: AttachmentParentKind.transaction,
        count: 2,
        txId: 'tx-p',
        contract: c,
        actor: collector,
        now: now,
      );
      expect(e.type, ActivityType.attachmentAdded);
      expect(e.categories, <ActivityCategory>[
        ActivityCategory.money,
        ActivityCategory.loans,
      ]);
      expect(e.subjectKind, ActivitySubjectKind.contract);
      expect(e.subjectId, c.id);
      expect(e.contractId, c.id);
      expect(e.loanNo, 24);
      expect(e.meta, <String, dynamic>{
        'count': 2,
        'parentKind': 'transaction',
        'txId': 'tx-p',
      });
      expect(
        activitySummary(e),
        'Added 2 attachments to a payment on Loan #24 · Meena S.',
      );
    });

    test('on a contract: no txId', () {
      final e = ActivityBuilder.attachmentAdded(
        id: 'a1',
        parentKind: AttachmentParentKind.contract,
        count: 1,
        contract: c,
        actor: owner,
        now: now,
      );
      expect(e.meta, <String, dynamic>{'count': 1, 'parentKind': 'contract'});
      expect(activitySummary(e), 'Added 1 attachment to Loan #24 · Meena S.');
    });

    test('on a borrower: borrower subject, money + borrowers', () {
      final e = ActivityBuilder.attachmentAdded(
        id: 'a1',
        parentKind: AttachmentParentKind.borrower,
        count: 3,
        borrower: _borrower(),
        actor: owner,
        now: now,
      );
      expect(e.categories, <ActivityCategory>[
        ActivityCategory.money,
        ActivityCategory.borrowers,
      ]);
      expect(e.subjectKind, ActivitySubjectKind.borrower);
      expect(e.subjectId, 'b1');
      expect(e.borrowerId, 'b1');
      expect(e.contractId, isNull);
      expect(e.meta, <String, dynamic>{'count': 3, 'parentKind': 'borrower'});
      expect(activitySummary(e), 'Added 3 attachments to Meena S.');
    });

    test('a missing subject is a programming error', () {
      expect(
        () => ActivityBuilder.attachmentAdded(
          id: 'a1',
          parentKind: AttachmentParentKind.borrower,
          count: 1,
          contract: c,
          actor: owner,
          now: now,
        ),
        throwsArgumentError,
      );
      expect(
        () => ActivityBuilder.attachmentAdded(
          id: 'a1',
          parentKind: AttachmentParentKind.contract,
          count: 1,
          borrower: _borrower(),
          actor: owner,
          now: now,
        ),
        throwsArgumentError,
      );
    });

    test('summary tolerates a missing count', () {
      final e = ActivityBuilder.attachmentAdded(
        id: 'a1',
        parentKind: AttachmentParentKind.contract,
        count: 1,
        contract: c,
        actor: owner,
        now: now,
      ).copyWith(meta: null);
      expect(activitySummary(e), 'Added 0 attachments to Loan #24 · Meena S.');
    });
  });

  group('attachmentRemoved', () {
    test('payment attachment, with reason', () {
      final e = ActivityBuilder.attachmentRemoved(
        id: 'a1',
        attachment: _att(AttachmentParentKind.transaction),
        contract: c,
        reason: '  Wrong receipt ',
        actor: owner,
        now: now,
      );
      expect(e.type, ActivityType.attachmentRemoved);
      expect(e.categories, <ActivityCategory>[
        ActivityCategory.money,
        ActivityCategory.loans,
      ]);
      expect(e.reason, 'Wrong receipt');
      expect(e.meta, <String, dynamic>{
        'attachmentId': 'att-9',
        'fileName': 'Deed.pdf',
        'parentKind': 'transaction',
        'txId': 'tx-p',
      });
      expect(
        activitySummary(e),
        'Removed attachment Deed.pdf from Loan #24 · Meena S.',
      );
    });

    test('borrower attachment, no reason', () {
      final e = ActivityBuilder.attachmentRemoved(
        id: 'a1',
        attachment: _att(AttachmentParentKind.borrower),
        borrower: _borrower(),
        actor: owner,
        now: now,
      );
      expect(e.categories, <ActivityCategory>[
        ActivityCategory.money,
        ActivityCategory.borrowers,
      ]);
      expect(e.reason, isNull);
      expect(e.meta, <String, dynamic>{
        'attachmentId': 'att-9',
        'fileName': 'Deed.pdf',
        'parentKind': 'borrower',
      });
      expect(activitySummary(e), 'Removed attachment Deed.pdf from Meena S.');
      expect(
        activitySummary(e.copyWith(meta: null)),
        'Removed attachment  from Meena S.',
      );
    });
  });

  group('paymentRecorded / paymentReversed attachment count', () {
    test('meta.attachments only when > 0', () {
      final none = ActivityBuilder.paymentRecorded(
        id: 'a1',
        contract: c,
        payment: pay,
        closes: false,
        actor: collector,
        now: now,
      );
      expect(none.meta!.containsKey('attachments'), isFalse);
      final three = ActivityBuilder.paymentRecorded(
        id: 'a1',
        contract: c,
        payment: pay,
        closes: false,
        actor: collector,
        now: now,
        attachments: 3,
      );
      expect(three.meta!['attachments'], 3);
      expect(three.type, ActivityType.paymentRecorded);
    });

    test('reversal carries its own count', () {
      final rev = tx(
        c.id,
        rs(2500),
        d(2026, 12, 2),
        id: 'tx-r',
        type: TxType.reversal,
        reversesTxId: 'tx-p',
      );
      ActivityEvent build(int n) => ActivityBuilder.paymentReversed(
        id: 'a2',
        contract: c,
        original: pay,
        reversal: rev,
        reason: 'Wrong amount',
        reopens: false,
        actor: owner,
        now: now,
        attachments: n,
      );
      expect(build(0).meta!.containsKey('attachments'), isFalse);
      expect(build(1).meta!['attachments'], 1);
    });
  });
}
