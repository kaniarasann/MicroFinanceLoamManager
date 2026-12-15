import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import 'interest_fixtures.dart';
import 'ledger_fixtures.dart';
import 'promise_fixtures.dart';

/// Sprint 5 Task 10: `buildLoanTimeline` (C-1 to C-3) and its balance
/// series (G-1).

// --- helpers ---------------------------------------------------------------

LedgerTransaction at(LedgerTransaction t, DateTime when) =>
    t.copyWith(clientRecordedAt: when);

/// 12:00 IST + [minutes] on [on].
DateTime ist(CivilDate on, [int minutes = 0]) =>
    DateTime.utc(on.year, on.month, on.day, 6, 30 + minutes);

LoanTimeline upfrontTimeline(
  Contract c,
  List<LedgerTransaction> txs,
  CivilDate today, {
  List<Installment>? installments,
  List<Promise> promises = const <Promise>[],
  List<Attachment> attachments = const <Attachment>[],
  List<Contract> related = const <Contract>[],
}) {
  final inst = installments ?? scheduleFor(c);
  return buildLoanTimeline(
    contract: c,
    installments: inst,
    transactions: txs,
    promises: promises,
    attachments: attachments,
    projection: project(c, txs, today, installments: inst),
    today: today,
    relatedContracts: related,
  );
}

LoanTimeline interestTimeline(
  Contract c,
  List<LedgerTransaction> txs,
  CivilDate today, [
  List<ContractEvent> events = const <ContractEvent>[],
]) => buildLoanTimeline(
  contract: c,
  installments: const <Installment>[],
  transactions: txs,
  events: events,
  projection: projectAny(
    contract: c,
    installments: const <Installment>[],
    transactions: txs,
    events: events,
    today: today,
  ),
  today: today,
);

Attachment att(
  String id, {
  AttachmentParentKind parent = AttachmentParentKind.contract,
  String parentId = 'c1',
  String? contractId = 'c1',
  CivilDate? on,
  bool removed = false,
  DateTime? removedAt,
  DateTime? createdAt,
}) {
  final when = ist(on ?? d(2023, 11, 1));
  return Attachment(
    id: id,
    parentKind: parent,
    parentId: parentId,
    contractId: contractId,
    borrowerId: 'b-c1',
    txId: parent == AttachmentParentKind.transaction ? parentId : null,
    kind: AttachmentKind.image,
    contentType: 'image/jpeg',
    fileName: '$id.jpg',
    sizeBytes: 1000,
    caption: 'Receipt',
    storagePath: 'companies/x/attachments/$id',
    removed: removed,
    removedBy: removed ? 'uid-owner' : null,
    removedByName: removed ? 'Kani' : null,
    removedAt: removedAt,
    removeReason: removed ? 'Wrong file' : null,
    createdBy: 'uid-col',
    createdByName: 'Suresh',
    createdAt: createdAt,
    clientCreatedAt: when,
    deviceId: 'dev',
  );
}

Promise withdrawal(
  String id,
  String withdraws, {
  required CivilDate on,
  String contractId = 'c1',
}) => Promise(
  id: id,
  type: PromiseType.withdrawal,
  contractId: contractId,
  borrowerId: 'b-$contractId',
  loanNo: 1,
  recordedOnDate: on,
  withdrawsId: withdraws,
  note: 'Borrower paid elsewhere',
  activityId: 'a-$id',
  recordedBy: 'uid-col',
  recordedByName: 'Suresh',
  clientRecordedAt: ist(on, 60),
);

List<TimelineEntryKind> kinds(LoanTimeline t) =>
    t.entries.map((TimelineEntry e) => e.kind).toList();

TimelineEntry entry(LoanTimeline t, String id) => t.entryById(id)!;

void main() {
  // Upfront reference: ₹1,00,000, ₹10,000 weekly (Tue) from 31 Oct 2023,
  // disbursed 24 Oct 2023.
  final c = makeContract();
  final today = d(2023, 11, 15);
  final disb = tx(
    'c1',
    c.netDisbursed,
    d(2023, 10, 24),
    type: TxType.disbursement,
    id: 'disb',
  );

  group('upfront', () {
    final txs = <LedgerTransaction>[
      disb,
      tx('c1', rs(10000), d(2023, 10, 31), id: 'p1'),
      tx('c1', rs(15000), d(2023, 11, 7), id: 'p2'),
      tx('c1', rs(20000), d(2023, 11, 8), id: 'p3'),
      tx(
        'c1',
        rs(15000),
        d(2023, 11, 9),
        type: TxType.reversal,
        id: 'r1',
        reversesTxId: 'p2',
      ),
      // Another contract's tx is ignored.
      tx('c2', rs(999), d(2023, 11, 1), id: 'other'),
    ];
    final t = upfrontTimeline(c, txs, today);

    test('entries newest first, created entry carries the terms', () {
      expect(kinds(t), <TimelineEntryKind>[
        TimelineEntryKind.reversal,
        TimelineEntryKind.payment,
        TimelineEntryKind.payment,
        TimelineEntryKind.payment,
        TimelineEntryKind.loanCreated,
      ]);
      final created = t.entries.last;
      expect(created.id, 'created:c1');
      expect(created.date, d(2023, 10, 24));
      expect(created.actorName, 'Suresh');
      expect(created.amount, rs(100000));
      expect(created.recordedAt, disb.effectiveRecordedAt);
      final terms = created.effect! as LoanTermsEffect;
      expect(terms.kind, ContractKind.upfront);
      expect(terms.sanctioned, rs(100000));
      expect(terms.upfront, c.upfront);
      expect(terms.netDisbursed, c.netDisbursed);
      expect(terms.frequency, Frequency.weekly);
      expect(terms.installmentAmount, rs(10000));
      expect(terms.installmentCount, 10);
      expect(terms.firstDueDate, d(2023, 10, 31));
      expect(terms.rateBps, isNull);
      expect(terms.repaymentStyle, isNull);
      expect(terms.principalPerPeriod, isNull);
      expect(terms.onboardedOn, isNull);
      expect(terms.previousRef, isNull);
      expect(created.toString(), contains('loanCreated'));
    });

    test('reversal links both ways; the original is marked Reversed', () {
      final p2 = entry(t, 'p2');
      final r1 = entry(t, 'r1');
      expect(p2.reversed, isTrue);
      expect(p2.linkedId, 'r1');
      expect(r1.linkedId, 'p2');
      expect(r1.reversed, isFalse);
      final fx = r1.effect! as BalanceChangeEffect;
      expect(fx.before, rs(55000));
      expect(fx.after, rs(70000));
      expect(r1.mode, PaymentMode.upi);
    });

    test('payment effects: receivable before → after, cleared rows', () {
      final p1 = entry(t, 'p1').effect! as BalanceChangeEffect;
      expect(p1.before, rs(100000));
      expect(p1.after, rs(90000));
      expect(p1.clearedSeqs, <int>[1]);
      expect((entry(t, 'p2').effect! as BalanceChangeEffect).clearedSeqs, <int>[
        2,
      ]);
      expect((entry(t, 'p3').effect! as BalanceChangeEffect).clearedSeqs, <int>[
        3,
      ]);
      // Same clearing dates as rowSettlements.
      final settled = rowSettlements(project(c, txs, today), txs);
      expect(settled['c1-i1']!.clearedOn, entry(t, 'p1').date);
      expect(settled['c1-i2']!.clearedOn, entry(t, 'p2').date);
      expect(settled['c1-i3']!.clearedOn, entry(t, 'p3').date);
      expect(entry(t, 'p1').affectsBalance, isTrue);
      expect(entry(t, 'p1').balanceAfter, rs(90000));
    });

    test('series: disbursal to today, ends at the projection outstanding', () {
      final s = t.balanceSeries;
      expect(s.measure, BalanceMeasure.receivable);
      expect(s.downSampled, isFalse);
      expect(
        s.points.map((BalancePoint p) => p.balance.paise ~/ 100).toList(),
        <int>[100000, 90000, 75000, 55000, 70000, 70000],
      );
      expect(s.points.first.entryId, 'created:c1');
      expect(s.points.last.date, today);
      expect(s.points.last.entryId, isNull);
      expect(s.end, project(c, txs, today).outstanding);
      expect(
        s.markers.map((BalanceMarker m) => (m.entryId, m.kind)).toList(),
        <(String, BalanceMarkerKind)>[
          ('p1', BalanceMarkerKind.payment),
          ('p2', BalanceMarkerKind.payment),
          ('p3', BalanceMarkerKind.payment),
          ('r1', BalanceMarkerKind.reversal),
        ],
      );
      expect(s.markers.last.balance, rs(70000));
      expect(s.markers.last.date, d(2023, 11, 9));
      expect(s.points.first.toString(), contains('created:c1'));
    });

    test('days group newest first', () {
      final days = t.days;
      expect(days.map((TimelineDay g) => g.date).toList(), <CivilDate>[
        d(2023, 11, 9),
        d(2023, 11, 8),
        d(2023, 11, 7),
        d(2023, 10, 31),
        d(2023, 10, 24),
      ]);
      expect(groupTimelineByDate(const <TimelineEntry>[]), isEmpty);
      expect(t.entryById('nope'), isNull);
    });

    test(
      'back-dated payment sits on its paid date and the balance follows',
      () {
        final late = at(
          tx('c1', rs(5000), d(2023, 11, 1), id: 'late'),
          ist(d(2023, 11, 10)),
        );
        final tl = upfrontTimeline(c, <LedgerTransaction>[...txs, late], today);
        final ids = tl.entries.map((TimelineEntry e) => e.id).toList();
        expect(ids.indexOf('late'), ids.indexOf('p1') - 1);
        expect(entry(tl, 'late').balanceAfter, rs(85000));
        expect(entry(tl, 'late').recordedAt, ist(d(2023, 11, 10)));
        expect(tl.balanceSeries.end, rs(65000));
      },
    );

    test('waiver, reversal of an unknown tx, disbursement not synced', () {
      final tl = upfrontTimeline(c, <LedgerTransaction>[
        tx('c1', rs(10000), d(2023, 10, 31), id: 'p1'),
        tx('c1', rs(2000), d(2023, 11, 2), type: TxType.waiver, id: 'w1'),
        tx(
          'c1',
          rs(1000),
          d(2023, 11, 3),
          type: TxType.reversal,
          id: 'rx',
          reversesTxId: 'ghost',
        ),
      ], today);
      final created = entry(tl, 'created:c1');
      expect(created.actorName, isNull);
      expect(created.recordedAt, c.createdAt);
      final w = entry(tl, 'w1');
      expect(w.kind, TimelineEntryKind.waiver);
      expect((w.effect! as BalanceChangeEffect).after, rs(88000));
      final rx = entry(tl, 'rx');
      expect(rx.effect, isNull);
      expect(rx.linkedId, 'ghost');
      expect(rx.affectsBalance, isTrue);
      expect(rx.balanceAfter, rs(89000));
      expect(
        tl.balanceSeries.markers.map((BalanceMarker m) => m.kind),
        contains(BalanceMarkerKind.waiver),
      );
    });

    test('closure is derived from the balance reaching zero', () {
      final txs = <LedgerTransaction>[
        tx('c1', rs(100000), d(2023, 11, 1), id: 'a'),
        tx(
          'c1',
          rs(100000),
          d(2023, 11, 2),
          type: TxType.reversal,
          id: 'b',
          reversesTxId: 'a',
        ),
        tx('c1', rs(100000), d(2023, 11, 3), id: 'c'),
        // Excess after the close does not move the closing date.
        tx('c1', rs(1), d(2023, 11, 4), id: 'e'),
      ];
      final tl = upfrontTimeline(c, txs, today);
      final closed = entry(tl, 'closed:c1');
      expect(closed.kind, TimelineEntryKind.closed);
      expect(closed.date, d(2023, 11, 3));
      expect(closed.recordedAt, isNull);
      expect(closed.balanceAfter, Money.zero);
      expect(tl.entries.first.kind, TimelineEntryKind.payment);
      // Active but settled: the series still runs to today.
      expect(tl.balanceSeries.points.last.date, d(2023, 11, 4));
      expect(tl.balanceSeries.end, Money.zero);

      // Closed status: the series stops at the closure date.
      final closedAt = ist(d(2023, 11, 5));
      final cc = c.copyWith(status: ContractStatus.closed, closedAt: closedAt);
      final tc = upfrontTimeline(cc, txs.sublist(0, 3), today);
      expect(entry(tc, 'closed:c1').date, d(2023, 11, 3));
      expect(entry(tc, 'closed:c1').recordedAt, closedAt);
      expect(tc.balanceSeries.points.last.date, d(2023, 11, 3));
      expect(tc.entries.first.id, 'closed:c1');
    });

    test('closed status without a zero balance uses closedAt, else none', () {
      final cc = c.copyWith(
        status: ContractStatus.closed,
        closedAt: ist(d(2023, 11, 6)),
      );
      final tl = upfrontTimeline(cc, const <LedgerTransaction>[], today);
      final closed = entry(tl, 'closed:c1');
      expect(closed.date, d(2023, 11, 6));
      expect(closed.effect, isNull);
      expect(tl.balanceSeries.points.last.date, d(2023, 11, 6));

      final none = upfrontTimeline(
        c.copyWith(status: ContractStatus.closed),
        const <LedgerTransaction>[],
        today,
      );
      expect(none.entryById('closed:c1'), isNull);
    });

    test('cancelled: reason and owner, series stops at the cancel date', () {
      final cc = c.copyWith(
        status: ContractStatus.cancelled,
        closedAt: ist(d(2023, 11, 2)),
        cancelledBy: 'uid-owner',
        cancelledByName: 'Kani',
        cancelledReason: 'Entered by mistake',
      );
      final tl = upfrontTimeline(cc, <LedgerTransaction>[disb], today);
      final e = tl.entries.first;
      expect(e.kind, TimelineEntryKind.cancelled);
      expect(e.date, d(2023, 11, 2));
      expect(e.actorName, 'Kani');
      expect(e.note, 'Entered by mistake');
      expect(tl.balanceSeries.points.last.date, d(2023, 11, 2));
      // No closedAt: falls back to updatedAt.
      final tu = upfrontTimeline(
        c.copyWith(status: ContractStatus.cancelled),
        const <LedgerTransaction>[],
        today,
      );
      expect(entry(tu, 'cancelled:c1').date, d(2023, 10, 24));
    });

    test('rollover out from the settlement tx (to loan #)', () {
      final next = makeContract(id: 'c9', loanNo: 9);
      final cc = c.copyWith(
        status: ContractStatus.rolledOver,
        rolledOverToContractId: 'c9',
        closedAt: ist(d(2023, 11, 10)),
      );
      final settle = tx(
        'c1',
        rs(70000),
        d(2023, 11, 10),
        type: TxType.rolloverSettlement,
        id: 'rs',
      ).copyWith(relatedContractId: 'c9');
      final txs = <LedgerTransaction>[
        tx('c1', rs(30000), d(2023, 11, 1), id: 'p'),
        settle,
      ];
      final tl = upfrontTimeline(cc, txs, today, related: <Contract>[next]);
      final e = entry(tl, 'rs');
      expect(e.kind, TimelineEntryKind.rolloverOut);
      expect(e.linkedId, 'c9');
      final fx = e.effect! as RolloverEffect;
      expect(fx.relatedContractId, 'c9');
      expect(fx.relatedLoanNo, 9);
      expect(fx.settled, rs(70000));
      expect(e.affectsBalance, isTrue);
      expect(tl.entryById('rolloverOut:c1'), isNull);
      expect(tl.balanceSeries.end, Money.zero);
      expect(tl.balanceSeries.points.last.date, d(2023, 11, 10));
      expect(tl.balanceSeries.markers.last.kind, BalanceMarkerKind.rollover);

      // Unknown target loan, or a settlement without a link: no effect.
      expect(upfrontTimeline(cc, txs, today).entryById('rs')!.effect, isNull);
      final bare = upfrontTimeline(cc, <LedgerTransaction>[
        settle.copyWith(relatedContractId: null),
      ], today);
      expect(entry(bare, 'rs').effect, isNull);
      expect(entry(bare, 'rs').linkedId, isNull);
    });

    test('rollover out derived from the contract when the tx is missing', () {
      final cc = c.copyWith(
        status: ContractStatus.rolledOver,
        rolledOverToContractId: 'c9',
        rolloverSettled: rs(100000),
        closedAt: ist(d(2023, 11, 10)),
      );
      final tl = upfrontTimeline(
        cc,
        const <LedgerTransaction>[],
        today,
        related: <Contract>[makeContract(id: 'c9', loanNo: 9)],
      );
      final e = entry(tl, 'rolloverOut:c1');
      expect(e.date, d(2023, 11, 10));
      expect(e.amount, rs(100000));
      expect((e.effect! as RolloverEffect).relatedLoanNo, 9);
      expect(e.affectsBalance, isFalse);
      expect(tl.balanceSeries.points.last.date, d(2023, 11, 10));
      expect(tl.balanceSeries.markers.single.entryId, 'rolloverOut:c1');

      expect(
        upfrontTimeline(
          cc,
          const <LedgerTransaction>[],
          today,
        ).entryById('rolloverOut:c1')!.effect,
        isNull,
      );
      final noLink = upfrontTimeline(
        cc.copyWith(rolledOverToContractId: null),
        const <LedgerTransaction>[],
        today,
      );
      expect(entry(noLink, 'rolloverOut:c1').linkedId, isNull);
      expect(entry(noLink, 'rolloverOut:c1').effect, isNull);
    });

    test('rollover in (from loan #), and with the old loan unknown', () {
      final cc = c.copyWith(
        rolledOverFromContractId: 'c0',
        rolloverSettled: rs(40000),
      );
      final tl = upfrontTimeline(
        cc,
        <LedgerTransaction>[disb],
        today,
        related: <Contract>[makeContract(id: 'c0', loanNo: 3)],
      );
      expect(kinds(tl).reversed.take(2), <TimelineEntryKind>[
        TimelineEntryKind.loanCreated,
        TimelineEntryKind.rolloverIn,
      ]);
      final e = entry(tl, 'rolloverIn:c1');
      expect(e.amount, rs(40000));
      expect(e.linkedId, 'c0');
      expect(e.actorName, 'Suresh');
      final fx = e.effect! as RolloverEffect;
      expect(fx.relatedLoanNo, 3);
      expect(fx.settled, rs(40000));
      expect(tl.balanceSeries.markers.single.kind, BalanceMarkerKind.rollover);
      expect(
        upfrontTimeline(
          cc,
          const <LedgerTransaction>[],
          today,
        ).entryById('rolloverIn:c1')!.effect,
        isNull,
      );
    });

    test('onboarded loan: kind, opening-balance flags', () {
      final cc = c.copyWith(
        origin: ContractOrigin.onboarded,
        onboardedOn: d(2023, 11, 14),
        previousRef: 'OLD-7',
      );
      final opening = tx(
        'c1',
        rs(20000),
        d(2023, 11, 7),
        id: 'ob',
      ).copyWith(origin: TxOrigin.onboarding, openingBalance: true);
      final tl = upfrontTimeline(cc, <LedgerTransaction>[opening], today);
      final created = entry(tl, 'created:c1');
      expect(created.kind, TimelineEntryKind.loanOnboarded);
      final terms = created.effect! as LoanTermsEffect;
      expect(terms.onboardedOn, d(2023, 11, 14));
      expect(terms.previousRef, 'OLD-7');
      final ob = entry(tl, 'ob');
      expect(ob.onboarding, isTrue);
      expect(ob.openingBalance, isTrue);
      expect(ob.kind, TimelineEntryKind.payment);
    });

    test('reschedule entries from the audit tx and from installments', () {
      final base = scheduleFor(c);
      final src = base[2]; // Inst. 3, due 14 Nov.
      final moved = installment(
        c,
        11,
        d(2023, 11, 21),
        rs(1000),
        kind: InstallmentKind.rescheduled,
        rescheduledFromId: src.id,
        id: 'resA',
      );
      // Installment-only (its audit tx has not synced), created 13 Nov.
      final orphan = installment(
        c,
        12,
        d(2023, 11, 28),
        rs(500),
        kind: InstallmentKind.rescheduled,
        rescheduledFromId: src.id,
        id: 'resB',
      ).copyWith(createdAt: ist(d(2023, 11, 13)));
      final lost = installment(
        c,
        13,
        d(2023, 12, 5),
        rs(200),
        kind: InstallmentKind.rescheduled,
        rescheduledFromId: 'gone',
        id: 'resC',
      );
      final installments = <Installment>[
        for (final i in base)
          i.id == src.id ? i.copyWith(rescheduledOut: rs(1700)) : i,
        moved,
        orphan,
        lost,
      ];
      LedgerTransaction audit(String id, Map<String, dynamic>? info) => tx(
        'c1',
        Money.zero,
        d(2023, 11, 12),
        type: TxType.reschedule,
        id: id,
        noMode: true,
      ).copyWith(rescheduleInfo: info);
      final txs = <LedgerTransaction>[
        audit('rsA', <String, dynamic>{
          'fromInstallmentId': src.id,
          'toInstallmentId': 'resA',
          'amountPaise': 100000,
          'newDueDate': '2023-11-21',
        }),
        audit('rsX', <String, dynamic>{
          'fromInstallmentId': 'missing',
          'toInstallmentId': 'resX',
          'amountPaise': 5000,
          'newDueDate': '2023-11-30',
        }),
        audit('rsBad', <String, dynamic>{'fromInstallmentId': 1}),
        audit('rsNull', null),
      ];
      final tl = upfrontTimeline(c, txs, today, installments: installments);
      final a = entry(tl, 'rsA');
      expect(a.kind, TimelineEntryKind.reschedule);
      expect(a.amount, rs(1000));
      expect(a.affectsBalance, isFalse);
      final fx = a.effect! as RescheduleEffect;
      expect(fx.amount, rs(1000));
      expect(fx.fromDueDate, d(2023, 11, 14));
      expect(fx.toDueDate, d(2023, 11, 21));
      expect(entry(tl, 'rsX').effect, isNull);
      expect(entry(tl, 'rsX').amount, rs(50));
      expect(entry(tl, 'rsBad').amount, isNull);
      expect(entry(tl, 'rsBad').effect, isNull);
      expect(entry(tl, 'rsNull').amount, isNull);
      // resA is covered by its audit tx; resB / resC come from the docs.
      expect(tl.entryById('reschedule:resA'), isNull);
      final b = entry(tl, 'reschedule:resB');
      expect(b.date, d(2023, 11, 13));
      expect(b.amount, rs(500));
      expect(b.actorName, isNull);
      final bfx = b.effect! as RescheduleEffect;
      expect(bfx.fromDueDate, d(2023, 11, 14));
      expect(bfx.toDueDate, d(2023, 11, 28));
      expect(entry(tl, 'reschedule:resC').effect, isNull);
      expect(tl.balanceSeries.markers, isEmpty);
    });
  });

  group('promises', () {
    test('recorded, kept (dated on the reaching day), broken, open', () {
      final kept = promiseDoc(
        'pk',
        contractId: 'c1',
        amount: rs(10000),
        recordedOn: d(2023, 11, 1),
        promisedOn: d(2023, 11, 3),
      );
      final txs = <LedgerTransaction>[
        // Later one first: the kept time is the latest of the day.
        at(
          tx('c1', rs(6000), d(2023, 11, 2), id: 'a'),
          ist(d(2023, 11, 2), 30),
        ),
        at(tx('c1', rs(4000), d(2023, 11, 2), id: 'b'), ist(d(2023, 11, 2))),
        // Not cash: skipped.
        tx('c1', rs(100), d(2023, 11, 2), type: TxType.waiver, id: 'w'),
        // Outside the window.
        tx('c1', rs(500), d(2023, 11, 10), id: 'out'),
      ];
      final tl = upfrontTimeline(c, txs, today, promises: <Promise>[kept]);
      final rec = entry(tl, 'pk');
      expect(rec.kind, TimelineEntryKind.promiseRecorded);
      expect(rec.actorName, 'Suresh');
      expect(rec.amount, rs(10000));
      final fx = rec.effect! as PromiseEffect;
      expect(fx.promiseId, 'pk');
      expect(fx.amount, rs(10000));
      expect(fx.promisedOn, d(2023, 11, 3));
      expect(fx.reason, PromiseReason.notHome);
      expect(fx.reasonText, isNull);
      expect(fx.outcome, PromiseOutcome.kept);
      expect(fx.collected, rs(10000));
      final k = entry(tl, 'kept:pk');
      expect(k.kind, TimelineEntryKind.promiseKept);
      expect(k.date, d(2023, 11, 2));
      expect(k.linkedId, 'pk');
      final ids = tl.entries.map((TimelineEntry e) => e.id).toList();
      // Kept sorts after the payments of its day.
      expect(ids.indexOf('kept:pk'), lessThan(ids.indexOf('a')));
      expect(
        tl.balanceSeries.markers.map((BalanceMarker m) => m.kind),
        containsAll(<BalanceMarkerKind>[
          BalanceMarkerKind.promiseRecorded,
          BalanceMarkerKind.promiseKept,
        ]),
      );
    });

    test('kept after a dip: the day from which the cash stays enough', () {
      final p = promiseDoc(
        'pd',
        contractId: 'c1',
        amount: rs(5000),
        recordedOn: d(2023, 11, 5),
        promisedOn: d(2023, 11, 8),
      );
      final txs = <LedgerTransaction>[
        tx('c1', rs(5000), d(2023, 11, 5), id: 'c'),
        // Reversal of an unknown payment (has a mode): cash, on its date.
        tx(
          'c1',
          rs(5000),
          d(2023, 11, 6),
          type: TxType.reversal,
          id: 'cr',
          reversesTxId: 'missing',
        ),
        // Reversal of an unknown waiver (no mode): not cash.
        tx(
          'c1',
          rs(50),
          d(2023, 11, 6),
          type: TxType.reversal,
          id: 'wr',
          reversesTxId: 'missing2',
          noMode: true,
        ),
        tx('c1', rs(70), d(2023, 11, 6), type: TxType.waiver, id: 'wv'),
        // Reversal of a known waiver: not cash.
        tx(
          'c1',
          rs(70),
          d(2023, 11, 6),
          type: TxType.reversal,
          id: 'wvr',
          reversesTxId: 'wv',
        ),
        tx('c1', rs(5000), d(2023, 11, 7), id: 'e'),
      ];
      final tl = upfrontTimeline(c, txs, today, promises: <Promise>[p]);
      expect(entry(tl, 'kept:pd').date, d(2023, 11, 7));
    });

    test('kept with nothing to count falls back to the recorded day', () {
      final p = promiseDoc(
        'pz',
        contractId: 'c1',
        amount: Money.zero,
        recordedOn: d(2023, 11, 5),
      );
      final tl = upfrontTimeline(
        c,
        const <LedgerTransaction>[],
        today,
        promises: <Promise>[p],
      );
      expect(entry(tl, 'kept:pz').date, d(2023, 11, 5));
    });

    test('broken is dated the day after the promised date', () {
      final p = promiseDoc(
        'pb',
        contractId: 'c1',
        amount: rs(3500),
        recordedOn: d(2023, 11, 10),
        promisedOn: d(2023, 11, 12),
      );
      final open = promiseDoc(
        'po',
        contractId: 'c1',
        amount: rs(1000),
        recordedOn: d(2023, 11, 14),
        promisedOn: d(2023, 11, 16),
      );
      final undated = promiseDoc(
        'pu',
        contractId: 'c1',
        amount: rs(1000),
        recordedOn: d(2023, 11, 11),
        noDate: true,
      );
      final tl = upfrontTimeline(
        c,
        const <LedgerTransaction>[],
        today,
        promises: <Promise>[p, open, undated],
      );
      final b = entry(tl, 'broken:pb');
      expect(b.kind, TimelineEntryKind.promiseBroken);
      expect(b.date, d(2023, 11, 13));
      expect(b.amount, rs(3500));
      expect(entry(tl, 'broken:pu').date, d(2023, 11, 12));
      expect(tl.entryById('broken:po'), isNull);
      expect(tl.entryById('kept:po'), isNull);
      expect(
        (entry(tl, 'po').effect! as PromiseEffect).outcome,
        PromiseOutcome.open,
      );
    });

    test(
      'withdrawal links to its promise; a missing promise has no effect',
      () {
        final p = promiseDoc(
          'pw',
          contractId: 'c1',
          amount: rs(2000),
          recordedOn: d(2023, 11, 13),
          promisedOn: d(2023, 11, 16),
        );
        final tl = upfrontTimeline(
          c,
          const <LedgerTransaction>[],
          today,
          promises: <Promise>[
            p,
            withdrawal('wd', 'pw', on: d(2023, 11, 14)),
            withdrawal('wg', 'ghost', on: d(2023, 11, 14)),
            // Other contracts are ignored.
            withdrawal('wo', 'pw', on: d(2023, 11, 14), contractId: 'c2'),
          ],
        );
        final w = entry(tl, 'wd');
        expect(w.kind, TimelineEntryKind.promiseWithdrawn);
        expect(w.linkedId, 'pw');
        expect(w.amount, rs(2000));
        expect(w.note, 'Borrower paid elsewhere');
        expect((w.effect! as PromiseEffect).outcome, PromiseOutcome.withdrawn);
        expect(entry(tl, 'pw').linkedId, 'wd');
        final g = entry(tl, 'wg');
        expect(g.effect, isNull);
        expect(g.amount, isNull);
        expect(tl.entryById('wo'), isNull);
      },
    );
  });

  group('attachments', () {
    test('loan and its transactions only; added and removed', () {
      final txs = <LedgerTransaction>[
        tx('c1', rs(10000), d(2023, 10, 31), id: 'p1'),
      ];
      final removedAt = ist(d(2023, 11, 3));
      final tl = upfrontTimeline(
        c,
        txs,
        today,
        attachments: <Attachment>[
          att('a1', createdAt: ist(d(2023, 11, 1), 1)),
          att(
            'a2',
            parent: AttachmentParentKind.transaction,
            parentId: 'p1',
            removed: true,
            removedAt: removedAt,
          ),
          // Transaction parent without contractId: matched by tx id.
          att(
            'a3',
            parent: AttachmentParentKind.transaction,
            parentId: 'p1',
            contractId: null,
          ),
          // Removed while offline (no server time yet): dated today.
          att('a4', removed: true),
          att(
            'b1',
            parent: AttachmentParentKind.borrower,
            parentId: 'b-c1',
            contractId: null,
          ),
          att('x1', parentId: 'c2', contractId: 'c2'),
          att(
            'x2',
            parent: AttachmentParentKind.transaction,
            parentId: 'zz',
            contractId: 'c2',
          ),
        ],
      );
      final a1 = entry(tl, 'a1');
      expect(a1.kind, TimelineEntryKind.attachmentAdded);
      expect(a1.recordedAt, ist(d(2023, 11, 1), 1));
      expect(a1.actorName, 'Suresh');
      expect(a1.note, 'Receipt');
      final fx1 = a1.effect! as AttachmentEffect;
      expect(fx1.fileName, 'a1.jpg');
      expect(fx1.kind, AttachmentKind.image);
      expect(fx1.caption, 'Receipt');
      expect(fx1.txId, isNull);
      expect(fx1.removeReason, isNull);

      final a2 = entry(tl, 'a2');
      expect((a2.effect! as AttachmentEffect).txId, 'p1');
      expect(a2.linkedId, 'removed:a2');
      final r2 = entry(tl, 'removed:a2');
      expect(r2.kind, TimelineEntryKind.attachmentRemoved);
      expect(r2.date, d(2023, 11, 3));
      expect(r2.recordedAt, removedAt);
      expect(r2.actorName, 'Kani');
      expect(r2.linkedId, 'a2');
      expect((r2.effect! as AttachmentEffect).removeReason, 'Wrong file');

      expect(tl.entryById('a3'), isNotNull);
      final r4 = entry(tl, 'removed:a4');
      expect(r4.date, today);
      expect(r4.recordedAt, isNull);
      expect(tl.entryById('b1'), isNull);
      expect(tl.entryById('x1'), isNull);
      expect(tl.entryById('x2'), isNull);
      expect(tl.balanceSeries.markers.length, 1);
    });
  });

  group('interest', () {
    final ic = interestLoan();
    final idisb = itx('d', 10000, day(2026, 11, 30), type: TxType.disbursement);
    ContractEvent capitalise(String id, CivilDate on) => iev(
      id,
      ContractEventType.interestCapitalise,
      noonIst(on),
      period: day(2026, 12, 21),
    );

    test('payments split, capitalise ₹9,800 → ₹9,996, rate change', () {
      final txs = <LedgerTransaction>[idisb, ...referencePayments()];
      final events = <ContractEvent>[
        capitalise('k', day(2026, 12, 23)),
        iev(
          'rc',
          ContractEventType.rateChange,
          noonIst(day(2026, 12, 24)),
          from: day(2027, 1, 4),
          before: 200,
          after: 150,
          note: 'Good payer',
        ),
      ];
      final now = day(2026, 12, 29);
      final tl = interestTimeline(ic, txs, now, events);
      expect(kinds(tl), <TimelineEntryKind>[
        TimelineEntryKind.payment,
        TimelineEntryKind.rateChange,
        TimelineEntryKind.interestCapitalised,
        TimelineEntryKind.payment,
        TimelineEntryKind.payment,
        TimelineEntryKind.loanCreated,
      ]);
      final terms = entry(tl, 'created:c1').effect! as LoanTermsEffect;
      expect(terms.kind, ContractKind.interest);
      expect(terms.rateBps, 200);
      expect(terms.repaymentStyle, RepaymentStyle.openEnded);

      final p2 = entry(tl, 'p2').effect! as InterestSplitEffect;
      expect(p2.isWaiver, isFalse);
      expect(p2.interest, r(200));
      expect(p2.principal, r(200));
      expect(p2.deferred, Money.zero);
      expect(p2.excess, Money.zero);
      expect(p2.principalBefore, r(10000));
      expect(p2.principalAfter, r(9800));

      final k = entry(tl, 'k');
      expect(k.actorName, 'Kani');
      expect(k.note, 'Negotiated');
      expect(k.date, day(2026, 12, 23));
      final kfx = k.effect! as PeriodActionEffect;
      expect(kfx.periodDueDate, day(2026, 12, 21));
      expect(kfx.amount, r(196));
      expect(kfx.principalBefore, r(9800));
      expect(kfx.principalAfter, r(9996));
      expect(k.affectsBalance, isTrue);

      final rc = entry(tl, 'rc').effect! as RateChangeEffect;
      expect(rc.rateBpsBefore, 200);
      expect(rc.rateBpsAfter, 150);
      expect(rc.effectiveFrom, day(2027, 1, 4));
      expect(entry(tl, 'rc').affectsBalance, isFalse);
      expect(entry(tl, 'rc').balanceAfter, r(9996));

      final p4 = entry(tl, 'p4').effect! as InterestSplitEffect;
      expect(p4.interest, r(200));
      expect(p4.principal, r(300));
      expect(p4.principalAfter, r(9696));

      final s = tl.balanceSeries;
      expect(s.measure, BalanceMeasure.principal);
      expect(
        s.points.map((BalancePoint p) => p.balance.paise ~/ 100).toList(),
        <int>[10000, 10000, 9800, 9996, 9996, 9696, 9696],
      );
      expect(s.points.last.date, now);
      final ip = replay(ic, txs, now, events);
      expect(s.end, ip.principalOutstanding);
      expect(
        s.markers.map((BalanceMarker m) => m.kind).toList(),
        <BalanceMarkerKind>[
          BalanceMarkerKind.payment,
          BalanceMarkerKind.payment,
          BalanceMarkerKind.capitalise,
          BalanceMarkerKind.rateChange,
          BalanceMarkerKind.payment,
        ],
      );
    });

    test('waive and defer amounts; an action on no period has no effect', () {
      final txs = referencePayments(withLast: false);
      final events = <ContractEvent>[
        iev(
          'w',
          ContractEventType.interestWaive,
          noonIst(day(2026, 12, 22)),
          period: day(2026, 12, 21),
        ),
        iev(
          'df',
          ContractEventType.interestDefer,
          noonIst(day(2026, 12, 29)),
          period: day(2026, 12, 28),
        ),
        iev(
          'nope',
          ContractEventType.interestWaive,
          noonIst(day(2026, 12, 29)),
          period: day(2027, 6, 7),
        ),
        // Malformed rate change: no effect.
        iev('bad', ContractEventType.rateChange, noonIst(day(2026, 12, 29))),
        // Another loan's event is ignored.
        iev(
          'zz',
          ContractEventType.interestWaive,
          noonIst(day(2026, 12, 29)),
          period: day(2026, 12, 21),
          contractId: 'c2',
        ),
      ];
      final tl = interestTimeline(ic, txs, day(2026, 12, 30), events);
      final w = entry(tl, 'w');
      expect(w.kind, TimelineEntryKind.interestWaived);
      final wfx = w.effect! as PeriodActionEffect;
      expect(wfx.amount, r(196));
      expect(wfx.principalBefore, isNull);
      expect(wfx.principalAfter, isNull);
      expect(w.affectsBalance, isFalse);
      final df = entry(tl, 'df');
      expect(df.kind, TimelineEntryKind.interestDeferred);
      expect((df.effect! as PeriodActionEffect).amount, r(196));
      expect(entry(tl, 'nope').effect, isNull);
      expect(entry(tl, 'bad').effect, isNull);
      expect(tl.entryById('zz'), isNull);
      expect(tl.balanceSeries.end, r(9800));
    });

    test('undo: the original is marked Undone and keeps its effect', () {
      final txs = referencePayments(withLast: false);
      final events = <ContractEvent>[
        capitalise('k', day(2026, 12, 23)),
        iev(
          'kr',
          ContractEventType.eventReversal,
          noonIst(day(2026, 12, 24)),
          reverses: 'k',
        ),
        iev(
          'orphan',
          ContractEventType.eventReversal,
          noonIst(day(2026, 12, 24)),
          reverses: 'never-synced',
        ),
      ];
      final now = day(2026, 12, 26);
      final tl = interestTimeline(ic, txs, now, events);
      final k = entry(tl, 'k');
      expect(k.undone, isTrue);
      expect(k.linkedId, 'kr');
      expect(k.affectsBalance, isFalse);
      final kfx = k.effect! as PeriodActionEffect;
      expect(kfx.amount, r(196));
      expect(kfx.principalBefore, r(9800));
      expect(kfx.principalAfter, r(9996));
      final kr = entry(tl, 'kr');
      expect(kr.kind, TimelineEntryKind.eventUndone);
      expect(kr.linkedId, 'k');
      expect(
        (kr.effect! as UndoEffect).undoneType,
        ContractEventType.interestCapitalise,
      );
      expect(entry(tl, 'orphan').effect, isNull);
      expect(entry(tl, 'orphan').linkedId, 'never-synced');
      expect(tl.balanceSeries.end, r(9800));
      expect(
        tl.balanceSeries.end,
        replay(ic, txs, now, events).principalOutstanding,
      );
    });

    test('reversed payment keeps its split; the reversal moves nothing', () {
      final txs = <LedgerTransaction>[
        ...referencePayments(withLast: false),
        itx(
          'rv',
          400,
          day(2026, 12, 15),
          type: TxType.reversal,
          reverses: 'p2',
        ),
      ];
      final now = day(2026, 12, 16);
      final tl = interestTimeline(ic, txs, now);
      final p2 = entry(tl, 'p2');
      expect(p2.reversed, isTrue);
      expect(p2.linkedId, 'rv');
      expect(p2.affectsBalance, isFalse);
      final fx = p2.effect! as InterestSplitEffect;
      expect(fx.interest, r(200));
      expect(fx.principal, r(200));
      expect(fx.principalAfter, r(9800));
      final rv = entry(tl, 'rv');
      expect(rv.effect, isNull);
      expect(rv.affectsBalance, isFalse);
      expect(rv.linkedId, 'p2');
      expect(tl.balanceSeries.end, r(10000));
      expect(
        tl.balanceSeries.markers.map((BalanceMarker m) => m.kind),
        contains(BalanceMarkerKind.reversal),
      );
    });

    test('payoff with a waiver closes the loan; the series stops there', () {
      final paid = referencePayments(withLast: false);
      final on = day(2026, 12, 15);
      final payoff = replay(ic, paid, on).payoff(on);
      final txs = <LedgerTransaction>[
        ...paid,
        itx('cash', 0, on, paise: payoff.paise - 10000),
        itx('wv', 100, on, type: TxType.waiver),
      ];
      final now = day(2026, 12, 20);
      final tl = interestTimeline(ic, txs, now);
      final wv = entry(tl, 'wv').effect! as InterestSplitEffect;
      expect(wv.isWaiver, isTrue);
      expect(wv.principalAfter, Money.zero);
      final closed = entry(tl, 'closed:c1');
      expect(closed.date, on);
      expect(tl.entries.first.id, 'closed:c1');
      expect(tl.balanceSeries.end, Money.zero);
      expect(tl.balanceSeries.points.last.date, on);
    });

    test('back-dated payment: replay order on its paid date', () {
      final txs = <LedgerTransaction>[
        ...referencePayments(withLast: false),
        // Paid 7 Dec, recorded on 15 Dec.
        itx('late', 300, day(2026, 12, 7), at: noonIst(day(2026, 12, 15))),
      ];
      final now = day(2026, 12, 16);
      final tl = interestTimeline(ic, txs, now);
      final ids = tl.entries.map((TimelineEntry e) => e.id).toList();
      expect(ids, <String>['p2', 'late', 'p1', 'created:c1']);
      final late = entry(tl, 'late').effect! as InterestSplitEffect;
      // 7 Dec interest was paid by p1: all of it is principal.
      expect(late.interest, Money.zero);
      expect(late.principal, r(300));
      expect(late.principalBefore, r(10000));
      expect(late.principalAfter, r(9700));
      expect(entry(tl, 'late').date, day(2026, 12, 7));
      expect(tl.balanceSeries.end, replay(ic, txs, now).principalOutstanding);
    });

    test('works from a projection without the interest replay', () {
      final txs = referencePayments(withLast: false);
      final now = day(2026, 12, 16);
      final tl = buildLoanTimeline(
        contract: ic,
        installments: const <Installment>[],
        transactions: txs,
        projection: projectContract(
          contract: ic,
          installments: const <Installment>[],
          transactions: txs,
          today: now,
        ),
        today: now,
      );
      expect(tl.balanceSeries.end, r(9800));
      expect(entry(tl, 'p2').effect, isA<InterestSplitEffect>());
    });
  });

  group('down-sampling', () {
    test('a 180-payment daily loan keeps first/last of each day + markers', () {
      final dc = makeContract(
        frequency: Frequency.daily,
        weekday: null,
        installment: rs(1000),
        firstDue: d(2023, 10, 25),
      );
      final txs = <LedgerTransaction>[];
      for (var k = 0; k < 60; k++) {
        final on = d(2023, 10, 25).addDays(k);
        for (var j = 0; j < 3; j++) {
          txs.add(at(tx('c1', rs(100), on, id: 'p$k-$j'), ist(on, j * 60)));
        }
      }
      final mid = d(2023, 10, 25).addDays(9);
      // A reversal between the day's payments: pinned.
      txs.add(
        at(
          tx(
            'c1',
            rs(100),
            mid,
            type: TxType.reversal,
            id: 'rev',
            reversesTxId: 'p9-0',
          ),
          ist(mid, 30),
        ),
      );
      final now = d(2023, 12, 31);
      final tl = upfrontTimeline(dc, txs, now);
      final s = tl.balanceSeries;
      expect(s.downSampled, isTrue);
      // start + 60 × (first, last) + the pinned reversal + today.
      expect(s.points.length, 1 + 120 + 1 + 1);
      expect(s.points.map((BalancePoint p) => p.entryId), contains('rev'));
      expect(s.points.map((BalancePoint p) => p.entryId), contains('p9-0'));
      expect(s.points.map((BalancePoint p) => p.entryId), contains('p9-2'));
      expect(
        s.points.map((BalancePoint p) => p.entryId),
        isNot(contains('p9-1')),
      );
      expect(
        s.points.map((BalancePoint p) => p.entryId),
        isNot(contains('p3-1')),
      );
      // Every marker is kept in the marker list.
      expect(s.markers.length, 181);
      expect(s.end, project(dc, txs, now).outstanding);
      expect(s.points.last.date, now);
    });
  });

  test('markerKindFor maps exactly the G-1 kinds', () {
    const expected = <TimelineEntryKind, BalanceMarkerKind>{
      TimelineEntryKind.payment: BalanceMarkerKind.payment,
      TimelineEntryKind.reversal: BalanceMarkerKind.reversal,
      TimelineEntryKind.waiver: BalanceMarkerKind.waiver,
      TimelineEntryKind.interestCapitalised: BalanceMarkerKind.capitalise,
      TimelineEntryKind.rateChange: BalanceMarkerKind.rateChange,
      TimelineEntryKind.promiseRecorded: BalanceMarkerKind.promiseRecorded,
      TimelineEntryKind.promiseKept: BalanceMarkerKind.promiseKept,
      TimelineEntryKind.promiseBroken: BalanceMarkerKind.promiseBroken,
      TimelineEntryKind.rolloverIn: BalanceMarkerKind.rollover,
      TimelineEntryKind.rolloverOut: BalanceMarkerKind.rollover,
    };
    for (final k in TimelineEntryKind.values) {
      expect(markerKindFor(k), expected[k], reason: k.name);
    }
    const e = TimelineEntry(
      id: 'x',
      kind: TimelineEntryKind.waiver,
      date: CivilDate(2023, 1, 1),
      balanceAfter: Money.zero,
    );
    expect(e.marker, BalanceMarkerKind.waiver);
  });
}
