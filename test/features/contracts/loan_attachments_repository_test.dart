// Sprint 10e Task 42: attachments saved while creating or onboarding a
// loan. The `parentKind: contract` docs ride in the contract's own commit
// (rules: `existsAfter(contract)`), the loan's single activity entry
// carries `meta.attachments`, and the batch budgets still hold.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/errors/app_failure.dart';
import 'package:nordic_ledger/core/firebase/chunked_batch.dart';
import 'package:nordic_ledger/core/sync/attachment_outbox.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/attachments/prepared_attachment.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/attachments/application/attachment_commit.dart';
import 'package:nordic_ledger/features/contracts/data/contract_repository.dart';

import '../../core/sync/outbox_test_support.dart';
import '../../helpers/activity_recording.dart';
import '../payments/payment_test_support.dart';

PreparedAttachment _file(
  String id, {
  AttachmentKind kind = AttachmentKind.image,
  String path = '/x',
}) => PreparedAttachment(
  id: id,
  localPath: path,
  kind: kind,
  fileName: kind == AttachmentKind.image
      ? 'Photo 2026-12-03 10:00.jpg'
      : 'agreement.pdf',
  sizeBytes: 1000,
  caption: kind == AttachmentKind.pdf ? 'Signed agreement' : null,
);

List<PreparedAttachment> _files(int n) => <PreparedAttachment>[
  for (var i = 1; i <= n; i++) _file('att-$i'),
];

int _count(PathRecordingBatch b, String part) =>
    b.paths.where((String p) => p.contains(part)).length;

void main() {
  late PathRecordingFirestore db;

  setUp(() => db = PathRecordingFirestore());

  ContractRepository contracts(CivilDate today, {int batchLimit = 450}) =>
      ContractRepository(
        firestore: db,
        clock: clockAt(today),
        commitGrace: const Duration(milliseconds: 50),
        batchLimit: batchLimit,
        resumeGrace: const Duration(milliseconds: 200),
      );

  CreateContractCommand weekly(List<PreparedAttachment> files) =>
      CreateContractCommand(
        cid: kCid,
        borrower: anita(),
        sanctioned: rs(30000),
        upfrontMode: UpfrontMode.flat,
        upfrontInput: 0,
        installmentAmount: rs(10000),
        frequency: Frequency.weekly,
        preferredWeekday: 2,
        firstDueDate: d(2026, 12, 8),
        disbursedOn: d(2026, 12, 3),
        cachedNextLoanNo: 3,
        actor: kActor,
        attachments: files,
      );

  /// ₹36,600 daily at ₹100: the 366-row maximum schedule.
  CreateContractCommand dailyMax(List<PreparedAttachment> files) =>
      CreateContractCommand(
        cid: kCid,
        borrower: anita(),
        sanctioned: rs(36600),
        upfrontMode: UpfrontMode.flat,
        upfrontInput: 0,
        installmentAmount: rs(100),
        frequency: Frequency.daily,
        firstDueDate: d(2026, 12, 4),
        disbursedOn: d(2026, 12, 3),
        cachedNextLoanNo: 3,
        actor: kActor,
        attachments: files,
      );

  group('New loan with attachments', () {
    test('2 attachments: contract + installments + disbursement + 2 docs + '
        '1 activity (meta.attachments: 2) in ONE commit', () async {
      await seedCompany(db);
      final from = db.batches.length;
      final r = await contracts(d(2026, 12, 3)).createContract(
        weekly(<PreparedAttachment>[
          _file('a1'),
          _file('a2', kind: AttachmentKind.pdf),
        ]),
      );
      expect(r.outcome, WriteOutcome.synced);
      final sent = db.since(from);
      expect(sent, hasLength(1), reason: 'one commit');
      final b = sent.single;
      expect(_count(b, '/contracts/'), 1);
      expect(_count(b, '/installments/'), 3);
      expect(_count(b, '/transactions/'), 1);
      expect(_count(b, '/attachments/'), 2);
      expect(b.activity, hasLength(1));
      expect(b.ops, 1 + 3 + 1 + 1 + 2 + 1); // + nextLoanNo

      final act = (await activityDocs(db, kCid)).single;
      expect(act['type'], 'loanCreated');
      expect((act['meta'] as Map<String, dynamic>)['attachments'], 2);
      expect(
        (await db.collection('companies/$kCid/activity').get()).docs,
        hasLength(1),
        reason: 'no separate attachmentAdded entry',
      );

      for (final id in <String>['a1', 'a2']) {
        final a = (await db.doc('companies/$kCid/attachments/$id').get())
            .data()!;
        expect(a['parentKind'], 'contract');
        expect(a['parentId'], r.id);
        expect(a['contractId'], r.id);
        expect(a['borrowerId'], anita().id);
        expect(a.containsKey('txId'), isFalse, reason: 'no txId');
        expect(a['status'], 'pending');
        expect(a['removed'], false);
        expect(a['createdBy'], kOwnerUid);
        expect(a['storagePath'], 'companies/$kCid/attachments/$id');
      }
      final pdf = (await db.doc('companies/$kCid/attachments/a2').get())
          .data()!;
      expect(pdf['kind'], 'pdf');
      expect(pdf['contentType'], 'application/pdf');
      expect(pdf['caption'], 'Signed agreement');
    });

    test('no attachments: meta.attachments is omitted', () async {
      await seedCompany(db);
      await contracts(d(2026, 12, 3)).createContract(weekly(const []));
      final act = (await activityDocs(db, kCid)).single;
      expect(
        (act['meta'] as Map<String, dynamic>).containsKey('attachments'),
        isFalse,
      );
      expect(
        (await db.collection('companies/$kCid/attachments').get()).docs,
        isEmpty,
      );
    });

    test('366-row daily loan + 10 attachments = 380 ops ≤ 450', () async {
      await seedCompany(db);
      final from = db.batches.length;
      await contracts(d(2026, 12, 3)).createContract(dailyMax(_files(10)));
      final b = db.since(from).single;
      expect(b.ops, 380);
      expect(b.ops, lessThanOrEqualTo(maxOpsPerBatch));
      expect(_count(b, '/installments/'), 366);
      expect(_count(b, '/attachments/'), 10);
    });

    test('11 attachments are refused and nothing is written', () async {
      await seedCompany(db);
      final from = db.batches.length;
      await expectLater(
        contracts(d(2026, 12, 3)).createContract(weekly(_files(11))),
        throwsA(isA<ValidationFailure>()),
      );
      expect(db.since(from), isEmpty);
    });

    group('through commitWithAttachments', () {
      late Directory tmp;
      late AttachmentOutbox outbox;

      setUp(() async {
        tmp = Directory.systemTemp.createTempSync('loan_att_test');
        outbox = AttachmentOutbox(
          root: tmp,
          uid: kOwnerUid,
          gateway: FakeStorageGateway(),
          clock: clockAt(d(2026, 12, 3)),
          timer: TimerRecorder().call,
        );
        await outbox.load();
      });

      tearDown(() async {
        await outbox.dispose();
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      });

      test('a copy failure writes no contract at all', () async {
        await seedCompany(db);
        final from = db.batches.length;
        final files = <PreparedAttachment>[
          _file('a1', path: '${tmp.path}/missing.jpg'),
        ];
        await expectLater(
          commitWithAttachments<LedgerWriteResult>(
            outbox: outbox,
            cid: kCid,
            files: files,
            commit: () =>
                contracts(d(2026, 12, 3)).createContract(weekly(files)),
          ),
          throwsA(
            isA<ValidationFailure>().having(
              (ValidationFailure f) => f.message,
              'message',
              attachmentCopyFailedMessage,
            ),
          ),
        );
        expect(db.since(from), isEmpty);
        expect(
          (await db.collection('companies/$kCid/contracts').get()).docs,
          isEmpty,
        );
        expect(outbox.pendingCount, 0);
      });

      test('files are queued before the contract batch', () async {
        await seedCompany(db);
        final files = <PreparedAttachment>[
          _file('a1', path: sourceFile(tmp, 'agreement.jpg')),
        ];
        final r = await commitWithAttachments<LedgerWriteResult>(
          outbox: outbox,
          cid: kCid,
          files: files,
          commit: () {
            expect(outbox.pendingCount, 1, reason: 'queued before commit');
            return contracts(d(2026, 12, 3)).createContract(weekly(files));
          },
        );
        final a = (await db.doc('companies/$kCid/attachments/a1').get())
            .data()!;
        expect(a['parentId'], r.id);
      });
    });
  });

  group('Existing loan (onboarding) with attachments', () {
    final today = d(2026, 11, 24);

    OnboardContractCommand onboardDaily(
      int payments,
      List<PreparedAttachment> files,
    ) {
      final schedule = generateSchedule(
        sanctioned: rs(36600),
        installmentAmount: rs(100),
        frequency: Frequency.daily,
        firstDueDate: today.addDays(-399),
      );
      return OnboardContractCommand(
        cid: kCid,
        borrower: anita(),
        sanctioned: rs(36600),
        upfrontMode: UpfrontMode.flat,
        upfrontInput: 0,
        installmentAmount: rs(100),
        frequency: Frequency.daily,
        firstDueDate: today.addDays(-399),
        disbursedOn: today.addDays(-400),
        cachedNextLoanNo: 3,
        actor: kActor,
        role: Role.owner,
        today: today,
        pastPayments: <PastPaymentInput>[
          for (final row in schedule.take(payments))
            PastPaymentInput(
              paidOn: row.dueDate,
              amount: rs(100),
              mode: PaymentMode.cash,
            ),
        ],
        attachments: files,
      );
    }

    test('the batch-1 budget reserves the activity op and one per file', () {
      expect(onboardingFirstBatchLimit(450, 0), 449);
      expect(onboardingFirstBatchLimit(450, 10), 439);
    });

    test('300 payments + 10 attachments: batch 1 at exactly 450 ops holds '
        'the contract and all 10 docs; the resumer lands the rest', () async {
      await seedCompany(db);
      final repo = contracts(today);
      final from = db.batches.length;
      final r = await repo.onboardContract(onboardDaily(300, _files(10)));
      final first = db.since(from).single;
      expect(first.ops, 450);
      expect(_count(first, '/contracts/'), 1);
      expect(_count(first, '/attachments/'), 10);
      expect(first.activity, hasLength(1));
      // 450 = contract + 366 + disbursement + nextLoanNo + queue + 10
      // attachments + activity + 69 payments.
      expect(_count(first, '/transactions/'), 1 + 69);

      final act = (await activityDocs(db, kCid)).single;
      expect(act['type'], 'loanOnboarded');
      expect(act['meta'], <String, dynamic>{
        'paymentCount': 300,
        'onboardedTotalPaise': 3000000,
        'disbursedOn': today.addDays(-400).toString(),
        'attachments': 10,
      });

      final out = await repo.resumeOnboarding(
        ResumeOnboardingCommand(
          cid: kCid,
          contractId: r.id,
          actor: kActor,
          role: Role.owner,
        ),
      );
      expect(out, ResumeOutcome.complete);
      final c = (await db.doc('companies/$kCid/contracts/${r.id}').get())
          .data()!;
      expect(c['totalPaidPaise'], 3000000);
      expect(await activityDocs(db, kCid), hasLength(1));
      final atts =
          (await db.collection('companies/$kCid/attachments').get()).docs;
      expect(atts, hasLength(10));
      for (final a in atts) {
        expect(a.data()['parentKind'], 'contract');
        expect(a.data()['parentId'], r.id);
        expect(a.data().containsKey('txId'), isFalse);
      }
    });

    test('2 attachments, few payments: one batch', () async {
      await seedCompany(db);
      final from = db.batches.length;
      await contracts(today).onboardContract(onboardDaily(5, _files(2)));
      final b = db.since(from).single;
      expect(b.ops, 1 + 366 + 1 + 1 + 5 + 2 + 1);
      expect(_count(b, '/attachments/'), 2);
    });

    for (final limit in <int>[450, 400]) {
      for (final n in <int>[0, 1, 79, 80, 81, 100, 300]) {
        for (final k in <int>[0, 1, 10]) {
          test('limit $limit, $n payments, $k attachments: every batch ≤ '
              'limit, files in batch 1, totals balance', () async {
            await seedCompany(db);
            final repo = contracts(today, batchLimit: limit);
            final from = db.batches.length;
            final r = await repo.onboardContract(onboardDaily(n, _files(k)));
            final first = db.since(from).single;
            expect(first.ops, lessThanOrEqualTo(limit));
            expect(_count(first, '/attachments/'), k);
            expect(_count(first, '/contracts/'), 1);
            await repo.resumeOnboarding(
              ResumeOnboardingCommand(
                cid: kCid,
                contractId: r.id,
                actor: kActor,
                role: Role.owner,
              ),
            );
            for (final b in db.since(from)) {
              expect(b.ops, lessThanOrEqualTo(limit));
              if (b != first) expect(_count(b, '/attachments/'), 0);
            }
            final c = (await db.doc('companies/$kCid/contracts/${r.id}').get())
                .data()!;
            expect(c['totalPaidPaise'], n * 10000);
            final txs = await db
                .collection('companies/$kCid/transactions')
                .where('contractId', isEqualTo: r.id)
                .get();
            expect(txs.docs, hasLength(n + 1));
          });
        }
      }
    }
  });
}
