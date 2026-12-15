import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';

final DateTime _t = DateTime.utc(2026, 12, 14, 5, 30);

Map<String, dynamic> _throughJson(Map<String, dynamic> json, String id) =>
    <String, dynamic>{
      ...(jsonDecode(jsonEncode(json)) as Map<String, dynamic>),
      'id': id,
    };

void main() {
  final promise = Promise(
    id: 'pr-1',
    type: PromiseType.promise,
    contractId: 'con-1',
    borrowerId: 'bor-1',
    loanNo: 4,
    promisedOn: const CivilDate(2026, 12, 16),
    amount: const Money(350000),
    reasonCode: PromiseReason.paymentDelayed,
    reasonText: 'Salary on Wednesday',
    recordedOnDate: const CivilDate(2026, 12, 14),
    activityId: 'act-1',
    recordedBy: 'uid-col',
    recordedByName: 'Suresh',
    clientRecordedAt: _t,
  );

  test('promise: stored keys, lowercase enums, round trip', () {
    final json = promise.toJson();
    expect(json.containsKey('id'), isFalse);
    expect(json['type'], 'promise');
    expect(json['amountPaise'], 350000);
    expect(json['promisedOn'], '2026-12-16');
    expect(json['recordedOnDate'], '2026-12-14');
    expect(json['reasonCode'], 'paymentDelayed');
    expect(json['schemaVersion'], 1);
    expect(json.containsKey('withdrawsId'), isFalse);
    expect(json.containsKey('note'), isFalse);
    expect(json.containsKey('recordedAt'), isFalse);
    final back = Promise.fromJson(_throughJson(json, 'pr-1'));
    expect(back, promise);
    expect(back.isWithdrawal, isFalse);
    expect(back.effectiveRecordedAt, _t);
  });

  test('withdrawal: only its own keys, round trip', () {
    final w = Promise(
      id: 'pr-2',
      type: PromiseType.withdrawal,
      contractId: 'con-1',
      borrowerId: 'bor-1',
      loanNo: 4,
      recordedOnDate: const CivilDate(2026, 12, 15),
      withdrawsId: 'pr-1',
      note: 'Borrower moved the date',
      activityId: 'act-2',
      recordedBy: 'uid-owner',
      recordedByName: 'Kani',
      recordedAt: DateTime.utc(2026, 12, 15, 4),
      clientRecordedAt: _t,
    );
    final json = w.toJson();
    expect(json['type'], 'withdrawal');
    for (final k in <String>['promisedOn', 'amountPaise', 'reasonCode']) {
      expect(json.containsKey(k), isFalse, reason: k);
    }
    final back = Promise.fromJson(_throughJson(json, 'pr-2'));
    expect(back, w);
    expect(back.isWithdrawal, isTrue);
    expect(back.effectiveRecordedAt, DateTime.utc(2026, 12, 15, 4));
  });

  test('every PromiseReason serialises as its Dart name', () {
    for (final r in PromiseReason.values) {
      final json = promise.copyWith(reasonCode: r).toJson();
      expect(json['reasonCode'], r.name);
      expect(Promise.fromJson(_throughJson(json, 'x')).reasonCode, r);
    }
    expect(PromiseReason.values.map((PromiseReason r) => r.name), <String>[
      'notHome',
      'paymentDelayed',
      'sickEmergency',
      'travelling',
      'other',
    ]);
    expect(PromiseOutcome.values.map((PromiseOutcome o) => o.name), <String>[
      'open',
      'kept',
      'broken',
      'withdrawn',
    ]);
  });
}
