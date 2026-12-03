import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/overdue_tracker.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_builder.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';

import 'report_fixtures.dart';

ReportModel build(
  ReportData data, {
  Set<ReportSection> sections = ReportSection.defaults,
  Map<String, String> names = const <String, String>{},
  OverdueSnapshot? overdue,
}) => buildReport(
  data: data,
  range: november,
  sections: sections,
  meta: testMeta,
  namesByUid: names,
  overdue: overdue,
);

ReportData txOnly(List<LedgerTransaction> txs) => ReportData(
  transactions: txs,
  createdContracts: const <Contract>[],
  cancelledContracts: const <Contract>[],
);

const nov5 = CivilDate(2026, 11, 5);
const nov6 = CivilDate(2026, 11, 6);

void main() {
  group('empty report', () {
    test('zero totals, all three modes listed, no rows', () {
      final m = build(txOnly(const <LedgerTransaction>[]));
      expect(m.summary.loansCreated, 0);
      expect(m.summary.disbursed, Money.zero);
      expect(m.summary.collected, Money.zero);
      expect(m.summary.rolloverCount, 0);
      expect(m.summary.cancelledCount, 0);
      expect(
        m.collectionsByMode.map((ModeTotal t) => t.mode).toList(),
        <PaymentMode?>[PaymentMode.cash, PaymentMode.upi, PaymentMode.bank],
      );
      expect(m.collectionsByDay, isEmpty);
      expect(m.collectionItems, isEmpty);
      expect(m.complete, isTrue);
      expect(m.overdue, isNull);
      expect(m.meta.companyName, 'Sri Lakshmi Finance');
    });

    test('summary is always included even if not requested', () {
      final m = build(
        txOnly(const <LedgerTransaction>[]),
        sections: <ReportSection>{ReportSection.rollovers},
      );
      expect(m.includes(ReportSection.summary), isTrue);
      expect(m.includes(ReportSection.rollovers), isTrue);
      expect(m.includes(ReportSection.loansCreated), isFalse);
    });

    test('carries the incomplete flag', () {
      final m = build(
        const ReportData(
          transactions: <LedgerTransaction>[],
          createdContracts: <Contract>[],
          cancelledContracts: <Contract>[],
          complete: false,
        ),
      );
      expect(m.complete, isFalse);
    });
  });

  group('collections', () {
    test('payments minus reversals, grouped by mode (reversals copy it)', () {
      final m = build(
        txOnly(<LedgerTransaction>[
          tx(
            'p1',
            type: TxType.payment,
            amount: 110200,
            on: nov5,
            mode: PaymentMode.cash,
          ),
          tx(
            'p2',
            type: TxType.payment,
            amount: 61250,
            on: nov5,
            mode: PaymentMode.upi,
          ),
          tx(
            'p3',
            type: TxType.payment,
            amount: 200000,
            on: nov6,
            mode: PaymentMode.cash,
          ),
          tx(
            'r1',
            type: TxType.reversal,
            amount: 200000,
            on: nov6,
            mode: PaymentMode.cash,
            reverses: 'p3',
          ),
        ]),
      );
      final cash = m.collectionsByMode.first;
      expect(cash.mode, PaymentMode.cash);
      expect(cash.paymentCount, 2);
      expect(cash.reversalCount, 1);
      expect(cash.gross, const Money(310200));
      expect(cash.reversed, const Money(200000));
      expect(cash.net, const Money(110200));
      expect(cash.label, 'Cash');
      expect(m.collectionsByMode[1].net, const Money(61250));
      expect(m.collectionsByMode[2].net, Money.zero);
      expect(m.summary.collected, const Money(171450));
      expect(m.summary.paymentCount, 3);
      expect(m.summary.reversed, const Money(200000));
      expect(m.summary.reversalCount, 1);
    });

    test('a reversal of a payment outside the range still nets (mode set)', () {
      final m = build(
        txOnly(<LedgerTransaction>[
          tx(
            'r1',
            type: TxType.reversal,
            amount: 5000,
            on: nov5,
            mode: PaymentMode.bank,
            reverses: 'old-payment',
          ),
        ]),
      );
      expect(m.summary.collected, const Money(-5000));
      expect(m.collectionsByMode[2].reversed, const Money(5000));
    });

    test('settlements and waivers are not cash; waivers listed separately', () {
      final m = build(
        txOnly(<LedgerTransaction>[
          tx(
            's1',
            type: TxType.rolloverSettlement,
            amount: 900000,
            on: nov5,
            related: 'c2',
          ),
          tx('w1', type: TxType.waiver, amount: 30000, on: nov5),
          tx('w2', type: TxType.waiver, amount: 10000, on: nov6),
          // Reversal of a known waiver, and one of an unknown original with
          // no mode (also a waiver reversal): neither is cash.
          tx(
            'rw1',
            type: TxType.reversal,
            amount: 10000,
            on: nov6,
            reverses: 'w2',
          ),
          tx(
            'rw2',
            type: TxType.reversal,
            amount: 2000,
            on: nov6,
            reverses: 'old-waiver',
          ),
          // Reversal of a known settlement: not cash, not a waiver.
          tx(
            'rs1',
            type: TxType.reversal,
            amount: 900000,
            on: nov6,
            reverses: 's1',
          ),
          tx('d1', type: TxType.disbursement, amount: 4500000, on: nov5),
          tx('x1', type: TxType.reschedule, amount: 0, on: nov5),
        ]),
      );
      expect(m.summary.collected, Money.zero);
      expect(m.collectionItems, isEmpty);
      expect(m.summary.waived, const Money(28000));
      expect(
        m.waivers.map((WaiverRow w) => w.amount.paise).toList(),
        // Chronological (tx_order): same-day reversals sort before the
        // waiver itself.
        <int>[30000, -10000, -2000, 10000],
      );
    });

    test('onboarding cash dated in range is included and counted apart', () {
      final m = build(
        txOnly(<LedgerTransaction>[
          tx(
            'p1',
            type: TxType.payment,
            amount: 50000,
            on: nov5,
            mode: PaymentMode.cash,
            origin: TxOrigin.onboarding,
          ),
          tx(
            'p2',
            type: TxType.payment,
            amount: 20000,
            on: nov5,
            mode: PaymentMode.cash,
          ),
          tx(
            'r1',
            type: TxType.reversal,
            amount: 10000,
            on: nov6,
            mode: PaymentMode.cash,
            reverses: 'p1',
            origin: TxOrigin.onboarding,
          ),
        ]),
      );
      expect(m.summary.collected, const Money(60000));
      expect(m.summary.onboardingCash, const Money(40000));
      expect(
        m.collectionItems.where((CollectionItem i) => i.onboarding),
        hasLength(2),
      );
    });

    test('by day: one row per IST day, sorted, net of reversals', () {
      final m = build(
        txOnly(<LedgerTransaction>[
          tx(
            'p3',
            type: TxType.payment,
            amount: 300,
            on: nov6,
            mode: PaymentMode.upi,
          ),
          tx(
            'p1',
            type: TxType.payment,
            amount: 100,
            on: nov5,
            mode: PaymentMode.cash,
          ),
          tx(
            'p2',
            type: TxType.payment,
            amount: 200,
            on: nov5,
            mode: PaymentMode.cash,
          ),
          tx(
            'r1',
            type: TxType.reversal,
            amount: 100,
            on: nov6,
            mode: PaymentMode.cash,
            reverses: 'p1',
          ),
        ]),
      );
      expect(m.collectionsByDay, hasLength(2));
      expect(m.collectionsByDay[0].date, nov5);
      expect(m.collectionsByDay[0].paymentCount, 2);
      expect(m.collectionsByDay[0].net, const Money(300));
      expect(m.collectionsByDay[1].gross, const Money(300));
      expect(m.collectionsByDay[1].reversed, const Money(100));
      expect(m.collectionsByDay[1].net, const Money(200));
      // Itemised, chronological, reversals signed negative.
      expect(
        m.collectionItems.map((CollectionItem i) => i.amount.paise).toList(),
        <int>[100, 200, 300, -100],
      );
      expect(m.collectionItems.last.kind, CollectionItemKind.reversal);
      expect(m.collectionItems.last.kind.label, 'Reversal');
      expect(m.collectionItems.first.kind.label, 'Payment');
    });

    test('an entry without a mode gets its own "Not recorded" row', () {
      final m = build(
        txOnly(<LedgerTransaction>[
          tx('p1', type: TxType.payment, amount: 700, on: nov5),
          tx(
            'r1',
            type: TxType.reversal,
            amount: 200,
            on: nov5,
            reverses: 'p1',
          ),
        ]),
      );
      final last = m.collectionsByMode.last;
      expect(last.mode, isNull);
      expect(last.label, 'Not recorded');
      expect(last.net, const Money(500));
    });

    test('entries outside the range and duplicate ids are ignored', () {
      final m = build(
        txOnly(<LedgerTransaction>[
          tx(
            'p1',
            type: TxType.payment,
            amount: 100,
            on: nov5,
            mode: PaymentMode.cash,
          ),
          tx(
            'p1',
            type: TxType.payment,
            amount: 100,
            on: nov5,
            mode: PaymentMode.cash,
          ),
          tx(
            'p2',
            type: TxType.payment,
            amount: 999,
            on: const CivilDate(2026, 12, 1),
            mode: PaymentMode.cash,
          ),
        ]),
      );
      expect(m.summary.collected, const Money(100));
    });

    test('cancelled loans still count in collections (they net to zero)', () {
      final m = build(
        ReportData(
          transactions: <LedgerTransaction>[
            tx(
              'p1',
              type: TxType.payment,
              amount: 100,
              on: nov5,
              mode: PaymentMode.cash,
              contractId: 'cx',
            ),
            tx(
              'r1',
              type: TxType.reversal,
              amount: 100,
              on: nov6,
              mode: PaymentMode.cash,
              reverses: 'p1',
              contractId: 'cx',
            ),
          ],
          createdContracts: const <Contract>[],
          cancelledContracts: <Contract>[
            contract(
              'cx',
              status: ContractStatus.cancelled,
              closedAt: noonIst(nov6),
              cancelledReason: 'Mistake',
              cancelledByName: 'Anita',
            ),
          ],
        ),
      );
      expect(m.summary.paymentCount, 1);
      expect(m.summary.collected, Money.zero);
    });
  });

  group('disbursements', () {
    test('Σ disbursements in range, cancelled loans excluded', () {
      final m = build(
        ReportData(
          transactions: <LedgerTransaction>[
            tx(
              'd1',
              type: TxType.disbursement,
              amount: 4500000,
              on: nov5,
              contractId: 'c1',
              loanNo: 24,
            ),
            tx(
              'd2',
              type: TxType.disbursement,
              amount: 8000000,
              on: nov6,
              contractId: 'c2',
              loanNo: 26,
              borrower: 'Kavitha Rani',
              origin: TxOrigin.onboarding,
            ),
            tx(
              'd3',
              type: TxType.disbursement,
              amount: 2000000,
              on: nov6,
              contractId: 'cx',
              loanNo: 31,
            ),
          ],
          createdContracts: const <Contract>[],
          cancelledContracts: <Contract>[
            contract(
              'cx',
              loanNo: 31,
              status: ContractStatus.cancelled,
              closedAt: noonIst(nov6),
              cancelledReason: 'Duplicate',
              cancelledByName: 'Anita',
            ),
          ],
        ),
      );
      expect(m.summary.disbursed, const Money(12500000));
      expect(m.summary.disbursementCount, 2);
      expect(m.disbursements.map((DisbursementRow d) => d.loanNo), <int>[
        24,
        26,
      ]);
      expect(m.disbursements[1].kind, ReportLoanKind.onboarded);
      expect(m.disbursements[0].kind, ReportLoanKind.standard);
      expect(m.disbursements[0].recordedBy, 'Kani');
    });

    test('an onboarded loan counts on its original date, not entry date', () {
      final entered = noonIst(nov5);
      final m = build(
        ReportData(
          // Its disbursement is dated in September: Q1 for November does
          // not return it.
          transactions: const <LedgerTransaction>[],
          createdContracts: <Contract>[
            contract(
              'c9',
              loanNo: 9,
              origin: ContractOrigin.onboarded,
              disbursedOn: const CivilDate(2026, 9, 1),
              createdAt: entered,
            ),
          ],
          cancelledContracts: const <Contract>[],
        ),
      );
      expect(m.summary.disbursed, Money.zero);
      expect(m.summary.onboardedLoans, 1);
      expect(m.loansCreated.single.kind, ReportLoanKind.onboarded);
      expect(m.loansCreated.single.date, nov5);
      expect(m.loansCreated.single.disbursedOn, const CivilDate(2026, 9, 1));
    });
  });

  group('loans created', () {
    test(
      'split new / onboarded / rollover; cancelled flagged, not counted',
      () {
        final m = build(
          ReportData(
            transactions: const <LedgerTransaction>[],
            createdContracts: <Contract>[
              contract(
                'c3',
                loanNo: 3,
                rolledOverFrom: 'c0',
                disbursedOn: nov6,
              ),
              contract('c1', loanNo: 1, createdBy: 'u-kani'),
              contract(
                'c2',
                loanNo: 2,
                origin: ContractOrigin.onboarded,
                createdBy: 'u-raj',
              ),
              contract(
                'cx',
                loanNo: 4,
                status: ContractStatus.cancelled,
                createdBy: 'u-gone',
              ),
              // Entered on 1 Dec IST (18:30 UTC on 30 Nov): outside.
              contract(
                'late',
                loanNo: 5,
                createdAt: DateTime.utc(2026, 11, 30, 18, 30),
              ),
            ],
            cancelledContracts: const <Contract>[],
          ),
          names: const <String, String>{'u-kani': 'Kani', 'u-raj': 'Rajesh'},
        );
        expect(m.summary.loansCreated, 3);
        expect(m.summary.newLoans, 1);
        expect(m.summary.onboardedLoans, 1);
        expect(m.summary.rolloverLoans, 1);
        expect(m.summary.cancelledCreated, 1);
        expect(m.loansCreated.map((CreatedLoanRow r) => r.loanNo), <int>[
          1,
          2,
          4,
          3,
        ]);
        expect(m.loansCreated[0].createdBy, 'Kani');
        expect(m.loansCreated[1].createdBy, 'Rajesh');
        expect(m.loansCreated[2].createdBy, '—');
        expect(m.loansCreated[2].cancelled, isTrue);
        expect(m.loansCreated[3].kind, ReportLoanKind.rollover);
        expect(m.loansCreated[0].netDisbursed, const Money(4500000));
        expect(m.loansCreated[0].upfront, const Money(500000));
        expect(m.loansCreated[0].sanctioned, const Money(5000000));
        expect(m.loansCreated[0].borrowerName, 'Meena S.');
        expect(ReportLoanKind.standard.label, 'New');
        expect(ReportLoanKind.onboarded.label, 'Onboarded');
        expect(ReportLoanKind.rollover.label, 'Rollover');
      },
    );

    test('creator name falls back to the disbursement recorder', () {
      final m = build(
        ReportData(
          transactions: <LedgerTransaction>[
            tx(
              'd1',
              type: TxType.disbursement,
              amount: 4500000,
              on: nov5,
              by: 'Rajesh',
            ),
          ],
          createdContracts: <Contract>[contract('c1', createdBy: 'u-x')],
          cancelledContracts: const <Contract>[],
        ),
      );
      expect(m.loansCreated.single.createdBy, 'Rajesh');
    });
  });

  group('rollovers', () {
    test('old #, new #, settled and net cash', () {
      final m = build(
        ReportData(
          transactions: <LedgerTransaction>[
            tx(
              's1',
              type: TxType.rolloverSettlement,
              amount: 2400000,
              on: nov5,
              contractId: 'old1',
              loanNo: 7,
              related: 'new1',
            ),
            tx(
              'd1',
              type: TxType.disbursement,
              amount: 600000,
              on: nov5,
              contractId: 'new1',
              loanNo: 30,
              related: 'old1',
            ),
            // New loan with no cash (net ≤ 0): no disbursement; its number
            // comes from the created contracts.
            tx(
              's2',
              type: TxType.rolloverSettlement,
              amount: 2400000,
              on: nov6,
              contractId: 'old2',
              loanNo: 8,
              related: 'new2',
            ),
            // New loan not among the rows read at all.
            tx(
              's3',
              type: TxType.rolloverSettlement,
              amount: 100,
              on: nov6,
              contractId: 'old3',
              loanNo: 9,
              related: 'gone',
            ),
            // A settlement without a link.
            tx(
              's4',
              type: TxType.rolloverSettlement,
              amount: 50,
              on: nov6,
              contractId: 'old4',
              loanNo: 10,
            ),
          ],
          createdContracts: <Contract>[
            contract(
              'new2',
              loanNo: 31,
              sanctioned: 2400000,
              upfront: 0,
              rolledOverFrom: 'old2',
              disbursedOn: nov6,
            ),
          ],
          cancelledContracts: const <Contract>[],
        ),
      );
      expect(m.summary.rolloverCount, 4);
      expect(m.summary.rolloverSettled, const Money(4800150));
      expect(m.summary.rolloverNetCash, const Money(600000));
      expect(m.rollovers[0].oldLoanNo, 7);
      expect(m.rollovers[0].newLoanNo, 30);
      expect(m.rollovers[0].netCash, const Money(600000));
      expect(m.rollovers[1].newLoanNo, 31);
      expect(m.rollovers[1].netCash, Money.zero);
      expect(m.rollovers[2].newLoanNo, isNull);
      expect(m.rollovers[3].newLoanNo, isNull);
      expect(m.rollovers[0].recordedBy, 'Kani');
      expect(m.disbursements.single.kind, ReportLoanKind.rollover);
    });
  });

  group('cancelled', () {
    test('cancelled in range with reason, who and date', () {
      final m = build(
        ReportData(
          transactions: const <LedgerTransaction>[],
          createdContracts: const <Contract>[],
          cancelledContracts: <Contract>[
            contract(
              'c2',
              loanNo: 32,
              status: ContractStatus.cancelled,
              closedAt: noonIst(nov6),
              cancelledReason: 'Wrong borrower',
              cancelledByName: 'Anita',
              origin: ContractOrigin.onboarded,
            ),
            contract(
              'c1',
              loanNo: 31,
              status: ContractStatus.cancelled,
              closedAt: noonIst(nov5),
              cancelledReason: 'Duplicate entry',
              cancelledByName: 'Kani',
            ),
            // Cancelled in October: outside.
            contract(
              'c0',
              loanNo: 30,
              status: ContractStatus.cancelled,
              closedAt: noonIst(const CivilDate(2026, 10, 31)),
              cancelledReason: 'Old',
              cancelledByName: 'Kani',
            ),
            // Legacy doc without closedAt / reason / name: dated by
            // updatedAt, placeholders shown.
            contract(
              'c3',
              loanNo: 33,
              status: ContractStatus.cancelled,
              createdAt: noonIst(nov6),
            ),
          ],
        ),
      );
      expect(m.summary.cancelledCount, 3);
      expect(m.cancelled.map((CancelledRow r) => r.loanNo), <int>[31, 32, 33]);
      expect(m.cancelled[0].reason, 'Duplicate entry');
      expect(m.cancelled[0].cancelledBy, 'Kani');
      expect(m.cancelled[0].date, nov5);
      expect(m.cancelled[0].sanctioned, const Money(5000000));
      expect(m.cancelled[1].onboarded, isTrue);
      expect(m.cancelled[2].reason, '—');
      expect(m.cancelled[2].cancelledBy, '—');
    });
  });

  group('overdue snapshot', () {
    const snapshot = OverdueSnapshot(
      asOf: CivilDate(2026, 11, 30),
      loans: <OverdueLoan>[
        OverdueLoan(
          contractId: 'c1',
          borrowerId: 'b1',
          borrowerName: 'Meena S.',
          borrowerPhoneE164: '+919845012890',
          loanNo: 24,
          frequency: Frequency.weekly,
          amount: Money(500000),
          daysOverdue: 9,
          oldestDueDate: CivilDate(2026, 11, 21),
          installmentCount: 2,
        ),
      ],
    );

    test('kept only when the section is on', () {
      expect(
        build(txOnly(const <LedgerTransaction>[]), overdue: snapshot).overdue,
        isNull,
      );
      final on = build(
        txOnly(const <LedgerTransaction>[]),
        sections: <ReportSection>{
          ...ReportSection.defaults,
          ReportSection.overdue,
        },
        overdue: snapshot,
      );
      expect(on.overdue!.total, const Money(500000));
      expect(on.overdue!.asOf, const CivilDate(2026, 11, 30));
    });
  });

  test('withMeta swaps only the meta', () {
    final m = build(
      txOnly(<LedgerTransaction>[
        tx(
          'p1',
          type: TxType.payment,
          amount: 100,
          on: nov5,
          mode: PaymentMode.cash,
        ),
      ]),
    );
    final later = ReportMeta(
      companyName: 'X',
      generatedBy: 'Y',
      generatedAt: DateTime(2026, 12, 1, 9),
    );
    final n = m.withMeta(later);
    expect(n.meta, same(later));
    expect(n.summary, same(m.summary));
    expect(n.collectionItems, same(m.collectionItems));
    expect(n.range, m.range);
    expect(n.sections, m.sections);
    expect(n.complete, m.complete);
    expect(n.overdue, m.overdue);
  });

  group('labels', () {
    test('section labels and defaults', () {
      expect(ReportSection.defaults, isNot(contains(ReportSection.overdue)));
      for (final s in ReportSection.values) {
        expect(s.label, isNotEmpty);
      }
      expect(ReportSection.collections.label, 'Collections by mode');
      expect(modeLabel(PaymentMode.upi), 'UPI');
      expect(modeLabel(PaymentMode.bank), 'Bank');
      expect(ReportModel.incompleteNotice, contains('may be incomplete'));
    });
  });

  group('attachment counts (Sprint 10d, Q4)', () {
    final txs = <LedgerTransaction>[
      tx(
        'p1',
        type: TxType.payment,
        amount: 1000,
        on: nov5,
        mode: PaymentMode.cash,
      ),
      tx(
        'p2',
        type: TxType.payment,
        amount: 500,
        on: nov5,
        mode: PaymentMode.upi,
      ),
      tx(
        'r1',
        type: TxType.reversal,
        amount: 1000,
        on: nov6,
        mode: PaymentMode.cash,
        reverses: 'p1',
      ),
    ];
    ReportData withFiles(List<Attachment> files) => ReportData(
      transactions: txs,
      createdContracts: const <Contract>[],
      cancelledContracts: const <Contract>[],
      transactionAttachments: files,
    );
    final files = <Attachment>[
      txAttachment('a1', txId: 'p1'),
      txAttachment('a2', txId: 'p1'),
      txAttachment('a1', txId: 'p1'), // duplicate id counts once
      txAttachment('gone', txId: 'p1', removed: true),
      txAttachment('a3', txId: 'r1'),
      txAttachment(
        'loanDoc',
        txId: 'p2',
        parentKind: AttachmentParentKind.contract,
      ),
      txAttachment('orphan', txId: 'not-in-range'),
    ];

    test('counts exclude removed, duplicates and non-transaction parents', () {
      final m = build(withFiles(files));
      final byKindAndAmount = <String, int>{
        for (final i in m.collectionItems)
          '${i.kind.name}:${i.amount.paise}': i.attachmentCount,
      };
      expect(byKindAndAmount, <String, int>{
        'payment:1000': 2,
        'payment:500': 0,
        'reversal:-1000': 1,
      });
      expect(countTransactionAttachments(files), <String, int>{
        'p1': 2,
        'r1': 1,
        'not-in-range': 1,
      });
    });

    test('a reversal counts its own files, not its original\'s', () {
      final m = build(withFiles(<Attachment>[txAttachment('a1', txId: 'p1')]));
      final reversal = m.collectionItems.singleWhere(
        (CollectionItem i) => i.kind == CollectionItemKind.reversal,
      );
      expect(reversal.attachmentCount, 0);
    });

    test('day totals sum the day\'s files', () {
      final m = build(withFiles(files));
      expect(
        <CivilDate, int>{
          for (final d in m.collectionsByDay) d.date: d.attachmentCount,
        },
        <CivilDate, int>{nov5: 2, nov6: 1},
      );
    });

    test('money totals are unchanged by attachments', () {
      final a = build(withFiles(files));
      final b = build(withFiles(const <Attachment>[]));
      expect(a.summary.collected, b.summary.collected);
      expect(a.summary.reversed, b.summary.reversed);
      expect(a.summary.paymentCount, b.summary.paymentCount);
      expect(
        a.collectionItems.map((CollectionItem i) => i.amount).toList(),
        b.collectionItems.map((CollectionItem i) => i.amount).toList(),
      );
      expect(
        a.collectionsByDay.map((DayTotal d) => d.net).toList(),
        b.collectionsByDay.map((DayTotal d) => d.net).toList(),
      );
      expect(
        b.collectionItems.every((CollectionItem i) => i.attachmentCount == 0),
        isTrue,
      );
    });
  });
}
