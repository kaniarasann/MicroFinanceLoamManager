import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/widgets/step_flow.dart';

final Finder _next = find.byKey(const ValueKey<String>('step_flow_next'));
final Finder _skip = find.byKey(const ValueKey<String>('step_flow_skip'));
final Finder _counter = find.byKey(const ValueKey<String>('step_flow_counter'));

/// The id of the step-flow page on screen (`<flowKey>_page_<id>`).
String? currentStep(String flowKey) {
  final prefix = '${flowKey}_page_';
  for (final e in find.byType(ListView).evaluate()) {
    final k = e.widget.key;
    if (k is ValueKey<String> && k.value.startsWith(prefix)) {
      return k.value.substring(prefix.length);
    }
  }
  return null;
}

/// Taps the primary (Next, or Skip on an empty optional page) once.
Future<void> tapNext(WidgetTester t) async {
  final f = _next.evaluate().isNotEmpty ? _next : _skip;
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

/// Taps Next until page [id] of [flowKey] shows. Fails after 10 taps, or
/// when a page blocks (Next stays on it), naming the page it stopped on.
Future<void> goToStep(WidgetTester t, String flowKey, String id) async {
  for (var i = 0; i < 10; i++) {
    final now = currentStep(flowKey);
    if (now == id) return;
    if (_next.evaluate().isEmpty && _skip.evaluate().isEmpty) {
      fail('goToStep($id): no Next on page "$now"');
    }
    await tapNext(t);
    if (currentStep(flowKey) == now) {
      fail('goToStep($id): page "$now" blocks Next');
    }
  }
  fail('goToStep($id): not reached, on "${currentStep(flowKey)}"');
}

/// Walks to the Review and taps [submitKey] (then one pump: settle it
/// yourself). If a page blocks Next it stops
/// there (so error-text assertions still work) without tapping submit.
Future<void> submitFlow(WidgetTester t, String flowKey, Key submitKey) async {
  final submit = find.byKey(submitKey);
  for (var i = 0; i < 12; i++) {
    if (submit.evaluate().isNotEmpty) {
      await t.ensureVisible(submit);
      await t.tap(submit);
      // A pump, not a settle: the saving spinner never settles.
      await t.pump();
      return;
    }
    final before = currentStep(flowKey);
    await tapNext(t);
    if (currentStep(flowKey) == before) return;
  }
  fail('submitFlow: no Review reached, on "${currentStep(flowKey)}"');
}

/// The "Step n of N" / "Review" text on screen.
String? stepCounter(WidgetTester t) =>
    _counter.evaluate().isEmpty ? null : t.widget<Text>(_counter).data;

/// Shows page [id] of the step flow on screen directly (no Next, no
/// validation): for tests that check one page's fields.
Future<void> showStep(WidgetTester t, String id) async {
  t.state<StepFlowState>(find.byType(StepFlow)).goTo(id);
  await t.pumpAndSettle();
}
