import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/form_errors.dart';
import '../../helpers/slow_ack_firestore.dart';

export '../../helpers/form_errors.dart';
export '../../helpers/slow_ack_firestore.dart';

/// Number of `companies/{cid}/activity` docs: every user action writes
/// exactly one, so "+1" means one save and "+0" means nothing was written.
Future<int> activityCount(
  WidgetTester t,
  FirebaseFirestore db, [
  String cid = 'co-1',
]) async {
  final snap = await t.runAsync(
    () => db.collection('companies/$cid/activity').get(),
  );
  return snap!.docs.length;
}

/// Taps [key] after scrolling it into view, even when the button is
/// disabled (a disabled tap must write nothing).
Future<void> tapSave(WidgetTester t, String key) async {
  final f = find.byKey(ValueKey<String>(key));
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f, warnIfMissed: false);
  await t.pump();
}

/// Whether the button keyed [key] can be pressed.
bool saveEnabled(WidgetTester t, String key) {
  final w = t.widget(find.byKey(ValueKey<String>(key)));
  return switch (w) {
    final ButtonStyleButton b => b.onPressed != null,
    _ => throw StateError('$key is not a button'),
  };
}

/// "Error visible ⇒ save blocked": with at least one field error on
/// screen, pressing [saveKey] writes nothing and the error stays visible.
Future<void> expectBlocked(
  WidgetTester t,
  FirebaseFirestore db,
  String saveKey, {
  String cid = 'co-1',
}) async {
  final shown = visibleFieldErrors(t);
  expect(shown, isNotEmpty, reason: 'precondition: an error is visible');
  final before = await activityCount(t, db, cid);
  await tapSave(t, saveKey);
  await errorsPaintedWhilePumping(t, frames: 5);
  expect(
    await activityCount(t, db, cid),
    before,
    reason: 'Save with a visible error must write nothing',
  );
  expect(visibleFieldErrors(t), isNotEmpty, reason: 'the error stays');
}

/// "No error ⇒ saves once, no red flash": a fully valid form saves on the
/// first press, and no field error is painted in any frame of the save
/// (including the server-ack grace, where the local snapshot already holds
/// the write). [frames] × 100 ms must cover the repository grace.
Future<void> expectCleanSave(
  WidgetTester t,
  SlowAckFirestore db,
  String saveKey, {
  int frames = 30,
  int writes = 1,
  String cid = 'co-1',
}) async {
  expect(visibleFieldErrors(t), isEmpty, reason: 'precondition: valid form');
  final before = await activityCount(t, db, cid);
  db.slowAck = true;
  await tapSave(t, saveKey);
  final painted = await errorsPaintedWhilePumping(t, frames: frames);
  expect(
    await activityCount(t, db, cid),
    before + writes,
    reason: 'a valid form saves on the first press',
  );
  expect(painted, isEmpty, reason: 'no red error at any moment of the save');
}
