import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/firebase/activity_writer.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
import 'package:nordic_ledger/domain/activity/activity_feed.dart';
import 'package:nordic_ledger/domain/models/models.dart';

const ActivityActor owner = ActivityActor(
  uid: 'uid-owner',
  name: 'Ravi',
  role: Role.owner,
  deviceId: 'dev-1',
);
final DateTime now = DateTime.utc(2026, 12, 17, 5, 30);
const CivilDate start = CivilDate(2026, 4, 1);

const List<ActivityType> vaultTypes = <ActivityType>[
  ActivityType.vaultSetUp,
  ActivityType.vaultStartChanged,
  ActivityType.vaultAccountAdded,
  ActivityType.vaultAccountEdited,
  ActivityType.vaultAccountArchived,
  ActivityType.vaultDefaultBankChanged,
  ActivityType.vaultEntryRecorded,
  ActivityType.vaultTransferRecorded,
  ActivityType.vaultEntryReversed,
  ActivityType.lenderAdded,
  ActivityType.lenderEdited,
  ActivityType.vaultCategoryAdded,
];

VaultAccount account(String id, String name, {String? last4}) => VaultAccount(
  id: id,
  kind: id == 'cash' ? VaultAccountKind.cash : VaultAccountKind.bank,
  name: name,
  nameLower: name.toLowerCase(),
  last4: last4,
  activityId: 'a',
  recordedBy: 'uid-owner',
  recordedByName: 'Ravi',
  clientRecordedAt: now,
  deviceId: 'dev-1',
);

VaultEntry entry(
  String id,
  VaultEntryType type,
  int rupees, {
  String accountId = 'cash',
  String? toAccountId,
  String? lenderId,
  String? categoryId,
  String? reversesEntryId,
  String? reason,
  CivilDate on = const CivilDate(2026, 6, 16),
}) => VaultEntry(
  id: id,
  type: type,
  amount: Money.fromRupees(rupees),
  on: on,
  accountId: accountId,
  toAccountId: toAccountId,
  lenderId: lenderId,
  categoryId: categoryId,
  reversesEntryId: reversesEntryId,
  reason: reason,
  activityId: 'a',
  recordedBy: 'uid-owner',
  recordedByName: 'Ravi',
  clientRecordedAt: now,
  deviceId: 'dev-1',
);

VaultLender lender({
  String name = 'Ramesh Capital',
  String? phone,
  List<LenderRate> rates = const <LenderRate>[
    LenderRate(from: start, rateBps: 150),
  ],
  int openingPrincipal = 0,
}) => VaultLender(
  id: 'len-1',
  name: name,
  nameLower: name.toLowerCase(),
  phoneE164: phone,
  interestType: LenderInterestType.monthlyOnOutstanding,
  dueDay: 1,
  rates: rates,
  openingPrincipal: Money.fromRupees(openingPrincipal),
  activityId: 'a',
  recordedBy: 'uid-owner',
  recordedByName: 'Ravi',
  clientRecordedAt: now,
  deviceId: 'dev-1',
);

final VaultAccount cash = account('cash', 'Cash');
final VaultAccount hdfc = account('hdfc', 'HDFC Current', last4: '4521');
final VaultAccount icici = account('icici', 'ICICI');

void main() {
  test('every Vault type is money, owner only, with a label and an icon '
      'pairing in the feed', () {
    for (final t in vaultTypes) {
      expect(t.primaryCategory, ActivityCategory.money);
      expect(t.anyMember, isFalse);
      expect(activityTypeLabel(t), isNotEmpty);
    }
    expect(
      activityTone(ActivityType.vaultEntryReversed),
      ActivityTone.destructive,
    );
    expect(activityTone(ActivityType.vaultEntryRecorded), ActivityTone.neutral);
    expect(ActivitySubjectKind.vault.name, 'vault');
    expect(ActivitySubjectKind.lender.name, 'lender');
  });

  test('labels and entry type names', () {
    expect(vaultAccountLabel(hdfc), 'HDFC Current ··4521');
    expect(vaultAccountLabel(cash), 'Cash');
    expect(
      <String>[for (final t in VaultEntryType.values) vaultEntryTypeLabel(t)],
      <String>[
        'Opening capital',
        'Capital added',
        'Lender money received',
        'Lender principal repaid',
        'Lender interest paid',
        'Owner withdrawal',
        'Expense',
        'Transfer',
        'Reversal',
      ],
    );
  });

  test('vaultSetUp / vaultStartChanged', () {
    final s = ActivityBuilder.vaultSetUp(
      id: 'a1',
      startOn: start,
      openingTotal: const Money.fromRupees(2500000),
      bankCount: 1,
      defaultBankAccountId: 'hdfc',
      actor: owner,
      now: now,
    );
    expect(s.type, ActivityType.vaultSetUp);
    expect(s.subjectKind, ActivitySubjectKind.vault);
    expect(s.subjectId, 'main');
    expect(s.subjectLabel, 'Vault');
    expect(activitySummary(s), 'Set up the Vault · ₹25,00,000 opening capital');
    final noBank = ActivityBuilder.vaultSetUp(
      id: 'a1',
      startOn: start,
      openingTotal: const Money.fromRupees(1),
      bankCount: 0,
      defaultBankAccountId: null,
      actor: owner,
      now: now,
    );
    expect(noBank.meta, <String, dynamic>{'startOn': '2026-04-01', 'banks': 0});

    final c = ActivityBuilder.vaultStartChanged(
      id: 'a2',
      before: start,
      after: const CivilDate(2026, 9, 15),
      actor: owner,
      now: now,
    );
    expect(
      activitySummary(c),
      'Moved the Vault start · 1 Apr 2026 → 15 Sep 2026',
    );
    expect(c.meta!['startOn'], '2026-09-15');
  });

  test('account entries', () {
    final added = ActivityBuilder.vaultAccountAdded(
      id: 'a',
      account: hdfc,
      actor: owner,
      now: now,
    );
    expect(added.meta, <String, dynamic>{'kind': 'bank'});
    expect(activitySummary(added), 'Added account HDFC Current ··4521');

    expect(
      ActivityBuilder.vaultAccountEdited(
        id: 'a',
        before: hdfc,
        after: hdfc,
        actor: owner,
        now: now,
      ),
      isNull,
    );
    final edited = ActivityBuilder.vaultAccountEdited(
      id: 'a',
      before: hdfc,
      after: hdfc.copyWith(last4: '9999'),
      actor: owner,
      now: now,
    )!;
    expect(edited.changes!.single.field, 'Last 4 digits');
    expect(activitySummary(edited), 'Edited account HDFC Current ··9999');

    final archived = ActivityBuilder.vaultAccountArchived(
      id: 'a',
      account: hdfc,
      wasDefault: true,
      actor: owner,
      now: now,
    );
    expect(archived.changes!.single.after, 'None');
    expect(archived.meta, <String, dynamic>{'wasDefault': true});
    expect(activitySummary(archived), 'Archived account HDFC Current ··4521');
    final plain = ActivityBuilder.vaultAccountArchived(
      id: 'a',
      account: icici,
      wasDefault: false,
      actor: owner,
      now: now,
    );
    expect(plain.changes, isNull);
    expect(plain.meta, isNull);

    final def = ActivityBuilder.vaultDefaultBankChanged(
      id: 'a',
      before: null,
      after: icici,
      actor: owner,
      now: now,
    );
    expect(def.changes!.single.before, 'None');
    expect(def.meta, <String, dynamic>{'defaultBankAccountId': 'icici'});
    expect(activitySummary(def), 'Made ICICI the default bank');
  });

  test('entries, transfer, reversal, opening correction', () {
    final fuel = entry('e1', VaultEntryType.expense, 3000, categoryId: 'fuel');
    final rec = ActivityBuilder.vaultEntryRecorded(
      id: 'a',
      entry: fuel,
      account: cash,
      categoryName: 'Fuel',
      actor: owner,
      now: now,
    );
    expect(activitySummary(rec), 'Expense · ₹3,000 · Cash');

    final xfer = entry(
      'e2',
      VaultEntryType.transfer,
      200000,
      toAccountId: 'hdfc',
    );
    final t = ActivityBuilder.vaultTransferRecorded(
      id: 'a',
      entry: xfer,
      from: cash,
      to: hdfc,
      actor: owner,
      now: now,
    );
    expect(
      activitySummary(t),
      'Transferred ₹2,00,000 · Cash → HDFC Current ··4521',
    );

    final rev = entry(
      'rev-e2',
      VaultEntryType.reversal,
      200000,
      toAccountId: 'hdfc',
      reversesEntryId: 'e2',
      reason: 'Twice',
    );
    final r = ActivityBuilder.vaultEntryReversed(
      id: 'a',
      original: xfer,
      reversal: rev,
      account: cash,
      toAccount: hdfc,
      actor: owner,
      now: now,
    );
    expect(r.reason, 'Twice');
    expect(r.meta!['toAccountId'], 'hdfc');
    expect(
      activitySummary(r),
      'Reversed transfer · ₹2,00,000 · Cash → HDFC Current ··4521',
    );

    final lent = entry(
      'e3',
      VaultEntryType.lenderInterestPaid,
      15000,
      lenderId: 'len-1',
    );
    final lr = ActivityBuilder.vaultEntryReversed(
      id: 'a',
      original: lent,
      reversal: entry(
        'rev-e3',
        VaultEntryType.reversal,
        15000,
        reversesEntryId: 'e3',
        reason: 'x',
      ),
      account: cash,
      lender: lender(),
      actor: owner,
      now: now,
    );
    expect(lr.subjectKind, ActivitySubjectKind.lender);
    expect(lr.subjectLabel, 'Ramesh Capital');

    final open = entry('o1', VaultEntryType.openingCapital, 500000, on: start);
    final fix = ActivityBuilder.vaultOpeningCorrected(
      id: 'a',
      original: open,
      reversal: entry(
        'rev-o1',
        VaultEntryType.reversal,
        500000,
        reversesEntryId: 'o1',
        reason: 'Counted wrong',
        on: start,
      ),
      replacement: entry(
        'o2',
        VaultEntryType.openingCapital,
        450000,
        on: start,
      ),
      account: cash,
      actor: owner,
      now: now,
    );
    expect(fix.type, ActivityType.vaultEntryRecorded);
    expect(
      activitySummary(fix),
      'Corrected opening capital of Cash · ₹5,00,000 → ₹4,50,000',
    );

    final unknown = rec.copyWith(meta: <String, dynamic>{'entryType': '??'});
    expect(activitySummary(unknown), 'Vault entry · ₹3,000 · Cash');
  });

  test('lenders and categories', () {
    final add = ActivityBuilder.lenderAdded(
      id: 'a',
      lender: lender(openingPrincipal: 300000),
      actor: owner,
      now: now,
    );
    expect(add.subjectKind, ActivitySubjectKind.lender);
    expect(add.amount, const Money.fromRupees(300000));
    expect(add.meta, <String, dynamic>{
      'interestType': 'monthlyOnOutstanding',
      'dueDay': 1,
      'rateBps': 150,
    });
    expect(activitySummary(add), 'Added lender Ramesh Capital');
    expect(
      ActivityBuilder.lenderAdded(
        id: 'a',
        lender: lender(),
        actor: owner,
        now: now,
      ).amount,
      isNull,
    );

    expect(
      ActivityBuilder.lenderEdited(
        id: 'a',
        before: lender(),
        after: lender(),
        actor: owner,
        now: now,
      ),
      isNull,
    );
    final edit = ActivityBuilder.lenderEdited(
      id: 'a',
      before: lender(),
      after: lender(
        name: 'Ramesh Cap',
        phone: '+919845012890',
        rates: const <LenderRate>[
          LenderRate(from: start, rateBps: 150),
          LenderRate(from: CivilDate(2027, 2, 1), rateBps: 200),
        ],
      ),
      actor: owner,
      now: now,
    )!;
    expect(edit.changes, const <ActivityChange>[
      ActivityChange(
        field: 'Name',
        before: 'Ramesh Capital',
        after: 'Ramesh Cap',
      ),
      ActivityChange(field: 'Phone', after: '+91 98450 12890'),
      ActivityChange(
        field: 'Rate per month',
        before: '1.5%',
        after: '2% from 1 Feb 2027',
      ),
    ]);
    expect(edit.meta, <String, dynamic>{
      'rateBps': 200,
      'rateFrom': '2027-02-01',
    });
    expect(activitySummary(edit), 'Edited lender Ramesh Cap');
    final phoneOff = ActivityBuilder.lenderEdited(
      id: 'a',
      before: lender(phone: '+919845012890'),
      after: lender(),
      actor: owner,
      now: now,
    )!;
    expect(phoneOff.changes!.single.before, '+91 98450 12890');
    expect(phoneOff.meta, isNull);
    final firstRate = ActivityBuilder.lenderEdited(
      id: 'a',
      before: lender(rates: const <LenderRate>[]),
      after: lender(),
      actor: owner,
      now: now,
    )!;
    expect(firstRate.changes!.single.before, isNull);

    final cat = ActivityBuilder.vaultCategoryAdded(
      id: 'a',
      category: VaultCategory(
        id: 'c1',
        name: 'Diesel',
        nameLower: 'diesel',
        activityId: 'a',
        recordedBy: 'uid-owner',
        recordedByName: 'Ravi',
        clientRecordedAt: now,
        deviceId: 'dev-1',
      ),
      actor: owner,
      now: now,
    );
    expect(activitySummary(cat), 'Added expense category Diesel');
  });

  test('the stored map has only the keys the rules accept, no nulls', () {
    final e = ActivityBuilder.vaultEntryRecorded(
      id: 'a',
      entry: entry('e1', VaultEntryType.capitalAdded, 100),
      account: cash,
      actor: owner,
      now: now,
    );
    final m = ActivityWriter.toFirestore(e);
    expect(m.values, isNot(contains(null)));
    expect(
      m.keys.toSet().difference(<String>{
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
        'amountPaise',
        'reason',
        'changes',
        'meta',
        'schemaVersion',
      }),
      isEmpty,
    );
    expect(m['subjectKind'], 'vault');
    expect((m['meta']! as Map<String, dynamic>).length, lessThanOrEqualTo(12));
  });
}
