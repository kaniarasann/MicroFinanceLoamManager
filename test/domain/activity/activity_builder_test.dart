import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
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
final DateTime now = DateTime.utc(2026, 11, 30, 4, 30);

Borrower _borrower({
  String name = 'Meena S.',
  String phone = '+919845012890',
  String? locality,
  String? notes,
}) => Borrower(
  id: 'b1',
  name: name,
  nameLower: name.toLowerCase(),
  phoneE164: phone,
  locality: locality,
  notes: notes,
  createdBy: 'uid-owner',
  createdAt: now,
  updatedAt: now,
);

Invite _invite() => Invite(
  id: 'ABC234',
  companyId: 'co-1',
  companyName: 'Sri Lakshmi Finance',
  role: Role.collector,
  inviteeName: 'Suresh',
  inviteePhoneE164: '+919845012890',
  createdBy: 'uid-owner',
  createdByName: 'Ravi',
  createdAt: now,
  expiresAt: now.add(const Duration(days: 7)),
);

Member _member(Role role) => Member(
  id: 'uid-col',
  uid: 'uid-col',
  role: role,
  displayName: 'Suresh',
  joinedAt: now,
);

void main() {
  final c = makeContract(loanNo: 24, borrowerName: 'Meena S.');
  final pay = tx(c.id, rs(2500), d(2026, 11, 30), id: 'tx-p');

  group('text helpers', () {
    test('clipText keeps short text and cuts long text with an ellipsis', () {
      expect(clipText('abc', 5), 'abc');
      expect(clipText('abcdef', 5), 'abcd…');
      expect(clipText('x' * 300, 120).runes.length, 120);
    });

    test('clipText counts code points, not UTF-16 units', () {
      final emoji = '😀' * 10; // 20 UTF-16 units, 10 code points
      expect(clipText(emoji, 10), emoji);
      expect(clipText(emoji, 5).runes.length, 5);
    });

    test('labels', () {
      expect(activityLoanNumber(4), 'Loan #04');
      expect(activityContractLabel(24, 'Meena S.'), 'Loan #24 · Meena S.');
      expect(activityContractLabel(1, 'x' * 200).runes.length, 80);
      expect(
        activityMemberLabel('Suresh', Role.collector),
        'Suresh (collector)',
      );
      expect(activityRoleLabel(Role.owner), 'Owner');
      expect(activityRoleLabel(Role.collector), 'Collector');
      expect(activityModeLabel(PaymentMode.upi), 'UPI');
      expect(activityModeLabel(PaymentMode.cash), 'Cash');
      expect(activityModeLabel(PaymentMode.bank), 'Bank');
      expect(activityPhone('+919845012890'), '+91 98450 12890');
      expect(activityPhone('12345'), '12345');
    });
  });

  group('activityChange / borrowerDiff', () {
    test('null and blank are equal; values are trimmed and capped', () {
      expect(activityChange('Notes', null, '  '), isNull);
      expect(activityChange('Notes', 'a', 'a'), isNull);
      expect(
        activityChange('Notes', null, ' new '),
        const ActivityChange(field: 'Notes', after: 'new'),
      );
      expect(
        activityChange('Notes', 'old', null),
        const ActivityChange(field: 'Notes', before: 'old'),
      );
      final long = activityChange('Notes', 'a', 'y' * 500)!;
      expect(long.after!.runes.length, maxActivityChangeValue);
      expect(long.after, endsWith('…'));
    });

    test('no change gives an empty diff', () {
      expect(
        borrowerDiff(_borrower(locality: ''), _borrower(locality: null)),
        isEmpty,
      );
    });

    test('every field: name, formatted phone, locality, notes', () {
      final changes = borrowerDiff(
        _borrower(),
        _borrower(
          name: 'Meena Suresh',
          phone: '+919000000001',
          locality: 'Anna Nagar',
          notes: 'Pays on Fridays',
        ),
      );
      expect(changes, const <ActivityChange>[
        ActivityChange(
          field: 'Name',
          before: 'Meena S.',
          after: 'Meena Suresh',
        ),
        ActivityChange(
          field: 'Phone',
          before: '+91 98450 12890',
          after: '+91 90000 00001',
        ),
        ActivityChange(field: 'Locality', after: 'Anna Nagar'),
        ActivityChange(field: 'Notes', after: 'Pays on Fridays'),
      ]);
    });
  });

  group('primary categories and member gates', () {
    test('every type has a fixed primary category', () {
      for (final t in ActivityType.values) {
        expect(ActivityCategory.values, contains(t.primaryCategory));
      }
      expect(
        ActivityType.loanCancelled.primaryCategory,
        ActivityCategory.loans,
      );
      expect(
        ActivityType.onboardingRepaired.primaryCategory,
        ActivityCategory.money,
      );
      expect(
        ActivityType.installmentRescheduled.primaryCategory,
        ActivityCategory.borrowers,
      );
      expect(
        ActivityType.companySettingsChanged.primaryCategory,
        ActivityCategory.team,
      );
    });

    test('payment, reschedule, attachment-added, location, promises and '
        'combined payment are any-member', () {
      expect(
        <ActivityType>[
          for (final t in ActivityType.values)
            if (t.anyMember) t,
        ],
        <ActivityType>[
          ActivityType.paymentRecorded,
          ActivityType.installmentRescheduled,
          ActivityType.attachmentAdded,
          ActivityType.borrowerLocationSet,
          ActivityType.promiseRecorded,
          ActivityType.promiseWithdrawn,
          ActivityType.combinedPaymentRecorded,
        ],
      );
    });
  });

  group('loan factories', () {
    test('loanCreated', () {
      final e = ActivityBuilder.loanCreated(
        id: 'a1',
        contract: c,
        actor: owner,
        now: now,
      );
      expect(e.id, 'a1');
      expect(e.type, ActivityType.loanCreated);
      expect(e.categories, <ActivityCategory>[ActivityCategory.loans]);
      expect(e.actorUid, 'uid-owner');
      expect(e.actorName, 'Ravi');
      expect(e.actorRole, Role.owner);
      expect(e.deviceId, 'dev-1');
      expect(e.occurredAt, now);
      expect(e.subjectKind, ActivitySubjectKind.contract);
      expect(e.subjectId, c.id);
      expect(e.subjectLabel, 'Loan #24 · Meena S.');
      expect(e.contractId, c.id);
      expect(e.borrowerId, c.borrowerId);
      expect(e.loanNo, 24);
      expect(e.amount, c.netDisbursed);
      expect(e.meta!['sanctionedPaise'], c.sanctioned.paise);
      expect(e.meta!['disbursedOn'], '2023-10-24');
      expect(e.reason, isNull);
      expect(e.changes, isNull);
      expect(
        activitySummary(e),
        'Created Loan #24 · Meena S. · ₹93,000 disbursed',
      );
    });

    test('loanOnboarded carries the payment count and total', () {
      final e = ActivityBuilder.loanOnboarded(
        id: 'a1',
        contract: c,
        paymentCount: 328,
        onboardedTotal: rs(32800),
        actor: owner,
        now: now,
      );
      expect(e.type, ActivityType.loanOnboarded);
      expect(e.meta!['paymentCount'], 328);
      expect(e.meta!['onboardedTotalPaise'], 3280000);
      expect(activitySummary(e), startsWith('Onboarded Loan #24'));
    });

    test('loanRolledOver is loans + money', () {
      final created = makeContract(id: 'c2', loanNo: 25);
      final e = ActivityBuilder.loanRolledOver(
        id: 'a1',
        old: c,
        created: created,
        settled: rs(40000),
        netCash: rs(53000),
        actor: owner,
        now: now,
      );
      expect(e.categories, <ActivityCategory>[
        ActivityCategory.loans,
        ActivityCategory.money,
      ]);
      expect(e.amount, rs(53000));
      expect(e.meta, <String, dynamic>{
        'newContractId': 'c2',
        'newLoanNo': 25,
        'netCashPaise': 5300000,
        'settledPaise': 4000000,
      });
      expect(
        activitySummary(e),
        'Rolled over Loan #24 · Meena S. into Loan #25 · ₹53,000 net cash',
      );
    });

    test('loanCancelled stores the reason and origin', () {
      final e = ActivityBuilder.loanCancelled(
        id: 'a1',
        contract: c,
        reason: '  Wrong borrower  ',
        actor: owner,
        now: now,
      );
      expect(e.reason, 'Wrong borrower');
      expect(e.meta, <String, dynamic>{'origin': 'standard'});
      final onboarded = ActivityBuilder.loanCancelled(
        id: 'a2',
        contract: c.copyWith(origin: ContractOrigin.onboarded),
        reason: 'x' * 300,
        reversedCount: 3,
        actor: owner,
        now: now,
      );
      expect(onboarded.meta, <String, dynamic>{
        'origin': 'onboarded',
        'reversedCount': 3,
      });
      expect(onboarded.reason!.runes.length, maxActivityReason);
      expect(activitySummary(e), 'Cancelled Loan #24 · Meena S.');
    });
  });

  group('money factories', () {
    test('paymentRecorded, plain and closing', () {
      final e = ActivityBuilder.paymentRecorded(
        id: 'a1',
        contract: c,
        payment: pay,
        closes: false,
        actor: collector,
        now: now,
      );
      expect(e.categories, <ActivityCategory>[ActivityCategory.money]);
      expect(e.actorRole, Role.collector);
      expect(e.amount, rs(2500));
      expect(e.mode, PaymentMode.upi);
      expect(e.meta, <String, dynamic>{'txId': 'tx-p', 'paidOn': '2026-11-30'});
      expect(
        activitySummary(e),
        'Recorded ₹2,500 UPI payment on Loan #24 · Meena S.',
      );

      final closing = ActivityBuilder.paymentRecorded(
        id: 'a2',
        contract: c,
        payment: pay,
        closes: true,
        actor: collector,
        now: now,
      );
      expect(closing.categories, <ActivityCategory>[
        ActivityCategory.money,
        ActivityCategory.loans,
      ]);
      expect(closing.meta!['closesLoan'], true);
      expect(activitySummary(closing), endsWith('closed'));
    });

    test('paymentReversed, with and without reopening', () {
      final rev = tx(
        c.id,
        rs(2500),
        d(2026, 11, 30),
        id: 'tx-r',
        type: TxType.reversal,
      );
      final e = ActivityBuilder.paymentReversed(
        id: 'a1',
        contract: c,
        original: pay,
        reversal: rev,
        reason: 'Entered twice',
        reopens: false,
        actor: owner,
        now: now,
      );
      expect(e.type, ActivityType.paymentReversed);
      expect(e.reason, 'Entered twice');
      expect(e.meta, <String, dynamic>{
        'txId': 'tx-r',
        'reversesTxId': 'tx-p',
        'reversedType': 'payment',
        'paidOn': '2026-11-30',
      });
      final reopening = ActivityBuilder.paymentReversed(
        id: 'a2',
        contract: c,
        original: pay,
        reversal: rev,
        reason: 'r',
        reopens: true,
        actor: owner,
        now: now,
      );
      expect(reopening.meta!['reopensLoan'], true);
      expect(activitySummary(e), 'Reversed ₹2,500 UPI on Loan #24 · Meena S.');
    });

    test('waiverRecorded, with and without cash', () {
      final e = ActivityBuilder.waiverRecorded(
        id: 'a1',
        contract: c,
        waiver: rs(500),
        cash: rs(2000),
        mode: PaymentMode.cash,
        reason: 'Hardship',
        actor: owner,
        now: now,
      );
      expect(e.categories, <ActivityCategory>[
        ActivityCategory.money,
        ActivityCategory.loans,
      ]);
      expect(e.amount, rs(500));
      expect(e.mode, PaymentMode.cash);
      expect(e.meta, <String, dynamic>{
        'cashPaise': 200000,
        'closesLoan': true,
      });
      final noCash = ActivityBuilder.waiverRecorded(
        id: 'a2',
        contract: c,
        waiver: rs(500),
        cash: Money.zero,
        mode: PaymentMode.cash,
        reason: 'Hardship',
        actor: owner,
        now: now,
      );
      expect(noCash.mode, isNull);
      expect(activitySummary(e), 'Waived ₹500 and closed Loan #24 · Meena S.');
    });

    test('openingBalanceReversed and onboardingRepaired', () {
      final o = ActivityBuilder.openingBalanceReversed(
        id: 'a1',
        contract: c,
        total: rs(12000),
        count: 12,
        reason: 'Wrong total',
        actor: owner,
        now: now,
      );
      expect(o.amount, rs(12000));
      expect(o.meta, <String, dynamic>{'reversedCount': 12});
      expect(activitySummary(o), contains('₹12,000 opening balance'));

      final r = ActivityBuilder.onboardingRepaired(
        id: 'a2',
        contract: c,
        payment: pay,
        closes: false,
        actor: owner,
        now: now,
      );
      expect(r.categories, <ActivityCategory>[ActivityCategory.money]);
      final rc = ActivityBuilder.onboardingRepaired(
        id: 'a3',
        contract: c,
        payment: pay,
        closes: true,
        actor: owner,
        now: now,
      );
      expect(rc.categories.last, ActivityCategory.loans);
      expect(rc.meta!['closesLoan'], true);
      expect(activitySummary(r), contains('missing ₹2,500 onboarding payment'));
    });
  });

  group('borrower & schedule factories', () {
    test('borrowerAdded / borrowerArchived', () {
      final a = ActivityBuilder.borrowerAdded(
        id: 'a1',
        borrower: _borrower(),
        actor: owner,
        now: now,
      );
      expect(a.subjectKind, ActivitySubjectKind.borrower);
      expect(a.subjectId, 'b1');
      expect(a.borrowerId, 'b1');
      expect(a.subjectLabel, 'Meena S.');
      expect(a.meta, isNull);
      expect(activitySummary(a), 'Added borrower Meena S.');
      final x = ActivityBuilder.borrowerArchived(
        id: 'a2',
        borrower: _borrower(),
        actor: owner,
        now: now,
      );
      expect(x.type, ActivityType.borrowerArchived);
      expect(activitySummary(x), 'Archived borrower Meena S.');
    });

    test('borrowerEdited is null when nothing changed', () {
      expect(
        ActivityBuilder.borrowerEdited(
          id: 'a1',
          before: _borrower(),
          after: _borrower(),
          actor: owner,
          now: now,
        ),
        isNull,
      );
      final e = ActivityBuilder.borrowerEdited(
        id: 'a1',
        before: _borrower(),
        after: _borrower(name: 'Meena K.'),
        actor: owner,
        now: now,
      )!;
      expect(e.subjectLabel, 'Meena K.');
      expect(e.changes, const <ActivityChange>[
        ActivityChange(field: 'Name', before: 'Meena S.', after: 'Meena K.'),
      ]);
      expect(activitySummary(e), 'Edited borrower Meena K.');
    });

    test('installmentRescheduled stores the due-date change and amount', () {
      final src = installment(c, 3, d(2026, 12, 1), rs(1000));
      final e = ActivityBuilder.installmentRescheduled(
        id: 'a1',
        source: src,
        newInstallmentId: 'i-new',
        amount: rs(600),
        newDueDate: d(2026, 12, 9),
        actor: collector,
        now: now,
      );
      expect(e.categories, <ActivityCategory>[ActivityCategory.borrowers]);
      expect(e.subjectKind, ActivitySubjectKind.installment);
      expect(e.subjectId, src.id);
      expect(e.amount, rs(600));
      expect(e.changes, const <ActivityChange>[
        ActivityChange(
          field: 'Due date',
          before: '1 Dec 2026',
          after: '9 Dec 2026',
        ),
      ]);
      expect(e.meta, <String, dynamic>{
        'fromDate': '2026-12-01',
        'toDate': '2026-12-09',
        'seq': 3,
        'toInstallmentId': 'i-new',
      });
      expect(
        activitySummary(e),
        'Rescheduled ₹600 on Loan #24 · Meena S. · 1 Dec 2026 → 9 Dec 2026',
      );
    });
  });

  group('team & company factories', () {
    test('companyCreated', () {
      final e = ActivityBuilder.companyCreated(
        id: 'a1',
        companyId: 'co-1',
        companyName: 'Sri Lakshmi Finance',
        actor: owner,
        now: now,
      );
      expect(e.categories, <ActivityCategory>[ActivityCategory.team]);
      expect(e.subjectKind, ActivitySubjectKind.company);
      expect(activitySummary(e), 'Registered Sri Lakshmi Finance');
    });

    test('companyRenamed: before → after, null when unchanged', () {
      expect(
        ActivityBuilder.companyRenamed(
          id: 'a1',
          companyId: 'co-1',
          before: 'Sri Lakshmi',
          after: ' Sri Lakshmi ',
          actor: owner,
          now: now,
        ),
        isNull,
      );
      final e = ActivityBuilder.companyRenamed(
        id: 'a1',
        companyId: 'co-1',
        before: 'Sri Lakshmi',
        after: 'Sri Lakshmi Finance ',
        actor: owner,
        now: now,
      )!;
      expect(e.type, ActivityType.companySettingsChanged);
      expect(e.subjectLabel, 'Sri Lakshmi Finance');
      expect(e.changes, const <ActivityChange>[
        ActivityChange(
          field: 'Company name',
          before: 'Sri Lakshmi',
          after: 'Sri Lakshmi Finance',
        ),
      ]);
      expect(e.meta, <String, dynamic>{'setting': 'name'});
      expect(
        activitySummary(e),
        'Renamed the company · Sri Lakshmi → Sri Lakshmi Finance',
      );
    });

    test('memberJoined / memberLeft are about the actor', () {
      final j = ActivityBuilder.memberJoined(
        id: 'a1',
        inviteCode: 'ABC234',
        actor: collector,
        now: now,
      );
      expect(j.subjectId, 'uid-col');
      expect(j.subjectLabel, 'Suresh (collector)');
      expect(j.meta, <String, dynamic>{
        'role': 'collector',
        'inviteCode': 'ABC234',
      });
      expect(activitySummary(j), 'Suresh (collector) joined');
      final l = ActivityBuilder.memberLeft(id: 'a2', actor: owner, now: now);
      expect(l.type, ActivityType.memberLeft);
      expect(activitySummary(l), 'Ravi (owner) left the company');
    });

    test('memberRoleChanged stores role before → after', () {
      final e = ActivityBuilder.memberRoleChanged(
        id: 'a1',
        member: _member(Role.collector),
        newRole: Role.owner,
        actor: owner,
        now: now,
      );
      expect(e.subjectLabel, 'Suresh (owner)');
      expect(e.changes, const <ActivityChange>[
        ActivityChange(field: 'Role', before: 'Collector', after: 'Owner'),
      ]);
      expect(
        activitySummary(e),
        'Changed role of Suresh (owner) · Collector → Owner',
      );
    });

    test('memberRemoved', () {
      final e = ActivityBuilder.memberRemoved(
        id: 'a1',
        uid: 'uid-col',
        displayName: 'Suresh',
        role: Role.collector,
        actor: owner,
        now: now,
      );
      expect(e.subjectId, 'uid-col');
      expect(activitySummary(e), 'Removed Suresh (collector)');
    });

    test('inviteSent (and resend) / inviteRevoked', () {
      final s = ActivityBuilder.inviteSent(
        id: 'a1',
        invite: _invite(),
        actor: owner,
        now: now,
      );
      expect(s.subjectKind, ActivitySubjectKind.invite);
      expect(s.subjectId, 'ABC234');
      expect(s.meta, <String, dynamic>{
        'role': 'collector',
        'phone': '+91 98450 12890',
      });
      expect(activitySummary(s), 'Invited Suresh (collector)');
      final r = ActivityBuilder.inviteSent(
        id: 'a2',
        invite: _invite(),
        resend: true,
        actor: owner,
        now: now,
      );
      expect(r.meta!['resend'], true);
      expect(activitySummary(r), 'Resent invite to Suresh (collector)');
      final v = ActivityBuilder.inviteRevoked(
        id: 'a3',
        invite: _invite(),
        actor: owner,
        now: now,
      );
      expect(activitySummary(v), 'Revoked invite for Suresh (collector)');
    });

    test('long actor names are capped at 80', () {
      final longActor = ActivityActor(
        uid: 'u',
        name: 'n' * 100,
        role: Role.owner,
        deviceId: 'd',
      );
      final e = ActivityBuilder.companyCreated(
        id: 'a',
        companyId: 'co',
        companyName: 'Co',
        actor: longActor,
        now: now,
      );
      expect(e.actorName.runes.length, maxActivityLabel);
    });
  });

  test('JSON round-trip keeps every field', () {
    final e = ActivityBuilder.installmentRescheduled(
      id: 'a1',
      source: installment(c, 3, d(2026, 12, 1), rs(1000)),
      newInstallmentId: 'i-new',
      amount: rs(600),
      newDueDate: d(2026, 12, 9),
      actor: collector,
      now: now,
    );
    final json = e.toJson();
    expect(json.containsKey('id'), isFalse);
    expect(json['type'], 'installmentRescheduled');
    expect(json['categories'], <String>['borrowers']);
    expect(json['amountPaise'], 60000);
    expect(json['actorRole'], 'collector');
    expect(json['subjectKind'], 'installment');
    expect(ActivityEvent.fromJson(<String, dynamic>{...json, 'id': 'a1'}), e);
  });
}
