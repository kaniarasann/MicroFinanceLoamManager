// Loan name: the default "Loan #04 · ₹1,50,000", the owner's rename (one
// batch: contract fields + one loanRenamed activity) and the timeline entry.
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/activity/activity_builder.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/data/contract_repository.dart';

import '../../helpers/activity_recording.dart';
import '../activity/activity_ledger_write_paths_test.dart'
    show expectOneActivity;
import '../payments/payment_test_support.dart';

void main() {
  group('names', () {
    final c = smallLoan().contract;

    test('default = loan number + sanctioned total', () {
      expect(
        defaultLoanName(4, const Money.fromRupees(150000)),
        'Loan #04 · ₹1,50,000',
      );
      expect(loanName(c), defaultLoanName(c.loanNo, c.sanctioned));
      expect(hasLoanName(c), isFalse);
    });

    test('a name replaces it; blank falls back', () {
      expect(loanName(c.copyWith(name: '  Shop   stock ')), 'Shop stock');
      expect(hasLoanName(c.copyWith(name: 'Shop stock')), isTrue);
      expect(loanName(c.copyWith(name: '   ')), loanName(c));
    });

    test('normalised and checked', () {
      expect(normalizedLoanName(null), isNull);
      expect(normalizedLoanName('  '), isNull);
      expect(normalizedLoanName(' a  b '), 'a b');
      expect(loanNameError(null), isNull);
      expect(loanNameError('x' * maxLoanNameLength), isNull);
      expect(loanNameError('x' * (maxLoanNameLength + 1)), isNotNull);
    });

    test('activity: a change from the old name to the new one', () {
      final e = ActivityBuilder.loanRenamed(
        id: 'a1',
        contract: c,
        before: loanName(c),
        after: 'Shop stock',
        actor: kActor.activity,
        now: DateTime.utc(2023, 11, 7),
      )!;
      expect(e.type, ActivityType.loanRenamed);
      expect(e.categories.first, ActivityCategory.loans);
      expect(e.changes, hasLength(1));
      expect(activitySummary(e), startsWith('Renamed '));
    });

    test('activity: no change, no entry', () {
      expect(
        ActivityBuilder.loanRenamed(
          id: 'a1',
          contract: c,
          before: 'Same',
          after: 'Same',
          actor: kActor.activity,
          now: DateTime.utc(2023, 11, 7),
        ),
        isNull,
      );
    });
  });

  group('rename write', () {
    late PathRecordingFirestore db;
    setUp(() => db = PathRecordingFirestore());

    ContractRepository repo() => ContractRepository(
      firestore: db,
      clock: clockAt(const CivilDate(2023, 11, 7)),
      commitGrace: const Duration(milliseconds: 50),
    );

    test('one batch: name, rename stamp and one loanRenamed', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final from = db.batches.length;
      final r = await repo().renameLoan(
        RenameLoanCommand(
          cid: kCid,
          contract: l.contract,
          name: ' Shop stock ',
          actor: kActor,
        ),
      );
      expect(r, isNotNull);
      expect(db.since(from), hasLength(1));
      final a = await expectOneActivity(db, from, 'contracts/c1');
      expect(a['type'], 'loanRenamed');
      final raw = await rawContract(db, 'c1');
      expect(raw['name'], 'Shop stock');
      expect(raw['renamedByName'], kActor.name);
      expect(raw.containsKey('renamedAt'), isTrue);
    });

    test('clearing the name deletes it (back to the default)', () async {
      final l = smallLoan();
      final named = l.contract.copyWith(name: 'Shop stock');
      await seedLoan(db, named, txs: l.txs);
      await repo().renameLoan(
        RenameLoanCommand(cid: kCid, contract: named, name: '', actor: kActor),
      );
      expect((await rawContract(db, 'c1')).containsKey('name'), isFalse);
    });

    test('unchanged: nothing written', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      final from = db.batches.length;
      final r = await repo().renameLoan(
        RenameLoanCommand(
          cid: kCid,
          contract: l.contract,
          name: '  ',
          actor: kActor,
        ),
      );
      expect(r, isNull);
      expect(db.since(from), isEmpty);
    });

    test('collectors cannot rename; too long is rejected', () async {
      final l = smallLoan();
      await seedLoan(db, l.contract, txs: l.txs);
      await expectLater(
        repo().renameLoan(
          RenameLoanCommand(
            cid: kCid,
            contract: l.contract,
            name: 'x',
            actor: const LedgerActor(
              uid: 'uid-col',
              name: 'Suresh',
              deviceId: 'dev-2',
              role: Role.collector,
            ),
          ),
        ),
        throwsA(isA<PermissionDeniedFailure>()),
      );
      await expectLater(
        repo().renameLoan(
          RenameLoanCommand(
            cid: kCid,
            contract: l.contract,
            name: 'x' * (maxLoanNameLength + 1),
            actor: kActor,
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('timeline', () {
    test('the latest rename is an entry with who and the new name', () {
      final l = smallLoan();
      final at = DateTime.utc(2023, 11, 6, 5);
      final c = l.contract.copyWith(
        name: 'Shop stock',
        renamedAt: at,
        renamedByName: 'Kani',
      );
      const today = CivilDate(2023, 11, 7);
      final inst = scheduleFor(c);
      final t = buildLoanTimeline(
        contract: c,
        installments: inst,
        transactions: l.txs,
        projection: projectAny(
          contract: c,
          installments: inst,
          transactions: l.txs,
          today: today,
        ),
        today: today,
      );
      final e = t.entries.singleWhere(
        (TimelineEntry e) => e.kind == TimelineEntryKind.renamed,
      );
      expect(e.actorName, 'Kani');
      expect(e.recordedAt, at);
      expect(e.note, 'Now "Shop stock"');
    });
  });
}
