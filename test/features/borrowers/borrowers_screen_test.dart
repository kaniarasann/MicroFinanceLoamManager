import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/core/platform/contact_picker.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/borrowers/presentation/screens/borrower_profile_screen.dart';
import 'package:nordic_ledger/features/borrowers/presentation/screens/borrowers_screen.dart';
import 'package:nordic_ledger/features/borrowers/data/borrower_repository.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_form.dart';
import 'package:nordic_ledger/features/borrowers/presentation/widgets/borrower_list_pane.dart';
import 'package:nordic_ledger/features/contracts/presentation/screens/contract_placeholder_screen.dart';

import 'borrower_test_support.dart';
import 'profile_test_helpers.dart';

Key k(String v) => ValueKey<String>(v);

/// Returns [next] (a [PickedContact], null for cancel, or an exception).
final class _FakeContactPicker implements ContactPicker {
  Object? next;
  int calls = 0;

  @override
  Future<PickedContact?> pickPhone() async {
    calls++;
    final n = next;
    if (n is Completer<PickedContact?>) return n.future;
    if (n is Exception) throw n;
    return n as PickedContact?;
  }
}

Future<FakeFirebaseFirestore> pumpBorrowers(
  WidgetTester tester, {
  required double width,
  Role role = Role.owner,
  LedgerSeed? seed,
  LaunchLog? launches,
  double textScale = 1,
  FakeFirebaseFirestore? firestore,
  List<Override> extraOverrides = const <Override>[],
}) async {
  tester.view.devicePixelRatio = 1;
  // 2400 tall: the profile's Reliability card (Sprint 6 Task 13) sits above
  // the tabs, and the lazy list must still build the loan cards.
  tester.view.physicalSize = Size(width, 2400);
  addTearDown(tester.view.reset);
  final db = firestore ?? FakeFirebaseFirestore();
  if (seed != null) await tester.runAsync(() => seed.writeTo(db));
  final router = GoRouter(
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext c, GoRouterState s) =>
            const Scaffold(body: BorrowersScreen()),
      ),
      GoRoute(
        path: '/borrowers/:id',
        builder: (BuildContext c, GoRouterState s) =>
            BorrowerProfileScreen(borrowerId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/contracts/new',
        builder: (BuildContext c, GoRouterState s) =>
            ContractPlaceholderScreen.newLoan(
              borrowerId: s.uri.queryParameters['borrowerId'],
            ),
      ),
      GoRoute(
        path: '/contracts/:id',
        builder: (BuildContext c, GoRouterState s) =>
            ContractPlaceholderScreen.detail(
              contractId: s.pathParameters['id']!,
            ),
        routes: <RouteBase>[
          GoRoute(
            path: 'pay',
            builder: (BuildContext c, GoRouterState s) =>
                ContractPlaceholderScreen.payment(
                  contractId: s.pathParameters['id']!,
                ),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...borrowerOverrides(db, role: role, launches: launches),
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

Future<void> pumpFrames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('empty states', () {
    testWidgets('owner: "Add your first borrower" with an add button', (
      WidgetTester tester,
    ) async {
      await pumpBorrowers(tester, width: 400);
      expect(find.text('Add your first borrower'), findsOneWidget);
      expect(find.byKey(k('borrowers_empty_add')), findsOneWidget);
      expect(find.byKey(k('borrowers_add')), findsOneWidget);
    });

    testWidgets('collector: "No borrowers yet", no add controls', (
      WidgetTester tester,
    ) async {
      await pumpBorrowers(tester, width: 400, role: Role.collector);
      expect(find.text('No borrowers yet'), findsOneWidget);
      expect(find.byKey(k('borrowers_empty_add')), findsNothing);
      expect(find.byKey(k('borrowers_add')), findsNothing);
    });
  });

  for (final width in <double>[400, 1200]) {
    final w = width.toInt();
    testWidgets('list rows and search @$w', (WidgetTester tester) async {
      await pumpBorrowers(tester, width: width, seed: listFixture());
      expect(find.text('Search name or phone'), findsOneWidget);
      for (final label in <String>[
        'All',
        'Active only',
        'Due this week',
        'Overdue',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Anita Sharma'), findsOneWidget);
      expect(find.text('+91 98450 12890'), findsOneWidget);
      expect(find.text('2 active loans'), findsOneWidget);
      expect(find.text('₹1,35,000'), findsOneWidget);
      expect(find.text('Overdue 7d'), findsOneWidget);
      expect(find.text('No active loan'), findsOneWidget);

      await tester.enterText(find.byKey(k('borrowers_search')), '99001');
      await pumpFrames(tester);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('Anita Sharma'), findsNothing);

      await tester.enterText(find.byKey(k('borrowers_search')), '');
      await pumpFrames(tester);
      await tester.ensureVisible(find.byKey(k('filter_overdue')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(k('filter_overdue')));
      await pumpFrames(tester);
      expect(find.text('Anita Sharma'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsNothing);
    });

    // Owner feedback (live S.P. Finance): a pick that outlasts the auto-lock
    // comes back after the Borrowers screen is gone (the lock replaced it).
    // The number is kept, so Borrowers opens already searched.
    testWidgets('a pick that lands after the screen left is kept @$w', (
      WidgetTester tester,
    ) async {
      final picker = _FakeContactPicker();
      final pick = Completer<PickedContact?>();
      picker.next = pick;
      await pumpBorrowers(
        tester,
        width: width,
        seed: listFixture(),
        extraOverrides: <Override>[
          contactPickerProvider.overrideWithValue(picker),
        ],
      );
      await tester.tap(find.byKey(BorrowerListPane.searchContactKey));
      await tester.pump();
      // The lock takes the user off Borrowers while the picker is open.
      final router = GoRouter.of(tester.element(find.byType(BorrowersScreen)));
      router.go('/contracts/new');
      await tester.pumpAndSettle();
      expect(find.byType(BorrowersScreen), findsNothing);

      pick.complete(
        const PickedContact(name: 'Ravi', rawNumber: '+91 99 00 112233'),
      );
      await pumpFrames(tester);
      expect(tester.takeException(), isNull);

      router.go('/');
      await tester.pumpAndSettle();
      await pumpFrames(tester);
      expect(find.text('99001 12233'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('Anita Sharma'), findsNothing);
    });

    testWidgets('search by a phone-book contact @$w', (
      WidgetTester tester,
    ) async {
      final picker = _FakeContactPicker();
      await pumpBorrowers(
        tester,
        width: width,
        seed: listFixture(),
        extraOverrides: <Override>[
          contactPickerProvider.overrideWithValue(picker),
        ],
      );
      final button = find.byKey(BorrowerListPane.searchContactKey);
      expect(button, findsOneWidget);
      expect(find.byTooltip(BorrowerListPane.searchContactLabel), findsOne);

      // A raw contact number (0 prefix, dashes) is normalised and searched.
      picker.next = const PickedContact(
        name: 'Ravi',
        rawNumber: '099001-12233',
      );
      await tester.tap(button);
      await pumpFrames(tester);
      expect(find.text('99001 12233'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsOneWidget);
      expect(find.text('Anita Sharma'), findsNothing);
      // With text in the field the button becomes Clear.
      expect(button, findsNothing);
      await tester.tap(find.byTooltip('Clear search'));
      await pumpFrames(tester);
      expect(find.text('Anita Sharma'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsOneWidget);

      // Cancel leaves the search empty.
      picker.next = null;
      await tester.tap(button);
      await pumpFrames(tester);
      expect(picker.calls, 2);
      expect(find.text('Anita Sharma'), findsOneWidget);
      expect(find.text('Ravi Kumar'), findsOneWidget);

      // A failure explains itself and never crashes.
      picker.next = const ContactPickerException(
        ContactPickerErrorCode.queryFailed,
      );
      await tester.tap(button);
      await pumpFrames(tester);
      expect(find.text(contactUnreadableMessage), findsOneWidget);
      expect(find.text('Anita Sharma'), findsOneWidget);
    });

    testWidgets('profile: tiles, tabs, cards, receipts @$w', (
      WidgetTester tester,
    ) async {
      final launches = LaunchLog();
      await pumpBorrowers(
        tester,
        width: width,
        seed: listFixture(),
        launches: launches,
      );
      if (width >= 840) {
        expect(find.text('Select a borrower'), findsOneWidget);
      }
      await tester.tap(find.byKey(k('borrower_row_b1')));
      await tester.pumpAndSettle();
      await pumpFrames(tester);

      if (width >= 840) {
        // Split view: list stays, selected row highlighted.
        expect(find.byKey(k('borrowers_list')), findsOneWidget);
        final row = tester.widget<Material>(
          find
              .descendant(
                of: find.byKey(k('borrower_row_b1')),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(row.color, AppColors.pressed);
        expect(
          (row.shape! as RoundedRectangleBorder).side.color,
          AppColors.primary,
        );
      } else {
        expect(find.byType(BorrowerProfileScreen), findsOneWidget);
      }

      // Header: name, phones, total outstanding and the active loan count.
      expect(find.byKey(k('borrower_summary_header')), findsOneWidget);
      expect(find.text('Total outstanding'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(k('borrower_active_count'))).data,
        '2 active loans',
      );
      expect(find.text('₹45,000'), findsWidgets);
      // S6 owner feedback: Call / WhatsApp are round header buttons; no
      // New loan / Existing loan rows.
      expect(find.byKey(k('borrower_call')), findsOneWidget);
      expect(find.byKey(k('borrower_existing_loan')), findsNothing);
      expect(find.text('Active (2)'), findsOneWidget);
      expect(find.text('Closed loans (1)'), findsOneWidget);
      expect(find.textContaining(RegExp('^Loan #04 · ₹')), findsOneWidget);
      expect(find.text('Due today'), findsOneWidget);
      expect(find.textContaining('· 1/10 cycles'), findsOneWidget);
      expect(find.text('10% cleared'), findsNWidgets(2)); // c1 and c2
      expect(find.byKey(k('record_c1')), findsOneWidget);
      expect(find.text('Record ₹10,000'), findsOneWidget);

      // The owner's FAB is Add loan only; Call / WhatsApp in the header.
      expect(find.text('Add loan'), findsOneWidget);
      await tapProfileAction(tester, 'borrower_whatsapp');
      expect(launches.launched.single.host, 'wa.me');
      await tapProfileAction(tester, 'borrower_call');
      expect(launches.launched.last.toString(), 'tel:+919845012890');

      await tester.ensureVisible(find.byKey(k('recent_receipts')));
      // The reversed payment t-c2-p2 (Bal ₹43,000) is not a receipt.
      expect(find.text('Bal ₹90,000'), findsOneWidget);
      expect(find.text('Bal ₹43,000'), findsNothing);
      expect(find.byKey(k('ledger_t-c2-p2')), findsNothing);

      await expandProfileSection(tester, 'ledger_section');
      expect(find.byKey(k('ledger_t-c2-rev')), findsOneWidget);
      // The ledger keeps it with its reversal (the audit trail).
      expect(find.byKey(k('ledger_t-c2-p2')), findsOneWidget);
      // The open ledger lists every payment, so the recent receipts hide:
      // no payment is shown twice.
      expect(find.byKey(k('recent_receipts')), findsNothing);
      expect(find.text('Recent receipts'), findsNothing);
      expect(find.text('Bal ₹90,000'), findsOneWidget);
      // Closing the ledger brings them back.
      await expandProfileSection(tester, 'ledger_section');
      expect(find.byKey(k('recent_receipts')), findsOneWidget);
      expect(find.text('Bal ₹90,000'), findsOneWidget);

      await expandProfileSection(tester, 'closed_section');
      expect(find.textContaining(RegExp('^Loan #02 · ₹')), findsOneWidget);
      expect(find.text('Rolled over → #04'), findsOneWidget);

      // Details: locality and the lifetime figures.
      await openProfileTab(tester, 'Details');
      expect(find.text('Anna Nagar'), findsOneWidget);
      expect(find.text('Lifetime lent'), findsOneWidget);
      expect(find.text('Collected'), findsOneWidget);
      expect(find.text('₹1,80,000'), findsOneWidget);

      await openProfileTab(tester, 'Loans');
      await tester.ensureVisible(find.byKey(k('rolled_link_c3')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(k('rolled_link_c3')));
      await tester.pumpAndSettle();
      expect(find.byKey(k('contract_detail_c1')), findsOneWidget);
    });
  }

  testWidgets('collector sees no add, edit or new-loan controls', (
    WidgetTester tester,
  ) async {
    await pumpBorrowers(
      tester,
      width: 1200,
      role: Role.collector,
      seed: listFixture(),
    );
    expect(find.byKey(k('borrowers_add')), findsNothing);
    await tester.tap(find.byKey(k('borrower_row_b1')));
    await pumpFrames(tester);
    // The ⋮ menu has no owner items for a collector.
    await openProfileMenu(tester);
    expect(find.byKey(k('borrower_edit')), findsNothing);
    expect(find.byKey(k('borrower_archive')), findsNothing);
    expect(find.byKey(k('borrower_existing_loan')), findsNothing);
    expect(find.byKey(k('borrower_add_attachment')), findsOneWidget);
    await tester.tapAt(Offset.zero);
    await pumpFrames(tester);
    // Collectors still call, message and record payments; no FAB.
    expect(find.byKey(k('borrower_new_loan')), findsNothing);
    expect(find.byKey(k('borrower_call')), findsOneWidget);
    expect(find.byKey(k('borrower_whatsapp')), findsOneWidget);
    expect(find.byKey(k('record_c1')), findsOneWidget);
    expect(find.byKey(k('combined_payment_button')), findsOneWidget);
  });

  testWidgets('owner: Record and New loan route to their placeholders', (
    WidgetTester tester,
  ) async {
    await pumpBorrowers(tester, width: 400, seed: listFixture());
    await tester.tap(find.byKey(k('borrower_row_b1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(k('record_c1')));
    await tester.pumpAndSettle();
    expect(find.byKey(k('contract_pay_c1')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await openProfileMenu(tester);
    // One loan entry: existing loans start from Add loan's page 1.
    expect(find.byKey(k('borrower_existing_loan')), findsNothing);
    await tester.tapAt(Offset.zero);
    await pumpFrames(tester);
    await tapProfileAction(tester, 'borrower_new_loan');
    await tester.pumpAndSettle();
    expect(find.byKey(k('contract_new_b1')), findsOneWidget);
  });

  group('borrower form', () {
    for (final width in <double>[400, 1200]) {
      testWidgets('validation and save @${width.toInt()}', (
        WidgetTester tester,
      ) async {
        final db = await pumpBorrowers(
          tester,
          width: width,
          seed: listFixture(),
        );
        await tester.tap(find.byKey(k('borrowers_add')));
        await tester.pumpAndSettle();
        expect(
          width < 600 ? find.byType(BottomSheet) : find.byType(Dialog),
          findsOneWidget,
        );

        // Empty name + bad phone.
        await tester.enterText(find.byKey(k('borrower_phone')), '12345');
        await tester.tap(find.byKey(k('borrower_save')));
        await tester.pump();
        expect(find.text("Enter the borrower's name."), findsOneWidget);
        expect(
          find.text('Enter a 10-digit Indian mobile number (starts with 6–9).'),
          findsOneWidget,
        );

        // 1-char name.
        await tester.enterText(find.byKey(k('borrower_name')), 'A');
        await tester.tap(find.byKey(k('borrower_save')));
        await tester.pump();
        expect(
          find.text('Name must be at least 2 characters.'),
          findsOneWidget,
        );

        // Duplicate phone warns and blocks saving.
        await tester.enterText(find.byKey(k('borrower_name')), 'Kavya Nair');
        await tester.enterText(find.byKey(k('borrower_phone')), '98450 12890');
        await tester.pump();
        expect(find.byKey(k('borrower_phone_duplicate')), findsOneWidget);
        expect(
          find.text('This mobile is already saved for Anita Sharma.'),
          findsOneWidget,
        );
        final save = tester.widget<FilledButton>(
          find.byKey(k('borrower_save')),
        );
        expect(save.onPressed, isNull);

        // A fresh number saves.
        await tester.enterText(find.byKey(k('borrower_phone')), '9123456780');
        await tester.pump();
        expect(find.byKey(k('borrower_phone_duplicate')), findsNothing);
        await tester.tap(find.byKey(k('borrower_save')));
        await tester.pumpAndSettle();
        await pumpFrames(tester);
        expect(find.byKey(k('borrower_form')), findsNothing);
        expect(find.text(BorrowerCopy.added), findsOneWidget);
        final docs = await tester.runAsync(
          () => db
              .collection('companies/$kCid/borrowers')
              .where('phoneE164', isEqualTo: '+919123456780')
              .get(),
        );
        expect(docs!.docs.single.data()['name'], 'Kavya Nair');
        expect(find.text('Kavya Nair'), findsWidgets);
      });
    }

    testWidgets('edit pre-fills and keeps its own number', (
      WidgetTester tester,
    ) async {
      await pumpBorrowers(tester, width: 1200, seed: listFixture());
      await tester.tap(find.byKey(k('borrower_row_b1')));
      await pumpFrames(tester);
      await tester.tap(find.byKey(k('borrower_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(k('borrower_edit')));
      await tester.pumpAndSettle();
      expect(find.text('Edit borrower'), findsOneWidget);
      final phone = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(k('borrower_phone')),
          matching: find.byType(TextField),
        ),
      );
      expect(phone.controller!.text, '98450 12890');
      expect(find.byKey(k('borrower_phone_duplicate')), findsNothing);
      await tester.enterText(find.byKey(k('borrower_locality')), 'Adyar');
      await tester.tap(find.byKey(k('borrower_save')));
      await tester.pumpAndSettle();
      await pumpFrames(tester);
      expect(find.text(BorrowerCopy.updated), findsOneWidget);
      await openProfileTab(tester, 'Details');
      expect(find.text('Adyar'), findsOneWidget);
    });

    test('queued writes say "Saved · will sync"', () {
      expect(
        BorrowerCopy.saved(WriteOutcome.queued, BorrowerCopy.added),
        'Saved · will sync',
      );
      expect(
        BorrowerCopy.saved(WriteOutcome.synced, BorrowerCopy.added),
        'Borrower added',
      );
    });
  });

  for (final role in <Role>[Role.owner, Role.collector]) {
    for (final width in <double>[360, 1200]) {
      testWidgets('list and profile survive text scale 1.3× @${width.toInt()} '
          '${role.name}', (WidgetTester tester) async {
        await pumpBorrowers(
          tester,
          width: width,
          role: role,
          seed: listFixture(),
          textScale: 1.3,
        );
        await tester.tap(find.byKey(k('borrower_row_b1')));
        await tester.pumpAndSettle();
        await pumpFrames(tester);
        expect(find.text('Total outstanding'), findsOneWidget);
        expect(tester.takeException(), isNull);
        for (final tab in <String>['Promises', 'Files', 'Details', 'Loans']) {
          await openProfileTab(tester, tab);
          expect(tester.takeException(), isNull, reason: tab);
        }
        await expandProfileSection(tester, 'closed_section');
        await expandProfileSection(tester, 'ledger_section');
        expect(tester.takeException(), isNull);
        await openProfileMenu(tester);
        expect(tester.takeException(), isNull);
        await tester.tapAt(Offset.zero);
        await pumpFrames(tester);
        expect(
          find.byKey(k('borrower_new_loan')),
          role == Role.owner ? findsOneWidget : findsNothing,
        );
      });
    }
  }
}
