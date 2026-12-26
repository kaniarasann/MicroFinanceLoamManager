// UX redesign Sprint 5, Task 12: the rebuilt Loan detail (IA § 7.2).
// SummaryHeader + one NoticeStack + PrimaryActionBar + DetailTabs, for
// upfront and interest loans, with the legacy gates and figures.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nordic_ledger/core/money/inr_format.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/domain/ledger/ledger.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/contracts/application/contract_notices.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/contracts/presentation/screens/contract_detail_screen.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/contract_header_card.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/contract_notice_list.dart';
import 'package:nordic_ledger/features/contracts/presentation/widgets/loan_summary_header.dart';

import '../../domain/ledger/ledger_fixtures.dart' as lf;
import '../../domain/ledger/promise_fixtures.dart';
import 'contract_test_support.dart';
import 'contract_widget_harness.dart';
import 'interest_widget_harness.dart' as iw;
import 'loan_detail_test_helpers.dart';
import 'onboarded_contract_detail_test.dart' show onboardedSeed;

/// A plain upfront loan view for the notice-list table test.
ContractView _plainView() {
  final c = lf.makeContract();
  final inst = lf.scheduleFor(c);
  return ContractView(
    projection: projectAny(
      contract: c,
      installments: inst,
      transactions: const <LedgerTransaction>[],
      today: lf.d(2023, 11, 1),
    ),
    installments: inst,
    transactions: const <LedgerTransaction>[],
  );
}

ContractNotice _notice(ContractNoticeKind kind, {NoticeAction? action}) =>
    ContractNotice(
      kind: kind,
      severity: noticeSeverityOf(kind),
      tone: switch (noticeSeverityOf(kind)) {
        NoticeSeverity.terminal || NoticeSeverity.risk => NoticeTone.overdue,
        NoticeSeverity.promise || NoticeSeverity.review => NoticeTone.upcoming,
        NoticeSeverity.provenance => NoticeTone.info,
        NoticeSeverity.info => NoticeTone.neutral,
      },
      title: 'Title ${kind.name}',
      body: 'Body.',
      action: action,
    );

Future<void> _pumpList(
  WidgetTester tester,
  List<ContractNotice> notices, {
  bool expanded = false,
}) async {
  final router = GoRouter(
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext c, GoRouterState s) => Scaffold(
          body: ListView(
            children: <Widget>[
              ContractNoticeList(
                view: _plainView(),
                notices: notices,
                expanded: expanded,
              ),
            ],
          ),
        ),
      ),
      GoRoute(
        path: '/contracts/:id',
        builder: (BuildContext c, GoRouterState s) =>
            Text('Loan ${s.pathParameters['id']}'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(theme: AppTheme.light, routerConfig: router),
  );
  await tester.pump();
}

/// Every Text on screen (plain or rich), for figure checks.
List<String> _texts(WidgetTester tester) => <String>[
  for (final t in tester.widgetList<Text>(find.byType(Text)))
    t.data ?? t.textSpan?.toPlainText() ?? '',
];

/// ₹ amounts and civil dates inside [texts].
Set<String> _figures(Iterable<String> texts) {
  final re = RegExp(r'₹[0-9,]+|\d{1,2} [A-Z][a-z]{2} \d{4}');
  return <String>{
    for (final t in texts)
      for (final m in re.allMatches(t)) m.group(0)!,
  };
}

const List<String> _sharedMenuKeys = <String>[
  'promise_to_pay',
  'menu_reschedule',
  'menu_add_attachment',
];

void main() {
  group('NoticeStack: one test per ContractNoticeKind', () {
    for (final kind in ContractNoticeKind.values) {
      if (kind == ContractNoticeKind.openPromise) continue; // real data below
      testWidgets('${kind.name}: inline on top, the rest behind "n more"', (
        WidgetTester tester,
      ) async {
        // A lower-ranked companion (or a higher one for the last kinds).
        final other = kind == ContractNoticeKind.deferred
            ? ContractNoticeKind.cancelled
            : ContractNoticeKind.deferred;
        final list = <ContractNotice>[_notice(kind), _notice(other)];
        await _pumpList(tester, list);
        expect(find.byKey(k(noticeKeyOf(kind))), findsOneWidget);
        expect(find.text('Title ${kind.name} Body.'), findsOneWidget);
        expect(find.byKey(k(noticeKeyOf(other))), findsNothing);
        expect(find.text('1 more notice'), findsOneWidget);
        await expandNotices(tester);
        expect(find.byKey(k(noticeKeyOf(other))), findsOneWidget);
        // Alone, a notice renders without the "more" row.
        await _pumpList(tester, <ContractNotice>[_notice(kind)]);
        expect(find.byKey(k(noticeKeyOf(kind))), findsOneWidget);
        expect(find.textContaining('more notice'), findsNothing);
      });
    }

    testWidgets('expanded windows show every notice inline', (
      WidgetTester tester,
    ) async {
      await _pumpList(tester, <ContractNotice>[
        _notice(ContractNoticeKind.overdue),
        _notice(ContractNoticeKind.excess),
        _notice(ContractNoticeKind.cancelled),
      ], expanded: true);
      expect(find.byKey(k('overdue_banner')), findsOneWidget);
      expect(find.byKey(k('excess_banner')), findsOneWidget);
      expect(find.byKey(k('cancelled_note')), findsOneWidget);
    });

    testWidgets('a rollover link navigates to the linked loan', (
      WidgetTester tester,
    ) async {
      await _pumpList(tester, <ContractNotice>[
        _notice(
          ContractNoticeKind.rolledOverTo,
          action: const NoticeAction(
            type: NoticeActionType.openLinkedLoan,
            label: 'View rolled-over loan',
            contractId: 'c9',
          ),
        ),
      ]);
      await tester.tap(find.byKey(k('rolled_over_to')));
      await tester.pumpAndSettle();
      expect(find.text('Loan c9'), findsOneWidget);
    });

    testWidgets('owner actions render as buttons; a disabled one is off', (
      WidgetTester tester,
    ) async {
      await _pumpList(tester, <ContractNotice>[
        _notice(
          ContractNoticeKind.onboardingIncomplete,
          action: const NoticeAction(
            type: NoticeActionType.addMissingOnboardingPayment,
            label: 'Waiting for sync…',
            enabled: false,
          ),
        ),
        _notice(
          ContractNoticeKind.cancelUnfinished,
          action: const NoticeAction(
            type: NoticeActionType.finishCancelling,
            label: 'Finish cancelling',
          ),
        ),
      ], expanded: true);
      final add = tester.widget<OutlinedButton>(
        find.byKey(k('add_missing_onboarding_payment')),
      );
      expect(add.onPressed, isNull);
      final finish = tester.widget<OutlinedButton>(
        find.byKey(k('finish_cancelling')),
      );
      expect(finish.onPressed, isNotNull);
      expect(
        tester.getSize(find.byKey(k('finish_cancelling'))).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
    });

    testWidgets('openPromise: the open promise card is in the stack', (
      WidgetTester tester,
    ) async {
      final seed = stitchSeed();
      seed.promises.add(
        promiseDoc(
          'pr1',
          contractId: 'c1',
          amount: rs(14000),
          recordedOn: kStitchToday,
          promisedOn: d(2023, 12, 5),
          loanNo: 4,
        ),
      );
      await pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: seed,
        today: kStitchToday,
      );
      // A full hold: nothing overdue, the promise is the top notice.
      expect(find.byKey(k('open_promise_notice')), findsOneWidget);
      expect(find.byKey(k('overdue_banner')), findsNothing);
    });
  });

  group('overflow gates (legacy role gates)', () {
    Future<Set<String>> menuKeys(WidgetTester tester, String opener) async {
      await tester.tap(find.byKey(k(opener)));
      await tester.pumpAndSettle();
      final keys = <String>{
        for (final e in find.byType(PopupMenuItem<int>).evaluate())
          if (e.widget.key case final ValueKey<String> key) key.value,
        for (final e in find.byType(MenuItemButton).evaluate())
          if (e.widget.key case final ValueKey<String> key) key.value,
      };
      await closeLoanMenu(tester);
      return keys;
    }

    testWidgets('upfront owner: promise, reschedule, rollover, reverse, '
        'attachment, rename, cancel', (WidgetTester tester) async {
      await pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: stitchSeed(),
        today: kStitchToday,
      );
      final expected = <String>{
        ..._sharedMenuKeys,
        'menu_rollover',
        'menu_reverse_payment',
        'menu_rename_loan',
        'cancel_loan',
      };
      // Sprint 6 gate: one ⋮ only (the action bar's); the app bar has none.
      expect(find.byKey(k('contract_menu')), findsNothing);
      expect(find.byKey(k('action_bar_overflow')), findsOneWidget);
      expect(await menuKeys(tester, 'action_bar_overflow'), expected);
    });

    testWidgets('upfront collector: promise, reschedule, attachment only', (
      WidgetTester tester,
    ) async {
      await pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: stitchSeed(),
        today: kStitchToday,
        role: Role.collector,
      );
      expect(
        await menuKeys(tester, 'action_bar_overflow'),
        _sharedMenuKeys.toSet(),
      );
      expect(find.byKey(k('record_repayment')), findsOneWidget);
    });

    testWidgets('onboarded owner: reverse opening balance and cancel '
        'onboarded loan, never "Cancel loan"', (WidgetTester tester) async {
      await pumpContracts(
        tester,
        initial: '/contracts/onb',
        height: 4400,
        seed: onboardedSeed(),
      );
      final keys = await menuKeys(tester, 'action_bar_overflow');
      expect(keys, contains('reverse_opening_balance'));
      expect(keys, contains('cancel_onboarded_loan'));
      expect(keys, isNot(contains('cancel_loan')));
    });

    for (final role in <Role>[Role.owner, Role.collector]) {
      testWidgets('interest ${role.name}: no Reschedule; owner rate and '
          'interest actions', (WidgetTester tester) async {
        await iw.pumpInterest(
          tester,
          contract: iw.interestLoan(),
          today: iw.day(2026, 12, 28),
          txs: iw.referenceTxs(),
          role: role,
        );
        final keys = await menuKeys(tester, 'action_bar_overflow');
        expect(keys, isNot(contains('menu_reschedule')));
        // Interest loans are not rolled over (Record payment had no entry).
        expect(keys, isNot(contains('menu_rollover')));
        if (role == Role.owner) {
          expect(keys, contains('menu_change_rate'));
          expect(keys, contains('menu_interest_actions'));
          expect(keys, contains('menu_rename_loan'));
        } else {
          expect(keys, <String>{'promise_to_pay', 'menu_add_attachment'});
        }
      });
    }

    testWidgets('a closed loan: no Record payment, the ⋮ keeps Rename', (
      WidgetTester tester,
    ) async {
      await pumpContracts(
        tester,
        initial: '/contracts/onb',
        height: 4400,
        seed: onboardedSeed(status: ContractStatus.closed),
      );
      expect(find.byKey(k('record_repayment')), findsNothing);
      expect(find.byKey(k('loan_action_bar')), findsNothing);
      // The ⋮-only bar sits inline (no sticky bottom bar) and is the only ⋮.
      expect(find.byKey(k('loan_overflow_bar')), findsOneWidget);
      expect(find.byKey(k('contract_menu')), findsNothing);
      expect(
        await menuKeys(tester, 'action_bar_overflow'),
        contains('menu_rename_loan'),
      );
    });
  });

  group('tabs', () {
    testWidgets('Files has "Add" on the tab (2 taps to the picker)', (
      WidgetTester tester,
    ) async {
      await pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: stitchSeed(),
        today: kStitchToday,
        role: Role.collector,
      );
      await openLoanTab(tester, 'Files');
      final add = find.byKey(k('attachment_add'));
      expect(add, findsOneWidget);
      expect(tester.widget<OutlinedButton>(add).onPressed, isNotNull);
    });

    testWidgets('History links to the timeline; Schedule has the rows', (
      WidgetTester tester,
    ) async {
      await pumpContracts(
        tester,
        initial: '/contracts/c1',
        seed: stitchSeed(),
        today: kStitchToday,
      );
      // Overview by default: key terms, no rows.
      expect(find.byKey(k('loan_key_terms')), findsOneWidget);
      expect(find.byKey(k('row_1')), findsNothing);
      await openLoanTab(tester, 'Schedule');
      expect(find.byKey(k('row_1')), findsOneWidget);
      expect(find.byKey(k('timeline_filter_all')), findsOneWidget);
      await openLoanTab(tester, 'History');
      expect(find.byKey(k('history_open_timeline')), findsOneWidget);
      expect(find.byKey(k('payment_ledger')), findsOneWidget);
    });
  });

  group('layout', () {
    for (final (width, scale) in <(double, double)>[(360, 1.3), (1280, 1.3)]) {
      testWidgets('closed loan @${width.toInt()} ×$scale: the only ⋮ is '
          'inline and its menu fits', (WidgetTester tester) async {
        await pumpContracts(
          tester,
          initial: '/contracts/onb',
          width: width,
          height: 2400,
          textScale: scale,
          seed: onboardedSeed(status: ContractStatus.closed),
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(k('contract_menu')), findsNothing);
        final overflow = find.byKey(k('action_bar_overflow'));
        expect(overflow, findsOneWidget);
        // In the page (no sticky bottom bar on a closed loan), inside the
        // right margin, at least 48dp.
        final r = tester.getRect(overflow);
        expect(r.right, lessThanOrEqualTo(width - 16));
        expect(r.height, greaterThanOrEqualTo(48));
        await tester.tap(overflow);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(k('menu_rename_loan')), findsOneWidget);
      });
    }

    for (final (width, scale) in <(double, double)>[
      (360, 1),
      (360, 1.3),
      (1280, 1),
      (1280, 1.3),
    ]) {
      testWidgets('upfront @${width.toInt()} ×$scale: every tab, no overflow', (
        WidgetTester tester,
      ) async {
        await pumpContracts(
          tester,
          initial: '/contracts/onb',
          width: width,
          height: 2400,
          textScale: scale,
          seed: onboardedSeed(dropLast: true),
        );
        expect(tester.takeException(), isNull);
        final expanded = width >= 840;
        // Two notices: overdue + onboarding incomplete.
        expect(find.byKey(k('overdue_banner')), findsOneWidget);
        expect(
          find.byKey(k('onboarding_incomplete_banner')),
          expanded ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('1 more notice'),
          expanded ? findsNothing : findsOneWidget,
        );
        expect(
          find.byKey(
            k(expanded ? 'contract_summary_pane' : 'contract_timeline_pane'),
          ),
          findsOneWidget,
        );
        // Compact: the bar is sticky at the bottom; expanded: inline.
        final bar = find.byKey(k('loan_action_bar'));
        expect(bar, findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(k('contract_summary_pane')),
            matching: bar,
          ),
          expanded ? findsOneWidget : findsNothing,
        );
        expect(
          tester.getSize(find.byKey(k('record_repayment'))).height,
          greaterThanOrEqualTo(AppSizes.minTouchTarget),
        );
        for (final tab in <String>[
          'Schedule',
          'History',
          'Files',
          'Overview',
        ]) {
          await openLoanTab(tester, tab);
          expect(tester.takeException(), isNull, reason: tab);
        }
        await openHowItWorks(tester);
        expect(find.byKey(k('extension_note')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets(
        'interest @${width.toInt()} ×$scale: every tab, no overflow',
        (WidgetTester tester) async {
          await iw.pumpInterest(
            tester,
            contract: iw.interestLoan(),
            today: iw.day(2026, 12, 28),
            txs: iw.referenceTxs(),
            width: width,
            height: 2400,
            textScale: scale,
          );
          expect(tester.takeException(), isNull);
          expect(find.byKey(k('interest_header')), findsOneWidget);
          for (final tab in <String>[
            'Schedule',
            'History',
            'Files',
            'Overview',
          ]) {
            await openLoanTab(tester, tab);
            expect(tester.takeException(), isNull, reason: tab);
          }
          await openHowItWorks(tester);
          expect(find.byKey(k('interest_note')), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('figure parity with the old header card', () {
    for (final (name, initial, seedOf)
        in <(String, String, LedgerSeed Function())>[
          ('Stitch loan', '/contracts/c1', stitchSeed),
          ('onboarded loan', '/contracts/onb', onboardedSeed),
        ]) {
      testWidgets('$name: every ₹ figure and date of ContractHeaderCard is '
          'on the header or Overview', (WidgetTester tester) async {
        await pumpContracts(
          tester,
          initial: initial,
          height: 4400,
          seed: seedOf(),
          today: name == 'Stitch loan' ? kStitchToday : null,
        );
        final element = tester.element(find.byType(ContractDetailScreen));
        final id = initial.split('/').last;
        final view = ProviderScope.containerOf(
          element,
        ).read(contractViewProvider(id)).value!;
        final shown = _figures(_texts(tester));
        // Balance is the projection's outstanding (the old footer figure).
        expect(
          find.descendant(
            of: find.byType(LoanSummaryHeader),
            matching: find.text(formatInr(view.projection.outstanding)),
          ),
          findsOneWidget,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                child: ContractHeaderCard(projection: view.projection),
              ),
            ),
          ),
        );
        final old = _figures(_texts(tester));
        expect(old, isNotEmpty);
        expect(shown, containsAll(old));
      });
    }
  });
}
