import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/company/application/members_providers.dart';
import 'package:nordic_ledger/features/company/data/invite_share_service.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/contracts/data/contract_repository.dart';
import 'package:nordic_ledger/features/contracts/presentation/screens/contract_detail_screen.dart';
import 'package:nordic_ledger/features/payments/presentation/screens/record_payment_sheet.dart';
import 'package:url_launcher/url_launcher.dart';

import 'contract_widget_harness.dart' show pumpFrames;
import 'interest_test_support.dart';

export 'contract_widget_harness.dart' show k, pumpFrames, typeInto;
export 'interest_test_support.dart';

/// One owner action captured by [FakeEventActions].
final class EventCall {
  const EventCall(this.kind, {this.date, this.bps, this.text, this.eventId});

  final String kind;
  final CivilDate? date;
  final int? bps;
  final String? text;
  final String? eventId;

  @override
  String toString() => 'EventCall($kind, $date, $bps, $text, $eventId)';
}

/// Records [ContractEventActions] calls instead of writing.
final class FakeEventActions implements ContractEventActions {
  final List<EventCall> calls = <EventCall>[];

  Future<LedgerWriteResult> _ok(EventCall c) async {
    calls.add(c);
    return const LedgerWriteResult('ev-new', WriteOutcome.synced);
  }

  @override
  Future<LedgerWriteResult> changeRate({
    required ContractView view,
    required CivilDate effectiveFrom,
    required int newRateBps,
    String? note,
  }) =>
      _ok(EventCall('rate', date: effectiveFrom, bps: newRateBps, text: note));

  @override
  Future<LedgerWriteResult> waiveInterest({
    required ContractView view,
    required CivilDate periodDueDate,
    required String reason,
  }) => _ok(EventCall('waive', date: periodDueDate, text: reason));

  @override
  Future<LedgerWriteResult> capitaliseInterest({
    required ContractView view,
    required CivilDate periodDueDate,
    String? note,
  }) => _ok(EventCall('capitalise', date: periodDueDate, text: note));

  @override
  Future<LedgerWriteResult> deferInterest({
    required ContractView view,
    required CivilDate periodDueDate,
    String? note,
  }) => _ok(EventCall('defer', date: periodDueDate, text: note));

  @override
  Future<LedgerWriteResult> reverseEvent({
    required ContractView view,
    required String eventId,
    required String reason,
  }) => _ok(EventCall('reverse', eventId: eventId, text: reason));
}

/// Pumps `/contracts/:id` (+ `pay`) at [initial] for interest loan
/// [contract] with [txs] / [events] on fake Firestore, "today" [today].
Future<FakeFirebaseFirestore> pumpInterest(
  WidgetTester tester, {
  required Contract contract,
  required CivilDate today,
  List<LedgerTransaction> txs = const <LedgerTransaction>[],
  List<ContractEvent> events = const <ContractEvent>[],
  String initial = '/contracts/c1',
  double width = 400,
  double height = 3200,
  Role role = Role.owner,
  double textScale = 1,
  FakeEventActions? actions,
  FakeFirebaseFirestore? firestore,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.reset);
  final db = firestore ?? FakeFirebaseFirestore();
  await tester.runAsync(
    () => seedInterest(db, contract, txs: txs, events: events),
  );
  final router = GoRouter(
    initialLocation: initial,
    routes: <RouteBase>[
      GoRoute(
        path: '/contracts/:id',
        builder: (BuildContext c, GoRouterState s) =>
            ContractDetailScreen(contractId: s.pathParameters['id']!),
        routes: <RouteBase>[
          GoRoute(
            path: 'pay',
            pageBuilder: (BuildContext c, GoRouterState s) =>
                recordPaymentPage(s),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...contractOverrides(db, role: role, today: today),
        inviteShareServiceProvider.overrideWithValue(
          InviteShareService(launch: (Uri uri, LaunchMode mode) async => true),
        ),
        if (actions != null)
          contractEventActionsProvider.overrideWithValue(actions),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        builder: (BuildContext c, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            c,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await pumpFrames(tester);
  return db;
}
