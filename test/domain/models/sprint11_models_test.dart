import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';

import '../../helpers/model_fixtures.dart';

final DateTime _t0 = DateTime.utc(2026, 12, 3, 8, 35, 10, 250);
final DateTime _t1 = DateTime.utc(2026, 12, 3, 8, 35, 12);

Map<String, dynamic> _throughJson(Map<String, dynamic> json, String id) =>
    <String, dynamic>{
      ...(jsonDecode(jsonEncode(json)) as Map<String, dynamic>),
      'id': id,
    };

Contract _interest({
  RepaymentStyle style = RepaymentStyle.fixedPrincipal,
  Money? principalPerPeriod = const Money(500000),
}) => Fixtures.contract.copyWith(
  status: ContractStatus.active,
  kind: ContractKind.interest,
  interestRateBps: 200,
  repaymentStyle: style,
  principalPerPeriod: principalPerPeriod,
  frequency: Frequency.semiMonthly,
  preferredWeekday: null,
  preferredMonthDay: null,
  scheduleMonthDays: const <int>[1, 16],
  rolledOverFromContractId: null,
  rolledOverToContractId: null,
  rolloverSettled: null,
);

ContractEvent _event(ContractEventType type) => ContractEvent(
  id: 'ev-1',
  contractId: 'con-1',
  borrowerId: 'bor-1',
  type: type,
  periodDueDate: type.isPeriodAction ? const CivilDate(2026, 12, 1) : null,
  effectiveFrom: type == ContractEventType.rateChange
      ? const CivilDate(2026, 12, 16)
      : null,
  rateBpsBefore: type == ContractEventType.rateChange ? 200 : null,
  rateBpsAfter: type == ContractEventType.rateChange ? 150 : null,
  reversesEventId: type == ContractEventType.eventReversal ? 'ev-0' : null,
  reason:
      type == ContractEventType.interestWaive ||
          type == ContractEventType.eventReversal
      ? 'Borrower was in hospital'
      : null,
  activityId: 'act-1',
  recordedBy: 'uid-owner',
  recordedByName: 'Ravi',
  clientRecordedAt: _t0,
  deviceId: 'dev-1',
);

const List<String> _auditKeys = <String>[
  'activityId',
  'recordedBy',
  'recordedByName',
  'clientRecordedAt',
  'deviceId',
  'schemaVersion',
];

void main() {
  group('enum wire values', () {
    test('ContractKind / RepaymentStyle / ContractEventType', () {
      expect(ContractKind.values.map((ContractKind e) => e.name), <String>[
        'upfront',
        'interest',
      ]);
      expect(RepaymentStyle.values.map((RepaymentStyle e) => e.name), <String>[
        'openEnded',
        'fixedPrincipal',
      ]);
      expect(
        ContractEventType.values.map((ContractEventType e) => e.name),
        <String>[
          'rateChange',
          'interestWaive',
          'interestCapitalise',
          'interestDefer',
          'eventReversal',
        ],
      );
    });

    test('Frequency.storedName: semiMonthly is all lowercase', () {
      expect(Frequency.values.map((Frequency f) => f.storedName), <String>[
        'daily',
        'weekly',
        'monthly',
        'semimonthly',
        'custom',
      ]);
    });

    test('isPeriodAction', () {
      expect(
        ContractEventType.values.where(
          (ContractEventType t) => t.isPeriodAction,
        ),
        <ContractEventType>[
          ContractEventType.interestWaive,
          ContractEventType.interestCapitalise,
          ContractEventType.interestDefer,
        ],
      );
    });
  });

  group('Contract (Sprint 11 fields)', () {
    test('an interest loan round-trips with the stored names', () {
      final v = _interest();
      final json = v.toJson();
      expect(json['kind'], 'interest');
      expect(json['interestRateBps'], 200);
      expect(json['repaymentStyle'], 'fixedPrincipal');
      expect(json['principalPerPeriodPaise'], 500000);
      expect(json['frequency'], 'semimonthly');
      expect(json['scheduleMonthDays'], <int>[1, 16]);
      expect(json.containsKey('everyNWeeks'), isFalse);
      final back = Contract.fromJson(_throughJson(json, v.id));
      expect(back, v);
      expect(back.isInterest, isTrue);
    });

    test('open-ended custom: every N weeks, no principal part', () {
      final v =
          _interest(
            style: RepaymentStyle.openEnded,
            principalPerPeriod: null,
          ).copyWith(
            frequency: Frequency.custom,
            scheduleMonthDays: null,
            preferredWeekday: 1,
            everyNWeeks: 2,
          );
      final json = v.toJson();
      expect(json['repaymentStyle'], 'openEnded');
      expect(json['frequency'], 'custom');
      expect(json['everyNWeeks'], 2);
      expect(json.containsKey('principalPerPeriodPaise'), isFalse);
      expect(json.containsKey('scheduleMonthDays'), isFalse);
      expect(Contract.fromJson(_throughJson(json, v.id)), v);
    });

    test('an upfront contract writes none of the new keys (doc unchanged)', () {
      final json = Fixtures.contract.toJson();
      for (final k in <String>[
        'kind',
        'interestRateBps',
        'repaymentStyle',
        'principalPerPeriodPaise',
        'scheduleMonthDays',
        'everyNWeeks',
      ]) {
        expect(json.containsKey(k), isFalse, reason: k);
      }
      expect(contractKindToJson(ContractKind.upfront), isNull);
      expect(contractKindToJson(ContractKind.interest), 'interest');
    });

    test('an old doc without kind reads as upfront; unknown kind too', () {
      final json = _throughJson(Fixtures.contract.toJson(), 'con-1');
      final old = Contract.fromJson(json);
      expect(old.kind, ContractKind.upfront);
      expect(old.isInterest, isFalse);
      expect(old.interestRateBps, isNull);
      expect(old.repaymentStyle, isNull);
      expect(old.principalPerPeriod, isNull);
      expect(old.scheduleMonthDays, isNull);
      expect(old.everyNWeeks, isNull);
      expect(old, Fixtures.contract);
      expect(
        Contract.fromJson(<String, dynamic>{...json, 'kind': 'future'}).kind,
        ContractKind.upfront,
      );
      expect(
        Contract.fromJson(<String, dynamic>{...json, 'kind': 'upfront'}).kind,
        ContractKind.upfront,
      );
    });

    test('an upfront semi-monthly contract round-trips', () {
      final v = Fixtures.contract.copyWith(
        frequency: Frequency.semiMonthly,
        scheduleMonthDays: const <int>[15, 31],
      );
      final json = v.toJson();
      expect(json['frequency'], 'semimonthly');
      expect(json.containsKey('kind'), isFalse);
      expect(Contract.fromJson(_throughJson(json, v.id)), v);
    });
  });

  group('ContractEvent', () {
    test('every type round-trips and writes only its own keys', () {
      final expected = <ContractEventType, List<String>>{
        ContractEventType.rateChange: <String>[
          'effectiveFrom',
          'rateBpsBefore',
          'rateBpsAfter',
        ],
        ContractEventType.interestWaive: <String>['periodDueDate', 'reason'],
        ContractEventType.interestCapitalise: <String>['periodDueDate'],
        ContractEventType.interestDefer: <String>['periodDueDate'],
        ContractEventType.eventReversal: <String>['reversesEventId', 'reason'],
      };
      for (final type in ContractEventType.values) {
        final v = _event(type);
        final json = v.toJson();
        expect(json.keys.toSet(), <String>{
          'contractId',
          'borrowerId',
          'type',
          ...expected[type]!,
          ..._auditKeys,
        }, reason: '$type');
        expect(json['type'], type.name);
        expect(ContractEvent.fromJson(_throughJson(json, v.id)), v);
      }
    });

    test('field values as stored', () {
      final json = _event(ContractEventType.rateChange).toJson();
      expect(json['effectiveFrom'], '2026-12-16');
      expect(json['rateBpsBefore'], 200);
      expect(json['rateBpsAfter'], 150);
      expect(json['schemaVersion'], 1);
      expect(
        _event(ContractEventType.interestDefer).toJson()['periodDueDate'],
        '2026-12-01',
      );
    });

    test('effectiveRecordedAt falls back while pending', () {
      final pending = _event(ContractEventType.interestDefer);
      expect(pending.effectiveRecordedAt, _t0);
      final synced = pending.copyWith(recordedAt: _t1);
      expect(synced.effectiveRecordedAt, _t1);
      expect(
        ContractEvent.fromJson(_throughJson(synced.toJson(), 'ev-1')),
        synced,
      );
    });

    test('a note is kept', () {
      final v = _event(
        ContractEventType.interestCapitalise,
      ).copyWith(note: 'Agreed at the shop');
      expect(v.toJson()['note'], 'Agreed at the shop');
      expect(ContractEvent.fromJson(_throughJson(v.toJson(), v.id)), v);
    });
  });
}
