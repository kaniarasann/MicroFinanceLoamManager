import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/app.dart';
import 'package:nordic_ledger/domain/activity/activity_feed.dart';

import '../settings/settings_test_support.dart';

export '../settings/settings_test_support.dart';

const String kBalaUid = 'uid-bala';
const String kColeUid = 'uid-cole';

/// IST wall time (the harness clock is 21 Nov 2026 10:00 IST) → Timestamp.
Timestamp istTs(int d, [int h = 9, int m = 0, int month = 11]) =>
    Timestamp.fromDate(istInstantFromWall(DateTime(2026, month, d, h, m)));

/// Seeds `companies/a/activity/{id}` as the writer would store it.
Future<void> seedActivity(
  FakeFirebaseFirestore db,
  String id, {
  String type = 'paymentRecorded',
  List<String>? categories,
  String actorUid = kBalaUid,
  String actorName = 'Bala',
  String actorRole = 'owner',
  required Timestamp occurredAt,
  Timestamp? recordedAt,
  String subjectKind = 'contract',
  String subjectLabel = 'Loan #24 · Meena S.',
  String? contractId = 'c-24',
  String? borrowerId,
  int? loanNo = 24,
  int? amountPaise = 250000,
  String? mode = 'upi',
  String? reason,
  List<Map<String, Object?>>? changes,
}) => db.doc('companies/a/activity/$id').set(<String, Object?>{
  'type': type,
  'categories': categories ?? <String>[_primary(type)],
  'actorUid': actorUid,
  'actorName': actorName,
  'actorRole': actorRole,
  'occurredAt': occurredAt,
  'recordedAt': recordedAt ?? occurredAt,
  'deviceId': 'dev',
  'subjectKind': subjectKind,
  'subjectId': contractId ?? borrowerId ?? 'x',
  'subjectLabel': subjectLabel,
  'contractId': ?contractId,
  'borrowerId': ?borrowerId,
  'loanNo': ?loanNo,
  'amountPaise': ?amountPaise,
  'mode': ?mode,
  'reason': ?reason,
  'changes': ?changes,
  'schemaVersion': 1,
});

String _primary(String type) => switch (type) {
  'loanCreated' ||
  'loanOnboarded' ||
  'loanRolledOver' ||
  'loanCancelled' => 'loans',
  'paymentRecorded' ||
  'paymentReversed' ||
  'waiverRecorded' ||
  'openingBalanceReversed' ||
  'onboardingRepaired' => 'money',
  'borrowerAdded' ||
  'borrowerEdited' ||
  'borrowerArchived' ||
  'installmentRescheduled' => 'borrowers',
  _ => 'team',
};

/// A borrower edit by Bala: locality and phone before → after.
Future<void> seedBorrowerEdit(
  FakeFirebaseFirestore db,
  String id, {
  required Timestamp at,
  String actorUid = kBalaUid,
  String actorName = 'Bala',
}) => seedActivity(
  db,
  id,
  type: 'borrowerEdited',
  actorUid: actorUid,
  actorName: actorName,
  occurredAt: at,
  subjectKind: 'borrower',
  subjectLabel: 'Meena S.',
  contractId: null,
  borrowerId: 'b-1',
  loanNo: null,
  amountPaise: null,
  mode: null,
  changes: <Map<String, Object?>>[
    <String, Object?>{
      'field': 'Locality',
      'before': 'Gandhi Nagar',
      'after': 'Anna Nagar',
    },
    <String, Object?>{
      'field': 'Phone',
      'before': '+91 98450 12890',
      'after': '+91 98450 12999',
    },
  ],
);

/// Asha (owner of "A Co") with co-owner Bala and collector Cole, at
/// [width]; stays on the dashboard.
Future<AuthHarness> pumpActivityApp(
  WidgetTester tester, {
  double width = 400,
  double height = 1400,
  double textScale = 1,
  String role = 'owner',
  Future<void> Function(FakeFirebaseFirestore db)? seed,
}) async {
  final h = await pumpSettingsApp(
    tester,
    width: width,
    height: height,
    textScale: textScale,
    role: role,
    owners: role == 'owner'
        ? const <String>[kAshaUid, kBalaUid]
        : const <String>[kBalaUid],
    otherMembers: const <String>[kBalaUid, kColeUid],
    openSettings: false,
  );
  if (seed != null) {
    await tester.runAsync(() => seed(h.db));
    await settle(tester);
  }
  return h;
}

ProviderContainer appContainer(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(App)));

Finder bell() => find.byKey(const ValueKey<String>('activity_bell'));

Finder badgeLabel() =>
    find.byKey(const ValueKey<String>('activity_badge_label'));

/// The badge text, or null when no label is shown.
String? badgeText(WidgetTester tester) {
  final f = badgeLabel();
  if (f.evaluate().isEmpty) return null;
  return tester.widget<Text>(f).data;
}

Future<void> openActivity(WidgetTester tester) async {
  await tester.tap(bell());
  await settle(tester);
}
