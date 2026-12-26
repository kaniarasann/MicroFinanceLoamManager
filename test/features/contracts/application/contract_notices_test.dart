import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/inr_format.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/application/contract_notices.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/contracts/application/interest_labels.dart';

import '../../../domain/ledger/interest_fixtures.dart' as ifx;
import '../../../domain/ledger/ledger_fixtures.dart';

// Upfront reference loan (ledger_fixtures): ₹1,00,000, ₹10,000 weekly from
// Tue 31 Oct 2023. Interest reference loan (interest_fixtures): ₹10,000 at
// 2% a week, disbursed 30 Nov 2026, first due 7 Dec 2026.

ContractView _view(
  Contract c, {
  List<LedgerTransaction> txs = const <LedgerTransaction>[],
  List<ContractEvent> events = const <ContractEvent>[],
  required CivilDate today,
}) {
  final inst = c.isInterest ? const <Installment>[] : scheduleFor(c);
  return ContractView(
    projection: projectAny(
      contract: c,
      installments: inst,
      transactions: txs,
      events: events,
      today: today,
    ),
    installments: inst,
    transactions: txs,
    events: events,
  );
}

List<ContractNotice> _notices(
  ContractView v, {
  Role role = Role.owner,
  PromiseView? promise,
  String? uid,
  Contract? rolledOverTo,
  Contract? rolledOverFrom,
  bool queuePending = false,
  bool confirmed = false,
}) => contractNoticesFor(
  v,
  role: role,
  today: d(2023, 11, 1),
  promise: promise,
  uid: uid,
  rolledOverTo: rolledOverTo,
  rolledOverFrom: rolledOverFrom,
  onboardingQueuePending: queuePending,
  transactionsConfirmed: confirmed,
);

List<ContractNoticeKind> _kinds(List<ContractNotice> n) => <ContractNoticeKind>[
  for (final x in n) x.kind,
];

LedgerTransaction _onb(String id, int rupees, CivilDate on) =>
    tx('c1', rs(rupees), on, id: id).copyWith(origin: TxOrigin.onboarding);

/// An onboarded upfront loan that expects [expected] onboarding payments
/// (₹[totalRs] in all when given).
Contract _onboarded({
  required int expected,
  int? totalRs,
  ContractStatus status = ContractStatus.active,
}) => makeContract(status: status).copyWith(
  origin: ContractOrigin.onboarded,
  onboardedPaymentCount: expected,
  onboardedTotal: totalRs == null ? null : rs(totalRs),
);

Promise _promise({
  int amountRs = 30000,
  String recordedBy = 'uid-col',
  String contractId = 'c1',
  CivilDate? recordedOn,
  CivilDate? promisedOn,
}) => Promise(
  id: 'pr-1',
  type: PromiseType.promise,
  contractId: contractId,
  borrowerId: 'b-$contractId',
  loanNo: 1,
  promisedOn: promisedOn ?? d(2023, 11, 16),
  amount: rs(amountRs),
  reasonCode: PromiseReason.notHome,
  recordedOnDate: recordedOn ?? d(2023, 11, 14),
  activityId: 'a-pr-1',
  recordedBy: recordedBy,
  recordedByName: 'Suresh',
  clientRecordedAt: DateTime.utc(2023, 11, 14, 6),
);

/// Interest loan with a single ₹10,000 disbursement.
List<LedgerTransaction> _disb() => <LedgerTransaction>[
  ifx.itx('tx-d', 10000, ifx.day(2026, 11, 30), type: TxType.disbursement),
];

final CivilDate _quiet = d(2023, 10, 30);
final CivilDate _overdueDay = d(2023, 11, 14);

void main() {
  group('no conditions', () {
    test('upfront loan before its first due date → empty', () {
      expect(_notices(_view(makeContract(), today: _quiet)), isEmpty);
    });

    test('interest loan before its first due date → empty', () {
      final v = _view(
        ifx.interestLoan(),
        txs: _disb(),
        today: ifx.day(2026, 12, 1),
      );
      expect(_notices(v), isEmpty);
    });

    test('an onboarded loan with every payment synced → empty', () {
      final v = _view(
        _onboarded(expected: 1, totalRs: 10000),
        txs: <LedgerTransaction>[_onb('o1', 10000, d(2023, 10, 31))],
        today: d(2023, 11, 1),
      );
      expect(_notices(v), isEmpty);
    });

    test('a promise view with no open promise adds nothing', () {
      final v = _view(makeContract(), today: _quiet);
      final pv = promiseViewFor(
        v.projection,
        const <Promise>[],
        const <LedgerTransaction>[],
        _quiet,
      );
      expect(_notices(v, promise: pv), isEmpty);
    });
  });

  group('table: one legacy banner condition each', () {
    // (id, build, expected kind, severity, title, other kinds present)
    final cases =
        <
          (
            String,
            List<ContractNotice> Function(),
            ContractNoticeKind,
            NoticeSeverity,
            String,
            Set<ContractNoticeKind>,
          )
        >[
          (
            'N1 rolled over to',
            () => _notices(
              _view(
                makeContract(
                  status: ContractStatus.rolledOver,
                ).copyWith(rolledOverToContractId: 'c2'),
                today: _quiet,
              ),
              rolledOverTo: makeContract(id: 'c2', loanNo: 5),
            ),
            ContractNoticeKind.rolledOverTo,
            NoticeSeverity.provenance,
            'Rolled over → Loan #05',
            <ContractNoticeKind>{},
          ),
          (
            'N2 rolled over from',
            () => _notices(
              _view(
                makeContract().copyWith(rolledOverFromContractId: 'c0'),
                today: _quiet,
              ),
              rolledOverFrom: makeContract(id: 'c0', loanNo: 3),
            ),
            ContractNoticeKind.rolledOverFrom,
            NoticeSeverity.provenance,
            'Rolled over from Loan #03',
            <ContractNoticeKind>{},
          ),
          (
            'N3 cancel unfinished',
            () => _notices(
              _view(
                _onboarded(expected: 1, status: ContractStatus.cancelled),
                txs: <LedgerTransaction>[_onb('o1', 10000, d(2023, 10, 31))],
                today: d(2023, 11, 1),
              ),
            ),
            ContractNoticeKind.cancelUnfinished,
            NoticeSeverity.terminal,
            'Cancel not finished: 1 onboarding payment is not reversed yet.',
            <ContractNoticeKind>{ContractNoticeKind.cancelled},
          ),
          (
            'N4 onboarding finishing',
            () => _notices(
              _view(
                _onboarded(expected: 3),
                txs: <LedgerTransaction>[
                  _onb('o1', 10000, d(2023, 10, 31)),
                  _onb('o2', 10000, d(2023, 11, 7)),
                ],
                today: d(2023, 11, 8),
              ),
              queuePending: true,
            ),
            ContractNoticeKind.onboardingFinishing,
            NoticeSeverity.provenance,
            'Finishing onboarding sync… 2 of 3 payments.',
            <ContractNoticeKind>{},
          ),
          (
            'N5 onboarding overshoot (count)',
            () => _notices(
              _view(
                _onboarded(expected: 1),
                txs: <LedgerTransaction>[
                  _onb('o1', 10000, d(2023, 10, 31)),
                  _onb('o2', 10000, d(2023, 11, 7)),
                ],
                today: d(2023, 11, 8),
              ),
            ),
            ContractNoticeKind.onboardingOvershoot,
            NoticeSeverity.risk,
            'Onboarding payments exceed what was onboarded by 1 payment.',
            <ContractNoticeKind>{},
          ),
          (
            'N6 onboarding incomplete',
            () => _notices(
              _view(
                _onboarded(expected: 3),
                txs: <LedgerTransaction>[
                  _onb('o1', 10000, d(2023, 10, 31)),
                  _onb('o2', 10000, d(2023, 11, 7)),
                ],
                today: d(2023, 11, 8),
              ),
            ),
            ContractNoticeKind.onboardingIncomplete,
            NoticeSeverity.risk,
            'Onboarding incomplete: 2 of 3 payments synced.',
            <ContractNoticeKind>{},
          ),
          (
            'N7 overdue',
            () => _notices(_view(makeContract(), today: _overdueDay)),
            ContractNoticeKind.overdue,
            NoticeSeverity.risk,
            '2 overdue installments · ₹20,000 · 14d late',
            <ContractNoticeKind>{},
          ),
          (
            'N8 excess',
            () => _notices(
              _view(
                makeContract(),
                txs: <LedgerTransaction>[
                  tx('c1', rs(110000), d(2023, 10, 30), id: 'p1'),
                ],
                today: d(2023, 11, 1),
              ),
            ),
            ContractNoticeKind.excess,
            NoticeSeverity.review,
            'Excess collected ₹10,000.',
            <ContractNoticeKind>{},
          ),
          (
            'N9a open promise',
            () {
              final v = _view(makeContract(), today: _overdueDay);
              return _notices(
                v,
                promise: promiseViewFor(
                  v.projection,
                  <Promise>[_promise()],
                  const <LedgerTransaction>[],
                  _overdueDay,
                ),
              );
            },
            ContractNoticeKind.openPromise,
            NoticeSeverity.promise,
            'Promised ₹30,000 for 16 Nov',
            <ContractNoticeKind>{},
          ),
          (
            'N10 cancelled',
            () => _notices(
              _view(
                makeContract(status: ContractStatus.cancelled),
                today: _quiet,
              ),
            ),
            ContractNoticeKind.cancelled,
            NoticeSeverity.info,
            'This loan is cancelled.',
            <ContractNoticeKind>{},
          ),
          (
            'I1 rolled over from (interest)',
            () => _notices(
              _view(
                ifx.interestLoan().copyWith(rolledOverFromContractId: 'c0'),
                txs: _disb(),
                today: ifx.day(2026, 12, 1),
              ),
            ),
            ContractNoticeKind.rolledOverFrom,
            NoticeSeverity.provenance,
            'Rolled over from another loan',
            <ContractNoticeKind>{},
          ),
          (
            'I2 cancelled (interest)',
            () => _notices(
              _view(
                ifx
                    .interestLoan(status: ContractStatus.cancelled)
                    .copyWith(
                      cancelledByName: 'Kani',
                      cancelledReason: 'Entered by mistake',
                    ),
                txs: _disb(),
                today: ifx.day(2026, 12, 20),
              ),
            ),
            ContractNoticeKind.cancelled,
            NoticeSeverity.info,
            'This loan is cancelled by Kani: Entered by mistake.',
            <ContractNoticeKind>{},
          ),
          (
            'I3 overdue (interest)',
            () => _notices(
              _view(
                ifx.interestLoan(),
                txs: _disb(),
                today: ifx.day(2026, 12, 9),
              ),
            ),
            ContractNoticeKind.overdue,
            NoticeSeverity.risk,
            '₹200 interest overdue · 1 period · 2d late',
            <ContractNoticeKind>{},
          ),
          (
            'I4 open promise (interest)',
            () {
              final today = ifx.day(2026, 12, 9);
              final v = _view(ifx.interestLoan(), txs: _disb(), today: today);
              return _notices(
                v,
                promise: promiseViewFor(
                  v.projection,
                  <Promise>[
                    _promise(
                      amountRs: 200,
                      recordedOn: today,
                      promisedOn: ifx.day(2026, 12, 11),
                    ),
                  ],
                  _disb(),
                  today,
                ),
              );
            },
            ContractNoticeKind.openPromise,
            NoticeSeverity.promise,
            'Promised ₹200 for 11 Dec',
            <ContractNoticeKind>{},
          ),
          (
            'I5 excess (interest, at payoff)',
            () => _notices(
              _view(
                ifx.interestLoan(),
                txs: <LedgerTransaction>[
                  ..._disb(),
                  ifx.itx('p1', 10230, ifx.day(2026, 12, 7)),
                ],
                today: ifx.day(2026, 12, 8),
              ),
            ),
            ContractNoticeKind.excess,
            NoticeSeverity.review,
            'Excess collected ₹30.',
            <ContractNoticeKind>{ContractNoticeKind.interestClosed},
          ),
          (
            'I6 interest closed',
            () => _notices(
              _view(
                ifx.interestLoan(),
                txs: <LedgerTransaction>[
                  ..._disb(),
                  ifx.itx('p1', 10200, ifx.day(2026, 12, 7)),
                ],
                today: ifx.day(2026, 12, 8),
              ),
            ),
            ContractNoticeKind.interestClosed,
            NoticeSeverity.info,
            'Loan closed on 7 Dec 2026.',
            <ContractNoticeKind>{},
          ),
          (
            'I8 deferred',
            () => _notices(
              _view(
                ifx.interestLoan(),
                txs: <LedgerTransaction>[
                  ..._disb(),
                  ifx.itx('p', 200, ifx.day(2026, 12, 14)),
                ],
                events: <ContractEvent>[
                  ifx.iev(
                    'f',
                    ContractEventType.interestDefer,
                    ifx.noonIst(ifx.day(2026, 12, 10)),
                    period: ifx.day(2026, 12, 7),
                  ),
                ],
                today: ifx.day(2026, 12, 20),
              ),
            ),
            ContractNoticeKind.deferred,
            NoticeSeverity.info,
            '₹200 interest deferred to closing.',
            <ContractNoticeKind>{},
          ),
        ];

    for (final (id, build, kind, severity, title, others) in cases) {
      test(id, () {
        final n = build();
        final hits = n.where((ContractNotice x) => x.kind == kind).toList();
        expect(hits, hasLength(1), reason: '$n');
        expect(hits.single.severity, severity);
        expect(hits.single.severity, noticeSeverityOf(kind));
        expect(hits.single.title, title);
        expect(_kinds(n).toSet(), <ContractNoticeKind>{kind, ...others});
      });
    }
  });

  group('copy and actions', () {
    test('rollover links carry the linked loan id; "another loan" while '
        'loading', () {
      final n = _notices(
        _view(
          makeContract().copyWith(
            rolledOverToContractId: 'c2',
            rolledOverFromContractId: 'c0',
          ),
          today: _quiet,
        ),
      );
      expect(n.map((ContractNotice x) => x.title), <String>[
        'Rolled over → another loan',
        'Rolled over from another loan',
      ]);
      expect(n[0].action!.type, NoticeActionType.openLinkedLoan);
      expect(n[0].action!.contractId, 'c2');
      expect(n[0].action!.label, 'View rolled-over loan');
      expect(n[1].action!.contractId, 'c0');
      expect(n[1].action!.label, 'View previous loan');
      expect(n[0].tone, NoticeTone.info);
    });

    test('cancelled body and tone', () {
      final n = _notices(
        _view(makeContract(status: ContractStatus.cancelled), today: _quiet),
      ).single;
      expect(
        n.body,
        'Nothing is due or collected on it, and it is left out of the '
        'dashboard.',
      );
      expect(n.tone, NoticeTone.neutral);
      expect(n.action, isNull);
    });

    test('cancelled by name without a reason', () {
      final n = _notices(
        _view(
          makeContract(
            status: ContractStatus.cancelled,
          ).copyWith(cancelledByName: 'Ravi'),
          today: _quiet,
        ),
      ).single;
      expect(n.title, 'This loan is cancelled by Ravi.');
    });

    test('cancel unfinished: plural copy; owner gets Finish cancelling, '
        'collector nothing', () {
      final v = _view(
        _onboarded(expected: 2, status: ContractStatus.cancelled),
        txs: <LedgerTransaction>[
          _onb('o1', 10000, d(2023, 10, 31)),
          _onb('o2', 10000, d(2023, 11, 7)),
        ],
        today: d(2023, 11, 8),
      );
      final owner = _notices(v).first;
      expect(owner.kind, ContractNoticeKind.cancelUnfinished);
      expect(
        owner.title,
        'Cancel not finished: 2 onboarding payments are not reversed yet.',
      );
      expect(owner.tone, NoticeTone.overdue);
      expect(owner.action!.type, NoticeActionType.finishCancelling);
      expect(owner.action!.label, 'Finish cancelling');
      expect(_notices(v, role: Role.collector).first.action, isNull);
    });

    test('cancelled onboarded loan with every payment reversed: no '
        'cancel-unfinished notice', () {
      final v = _view(
        _onboarded(expected: 1, status: ContractStatus.cancelled),
        txs: <LedgerTransaction>[
          _onb('o1', 10000, d(2023, 10, 31)),
          tx(
            'c1',
            rs(10000),
            d(2023, 11, 1),
            id: 'r1',
            type: TxType.reversal,
            reversesTxId: 'o1',
          ).copyWith(origin: TxOrigin.onboarding),
        ],
        today: d(2023, 11, 2),
      );
      expect(_kinds(_notices(v)), <ContractNoticeKind>[
        ContractNoticeKind.cancelled,
      ]);
    });

    test('finishing body; only on an active loan (closed falls back to '
        'incomplete)', () {
      final txs = <LedgerTransaction>[
        _onb('o1', 10000, d(2023, 10, 31)),
        _onb('o2', 10000, d(2023, 11, 7)),
      ];
      final active = _notices(
        _view(_onboarded(expected: 3), txs: txs, today: d(2023, 11, 8)),
        queuePending: true,
      ).single;
      expect(
        active.body,
        "This completes automatically on an owner's phone when it is online.",
      );
      expect(active.action, isNull);
      final closed = _notices(
        _view(
          _onboarded(expected: 3, status: ContractStatus.closed),
          txs: txs,
          today: d(2023, 11, 8),
        ),
        queuePending: true,
      ).single;
      expect(closed.kind, ContractNoticeKind.onboardingIncomplete);
    });

    test('overshoot by amount when the onboarded total is known', () {
      final n = _notices(
        _view(
          _onboarded(expected: 2, totalRs: 15000),
          txs: <LedgerTransaction>[
            _onb('o1', 10000, d(2023, 10, 31)),
            _onb('o2', 10000, d(2023, 11, 7)),
          ],
          today: d(2023, 11, 8),
        ),
      ).single;
      expect(n.kind, ContractNoticeKind.onboardingOvershoot);
      expect(
        n.title,
        'Onboarding payments exceed what was onboarded by ₹5,000.',
      );
      expect(n.body, 'Review and reverse the duplicate.');
      expect(n.tone, NoticeTone.overdue);
    });

    test('overshoot by 2 payments (plural)', () {
      final n = _notices(
        _view(
          _onboarded(expected: 1),
          txs: <LedgerTransaction>[
            _onb('o1', 10000, d(2023, 10, 31)),
            _onb('o2', 10000, d(2023, 11, 7)),
            _onb('o3', 10000, d(2023, 11, 14)),
          ],
          today: d(2023, 11, 15),
        ),
      ).single;
      expect(
        n.title,
        'Onboarding payments exceed what was onboarded by 2 payments.',
      );
    });

    group('onboarding incomplete with missing cash', () {
      ContractView v0({ContractStatus status = ContractStatus.active}) => _view(
        _onboarded(expected: 3, totalRs: 30000, status: status),
        txs: <LedgerTransaction>[
          _onb('o1', 10000, d(2023, 10, 31)),
          _onb('o2', 10000, d(2023, 11, 7)),
        ],
        today: d(2023, 11, 8),
      );

      test('copy, tone and body', () {
        final n = _notices(v0()).single;
        expect(
          n.title,
          'Onboarding incomplete: 2 of 3 payments synced · ₹10,000 missing.',
        );
        expect(
          n.body,
          'Payments still queued on the phone that onboarded this loan '
          'will appear when it syncs. Check that phone first.',
        );
        expect(n.tone, NoticeTone.upcoming);
      });

      test('owner on a confirmed snapshot: enabled repair action', () {
        final a = _notices(v0(), confirmed: true).single.action!;
        expect(a.type, NoticeActionType.addMissingOnboardingPayment);
        expect(a.label, 'Add missing onboarding payment');
        expect(a.enabled, isTrue);
      });

      test('owner on a cached snapshot: disabled "Waiting for sync…"', () {
        final a = _notices(v0()).single.action!;
        expect(a.label, 'Waiting for sync…');
        expect(a.enabled, isFalse);
      });

      test('collector: no action', () {
        expect(_notices(v0(), role: Role.collector).single.action, isNull);
      });

      test('closed loan: no action', () {
        final n = _notices(v0(status: ContractStatus.closed));
        expect(n.single.kind, ContractNoticeKind.onboardingIncomplete);
        expect(n.single.action, isNull);
      });
    });

    test('incomplete without a known total: no repair (nothing missing)', () {
      final n = _notices(
        _view(
          _onboarded(expected: 3),
          txs: <LedgerTransaction>[_onb('o1', 10000, d(2023, 10, 31))],
          today: d(2023, 11, 1),
        ),
        confirmed: true,
      ).single;
      expect(n.action, isNull);
    });

    test('upfront overdue: singular copy', () {
      final n = _notices(_view(makeContract(), today: d(2023, 11, 7))).single;
      expect(n.title, '1 overdue installment · ₹10,000 · 7d late');
      expect(n.tone, NoticeTone.overdue);
      expect(n.body, isNull);
      expect(n.action, isNull);
    });

    test('excess body and tone', () {
      final n = _notices(
        _view(
          makeContract(),
          txs: <LedgerTransaction>[
            tx('c1', rs(110000), d(2023, 10, 30), id: 'p1'),
          ],
          today: d(2023, 11, 1),
        ),
      ).single;
      expect(n.body, 'Review and reverse the duplicate payment.');
      expect(n.tone, NoticeTone.upcoming);
    });

    test('deferred body and tone; closed tone', () {
      final deferred = _notices(
        _view(
          ifx.interestLoan(),
          txs: <LedgerTransaction>[
            ..._disb(),
            ifx.itx('p', 200, ifx.day(2026, 12, 14)),
          ],
          events: <ContractEvent>[
            ifx.iev(
              'f',
              ContractEventType.interestDefer,
              ifx.noonIst(ifx.day(2026, 12, 10)),
              period: ifx.day(2026, 12, 7),
            ),
          ],
          today: ifx.day(2026, 12, 20),
        ),
      ).single;
      expect(deferred.body, 'It is collected with the final payoff.');
      expect(deferred.tone, NoticeTone.info);
      final closed = _notices(
        _view(
          ifx.interestLoan(),
          txs: <LedgerTransaction>[
            ..._disb(),
            ifx.itx('p1', 10200, ifx.day(2026, 12, 7)),
          ],
          today: ifx.day(2026, 12, 8),
        ),
      ).single;
      expect(closed.tone, NoticeTone.collected);
    });
  });

  group('promise', () {
    final v = _view(makeContract(), today: _overdueDay);
    PromiseView pv({int amountRs = 30000, String recordedBy = 'uid-col'}) =>
        promiseViewFor(
          v.projection,
          <Promise>[_promise(amountRs: amountRs, recordedBy: recordedBy)],
          const <LedgerTransaction>[],
          _overdueDay,
        );

    test('card lines verbatim in the body', () {
      final n = _notices(v, promise: pv()).single;
      expect(
        n.body,
        '${promiseReasonText(PromiseReason.notHome, null)}\n'
        'Recorded by Suresh · 14 Nov\n'
        'Collected ₹0 of ₹30,000',
      );
      expect(n.tone, NoticeTone.upcoming);
    });

    test('a promise covering the overdue hides the overdue notice', () {
      expect(_kinds(_notices(v, promise: pv())), <ContractNoticeKind>[
        ContractNoticeKind.openPromise,
      ]);
    });

    test('a partial promise: overdue shows what is still overdue', () {
      final n = _notices(v, promise: pv(amountRs: 15000));
      expect(_kinds(n), <ContractNoticeKind>[
        ContractNoticeKind.overdue,
        ContractNoticeKind.openPromise,
      ]);
      expect(n.first.title, startsWith('1 overdue installment · ₹5,000 · '));
    });

    test('owner may withdraw', () {
      final a = _notices(v, promise: pv()).single.action!;
      expect(a.type, NoticeActionType.withdrawPromise);
      expect(a.label, 'Withdraw promise');
      expect(a.promiseId, 'pr-1');
    });

    test('collector who recorded it may withdraw', () {
      final n = _notices(
        v,
        role: Role.collector,
        uid: 'uid-col',
        promise: pv(),
      ).single;
      expect(n.action!.type, NoticeActionType.withdrawPromise);
    });

    test('another collector may not withdraw', () {
      expect(
        _notices(
          v,
          role: Role.collector,
          uid: 'uid-x',
          promise: pv(),
        ).single.action,
        isNull,
      );
      expect(
        _notices(v, role: Role.collector, promise: pv()).single.action,
        isNull,
      );
    });

    test('interest: a holding promise uses the held overdue label', () {
      final today = ifx.day(2026, 12, 16);
      final iv = _view(ifx.interestLoan(), txs: _disb(), today: today);
      final hold = promiseViewFor(
        iv.projection,
        <Promise>[
          _promise(
            amountRs: 200,
            recordedOn: today,
            promisedOn: ifx.day(2026, 12, 18),
          ),
        ],
        _disb(),
        today,
      );
      expect(hold.isHolding, isTrue);
      final n = _notices(iv, promise: hold);
      expect(_kinds(n), <ContractNoticeKind>[
        ContractNoticeKind.overdue,
        ContractNoticeKind.openPromise,
      ]);
      expect(
        n.first.title,
        '${formatInr(hold.effectiveOverdue)} overdue · 1 period · '
        '${effectiveMaxDaysOverdue(iv.projection, hold)}d late',
      );
      expect(n.first.title, isNot(interestOverdueLabel(iv.interest!)));
    });

    test('interest: a promise holding everything overdue hides the '
        'overdue notice', () {
      final today = ifx.day(2026, 12, 9);
      final iv = _view(ifx.interestLoan(), txs: _disb(), today: today);
      final hold = promiseViewFor(
        iv.projection,
        <Promise>[
          _promise(
            amountRs: 200,
            recordedOn: today,
            promisedOn: ifx.day(2026, 12, 11),
          ),
        ],
        _disb(),
        today,
      );
      expect(_kinds(_notices(iv, promise: hold)), <ContractNoticeKind>[
        ContractNoticeKind.openPromise,
      ]);
    });

    test('interest: two overdue periods (plural held copy)', () {
      final today = ifx.day(2026, 12, 16);
      final iv = _view(ifx.interestLoan(), txs: _disb(), today: today);
      final n = _notices(iv);
      expect(n.single.title, interestOverdueLabel(iv.interest!));
      final hold = promiseViewFor(
        iv.projection,
        <Promise>[
          _promise(
            amountRs: 1,
            recordedOn: today,
            promisedOn: ifx.day(2026, 12, 18),
          ),
        ],
        _disb(),
        today,
      );
      expect(_notices(iv, promise: hold).first.title, contains('2 periods'));
    });
  });

  group('cancelled suppresses what the screen suppresses', () {
    test('upfront: no overdue, excess or promise on a cancelled loan', () {
      final c = makeContract(status: ContractStatus.cancelled);
      final txs = <LedgerTransaction>[
        tx('c1', rs(110000), d(2023, 10, 30), id: 'p1'),
      ];
      final v = _view(c, txs: txs, today: _overdueDay);
      final overdueView = _view(c, today: _overdueDay);
      final pv = promiseViewFor(
        _view(makeContract(), today: _overdueDay).projection,
        <Promise>[_promise()],
        const <LedgerTransaction>[],
        _overdueDay,
      );
      expect(_kinds(_notices(v, promise: pv)), <ContractNoticeKind>[
        ContractNoticeKind.cancelled,
      ]);
      expect(_kinds(_notices(overdueView, promise: pv)), <ContractNoticeKind>[
        ContractNoticeKind.cancelled,
      ]);
    });

    test('interest: no overdue, deferred or promise on a cancelled loan', () {
      final today = ifx.day(2026, 12, 20);
      final c = ifx.interestLoan(status: ContractStatus.cancelled);
      final v = _view(
        c,
        txs: _disb(),
        events: <ContractEvent>[
          ifx.iev(
            'f',
            ContractEventType.interestDefer,
            ifx.noonIst(ifx.day(2026, 12, 10)),
            period: ifx.day(2026, 12, 7),
          ),
        ],
        today: today,
      );
      final pv = promiseViewFor(
        _view(ifx.interestLoan(), txs: _disb(), today: today).projection,
        <Promise>[
          _promise(
            amountRs: 200,
            recordedOn: today,
            promisedOn: ifx.day(2026, 12, 22),
          ),
        ],
        _disb(),
        today,
      );
      expect(_kinds(_notices(v, promise: pv)), <ContractNoticeKind>[
        ContractNoticeKind.cancelled,
      ]);
    });

    test('interest loans never show onboarding notices', () {
      final c = ifx.interestLoan().copyWith(
        origin: ContractOrigin.onboarded,
        onboardedPaymentCount: 3,
      );
      expect(
        _notices(
          _view(c, txs: _disb(), today: ifx.day(2026, 12, 1)),
          queuePending: true,
        ),
        isEmpty,
      );
    });
  });

  group('ordering', () {
    test('terminal > provenance > info (cancel unfinished, links, '
        'cancelled)', () {
      final v = _view(
        _onboarded(
          expected: 1,
          status: ContractStatus.cancelled,
        ).copyWith(rolledOverFromContractId: 'c0'),
        txs: <LedgerTransaction>[_onb('o1', 10000, d(2023, 10, 31))],
        today: d(2023, 11, 1),
      );
      expect(_kinds(_notices(v)), <ContractNoticeKind>[
        ContractNoticeKind.cancelUnfinished,
        ContractNoticeKind.rolledOverFrom,
        ContractNoticeKind.cancelled,
      ]);
    });

    test('risk > promise > review > provenance (overdue, promise, excess, '
        'links), regardless of render order', () {
      // Over-paid ahead so the excess shows, yet the open promise view
      // reports overdue money still outstanding.
      final c = makeContract().copyWith(
        rolledOverToContractId: 'c2',
        rolledOverFromContractId: 'c0',
      );
      final v = _view(
        c,
        txs: <LedgerTransaction>[
          tx('c1', rs(110000), d(2023, 10, 30), id: 'p1'),
        ],
        today: _overdueDay,
      );
      final od = _view(makeContract(), today: _overdueDay);
      final pv = promiseViewFor(
        od.projection,
        <Promise>[_promise(amountRs: 15000)],
        const <LedgerTransaction>[],
        _overdueDay,
      );
      expect(_kinds(_notices(v, promise: pv)), <ContractNoticeKind>[
        ContractNoticeKind.overdue,
        ContractNoticeKind.openPromise,
        ContractNoticeKind.excess,
        ContractNoticeKind.rolledOverTo,
        ContractNoticeKind.rolledOverFrom,
      ]);
    });

    test('overdue (risk) before onboarding incomplete (risk) by IA order', () {
      final v = _view(
        _onboarded(expected: 3),
        txs: <LedgerTransaction>[_onb('o1', 10000, d(2023, 10, 31))],
        today: _overdueDay,
      );
      expect(_kinds(_notices(v)), <ContractNoticeKind>[
        ContractNoticeKind.overdue,
        ContractNoticeKind.onboardingIncomplete,
      ]);
    });

    test('interest: review > info (excess before closed, closed before '
        'deferred is impossible to co-trigger, so excess + closed + link)', () {
      final v = _view(
        ifx.interestLoan().copyWith(rolledOverFromContractId: 'c0'),
        txs: <LedgerTransaction>[
          ..._disb(),
          ifx.itx('p1', 10230, ifx.day(2026, 12, 7)),
        ],
        today: ifx.day(2026, 12, 8),
      );
      expect(_kinds(_notices(v)), <ContractNoticeKind>[
        ContractNoticeKind.excess,
        ContractNoticeKind.rolledOverFrom,
        ContractNoticeKind.interestClosed,
      ]);
    });

    test('interest: overdue > provenance > info (deferred)', () {
      final v = _view(
        ifx.interestLoan().copyWith(rolledOverToContractId: 'c2'),
        txs: _disb(),
        events: <ContractEvent>[
          ifx.iev(
            'f',
            ContractEventType.interestDefer,
            ifx.noonIst(ifx.day(2026, 12, 10)),
            period: ifx.day(2026, 12, 7),
          ),
        ],
        today: ifx.day(2026, 12, 20),
      );
      expect(_kinds(_notices(v)), <ContractNoticeKind>[
        ContractNoticeKind.overdue,
        ContractNoticeKind.rolledOverTo,
        ContractNoticeKind.deferred,
      ]);
    });

    test('severity enum order is terminal > risk > promise > review > '
        'provenance > info, and every kind has a severity', () {
      expect(NoticeSeverity.values, <NoticeSeverity>[
        NoticeSeverity.terminal,
        NoticeSeverity.risk,
        NoticeSeverity.promise,
        NoticeSeverity.review,
        NoticeSeverity.provenance,
        NoticeSeverity.info,
      ]);
      final sevs = <NoticeSeverity>[
        for (final k in ContractNoticeKind.values) noticeSeverityOf(k),
      ];
      // Declaration (IA) order is monotone in severity.
      for (var i = 1; i < sevs.length; i++) {
        expect(sevs[i].index, greaterThanOrEqualTo(sevs[i - 1].index));
      }
      expect(ContractNoticeKind.values, hasLength(12));
    });

    test('toString names kind and severity', () {
      final n = _notices(_view(makeContract(), today: _overdueDay)).single;
      expect(n.toString(), 'ContractNotice(overdue, risk)');
    });
  });

  test('today is accepted without changing the result', () {
    final v = _view(makeContract(), today: _overdueDay);
    expect(
      _kinds(contractNoticesFor(v, role: Role.owner, today: _overdueDay)),
      _kinds(contractNoticesFor(v, role: Role.owner, today: _quiet)),
    );
  });
}
