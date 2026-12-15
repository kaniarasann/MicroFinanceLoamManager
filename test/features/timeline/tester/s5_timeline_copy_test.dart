// Tester (Sprint 5): C-2 effect lines not covered by the widget tests.
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/timeline/application/timeline_copy.dart';

const _today = CivilDate(2026, 12, 14);

TimelineEntry _e(TimelineEntryKind kind, TimelineEffect? fx, {Money? amount}) =>
    TimelineEntry(
      id: 'e',
      kind: kind,
      date: _today,
      balanceAfter: Money.zero,
      effect: fx,
      amount: amount,
    );

void main() {
  test('happy: reschedule line matches the C-2 example', () {
    final line = timelineEffectLine(
      _e(
        TimelineEntryKind.reschedule,
        const RescheduleEffect(
          amount: Money.fromRupees(1000),
          fromDueDate: CivilDate(2026, 12, 10),
          toDueDate: CivilDate(2026, 12, 17),
        ),
      ),
      _today,
    );
    expect(line, 'Rescheduled ₹1,000 from 10 Dec to 17 Dec');
  });

  test('happy: same-year rate change drops the year', () {
    final line = timelineEffectLine(
      _e(
        TimelineEntryKind.rateChange,
        const RateChangeEffect(
          rateBpsBefore: 200,
          rateBpsAfter: 150,
          effectiveFrom: CivilDate(2026, 1, 4),
        ),
      ),
      _today,
    );
    expect(line, 'Rate 2% → 1.5% from 4 Jan');
  });

  test('edge: "other" reason shows the free text; kept adds collected', () {
    const fx = PromiseEffect(
      promiseId: 'p',
      amount: Money.fromRupees(3500),
      promisedOn: CivilDate(2026, 12, 16),
      reason: PromiseReason.other,
      reasonText: '  Shop closed  ',
      outcome: PromiseOutcome.kept,
      collected: Money.fromRupees(3600),
    );
    expect(
      timelineEffectLine(_e(TimelineEntryKind.promiseRecorded, fx), _today),
      'Promised ₹3,500 for 16 Dec · Shop closed',
    );
    expect(
      timelineEffectLine(_e(TimelineEntryKind.promiseKept, fx), _today),
      'Promised ₹3,500 for 16 Dec · Shop closed · collected ₹3,600',
    );
  });

  test('failure: a promise doc missing amount/date/reason still renders', () {
    const fx = PromiseEffect(
      promiseId: 'p',
      amount: null,
      promisedOn: null,
      reason: null,
      reasonText: null,
      outcome: PromiseOutcome.withdrawn,
      collected: null,
    );
    expect(
      timelineEffectLine(_e(TimelineEntryKind.promiseRecorded, fx), _today),
      'Promised · withdrawn',
    );
    expect(
      timelineEffectLine(_e(TimelineEntryKind.closed, null), _today),
      'Balance reached ₹0',
    );
    expect(
      timelineEffectLine(_e(TimelineEntryKind.payment, null), _today),
      isNull,
    );
  });
}
