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
import 'package:nordic_ledger/features/contracts/presentation/screens/contract_detail_screen.dart';
import 'package:nordic_ledger/features/payments/presentation/screens/record_payment_sheet.dart';
import 'package:nordic_ledger/features/rollover/presentation/screens/rollover_screen.dart';
import 'package:url_launcher/url_launcher.dart';

import '../contracts/contract_test_support.dart';
import '../contracts/contract_widget_harness.dart' show k, pumpFrames;

export '../contracts/contract_widget_harness.dart' show k, pumpFrames, typeInto;

/// The launched receipt URIs.
final List<Uri> launchedUris = <Uri>[];

/// Pumps `/contracts/:id` with the real `pay` (sheet / dialog page) and
/// `rollover` routes at [initial] on fake Firestore seeded with [seed]
/// (default: the Stitch contract viewed on 3 Dec 2023).
Future<FakeFirebaseFirestore> pumpPayments(
  WidgetTester tester, {
  String initial = '/contracts/c1/pay',
  double width = 400,
  double height = 2400,
  Role role = Role.owner,
  LedgerSeed? seed,
  CivilDate? today,
  List<Override> extraOverrides = const <Override>[],
  FakeFirebaseFirestore? firestore,
  double textScale = 1,
  Company? company,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.reset);
  launchedUris.clear();
  final db = firestore ?? FakeFirebaseFirestore();
  await tester.runAsync(() async {
    await seedCompany(db);
    await (seed ?? stitchSeed()).writeTo(db);
  });
  final router = GoRouter(
    initialLocation: initial,
    routes: <RouteBase>[
      GoRoute(
        path: '/home',
        builder: (BuildContext c, GoRouterState s) =>
            const Scaffold(body: Text('Home')),
      ),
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
          GoRoute(
            path: 'rollover',
            builder: (BuildContext c, GoRouterState s) =>
                RolloverScreen(contractId: s.pathParameters['id']!),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...contractOverrides(
          db,
          role: role,
          today: today ?? kStitchToday,
          company: company,
        ),
        inviteShareServiceProvider.overrideWithValue(
          InviteShareService(
            launch: (Uri uri, LaunchMode mode) async {
              launchedUris.add(uri);
              return true;
            },
          ),
        ),
        ...extraOverrides,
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

/// Lets a write and its snapshots settle (real async for fake Firestore).
Future<void> settleWrites(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await pumpFrames(tester);
}

/// Record payment: opens the "More options" section (date, mode, account,
/// reference, note, files, waive, roll over) when it is collapsed.
Future<void> openMoreOptions(WidgetTester tester) async {
  final section = find.byKey(k('more_options'));
  if (section.evaluate().isEmpty) return;
  // Open: its first field is on stage.
  if (find.byKey(k('pay_reference')).evaluate().isNotEmpty) return;
  final header = find
      .descendant(of: section, matching: find.byType(InkWell))
      .first;
  await tester.ensureVisible(header);
  await tester.pump();
  await tester.tap(header);
  await pumpFrames(tester);
}

/// Record payment (interest loans): opens the one-line split summary to
/// the full split card, when it is shown and still closed.
Future<void> openSplit(WidgetTester tester) async {
  if (find.byKey(k('interest_split')).evaluate().isNotEmpty) return;
  final line = find.byKey(k('split_summary'));
  if (line.evaluate().isEmpty) return;
  final tap = find.descendant(of: line, matching: find.byType(InkWell)).first;
  await tester.ensureVisible(tap);
  await tester.pump();
  await tester.tap(tap);
  await pumpFrames(tester);
}

/// Whether [key] is built but hidden in a collapsed section.
bool isHiddenOffstage(String key) =>
    find.byKey(k(key)).evaluate().isEmpty &&
    find.byKey(k(key), skipOffstage: false).evaluate().isNotEmpty;

/// Taps [key] after scrolling it into view (opening Record payment's
/// "More options" first when [key] is inside it).
Future<void> tapKey(WidgetTester tester, String key) async {
  if (isHiddenOffstage(key)) await openMoreOptions(tester);
  final f = find.byKey(k(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pump();
}
