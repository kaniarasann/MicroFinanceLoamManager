import 'dart:async';
import 'dart:typed_data';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/clock_provider.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/ledger/overdue_tracker.dart';
import 'package:nordic_ledger/domain/ledger/portfolio_metrics.dart'
    show PromisedLoan;
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/domain/reports/report_builder.dart';
import 'package:nordic_ledger/domain/reports/report_model.dart';
import 'package:nordic_ledger/domain/reports/report_range.dart';
import 'package:nordic_ledger/features/company/application/company_providers.dart';
import 'package:nordic_ledger/features/company/application/members_providers.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart';
import 'package:nordic_ledger/features/dashboard/application/portfolio_providers.dart';
import 'package:nordic_ledger/features/reports/application/report_exporter.dart';
import 'package:nordic_ledger/features/reports/application/report_providers.dart';
import 'package:nordic_ledger/features/reports/data/pdf_report_renderer.dart';
import 'package:nordic_ledger/features/reports/data/report_format.dart';
import 'package:nordic_ledger/features/reports/data/report_repository.dart';
import 'package:nordic_ledger/features/reports/presentation/screens/reports_screen.dart';
import 'package:nordic_ledger/features/reports/presentation/widgets/report_export_bar.dart';

import 'report_sample.dart';

/// Serves [data] for every range (or throws [error]) and records ranges.
class _FakeRepo extends ReportRepository {
  _FakeRepo(this.data, {this.error})
    : super(firestore: FakeFirebaseFirestore());

  final ReportData data;
  final Object? error;
  final List<ReportRange> ranges = <ReportRange>[];

  @override
  Future<ReportData> load(String cid, ReportRange range) async {
    ranges.add(range);
    if (error != null) throw error!;
    return data;
  }
}

class _Shared {
  _Shared(this.bytes, this.name, this.mime);
  final Uint8List bytes;
  final String name;
  final String mime;
}

class _Harness {
  _Harness({
    ReportData? data,
    Object? error,
    this.role = Role.owner,
    this.failExport = false,

    this.dueByDay = const <CivilDate, Money>{},
  }) : repo = _FakeRepo(data ?? sampleData(), error: error);

  final _FakeRepo repo;
  final Role role;
  final bool failExport;
  final List<PromisedLoan> promised = const <PromisedLoan>[];
  final Map<CivilDate, Money> dueByDay;
  final List<_Shared> shared = <_Shared>[];
  final List<ReportModel> pdfModels = <ReportModel>[];

  /// When set, the PDF render waits for it (to see the progress state).
  Completer<void>? pdfGate;
  late ProviderContainer container;

  // 30 Nov 2026, 18:20 IST: "This month" is 1–30 Nov.
  final FixedClock clock = FixedClock.ist(2026, 11, 30, 18, 20);

  List<Override> get overrides => <Override>[
    clockProvider.overrideWithValue(clock),
    currentRoleProvider.overrideWithValue(role),
    activeCompanyIdProvider.overrideWithValue(const AsyncData<String?>('co1')),
    activeCompanyNameProvider.overrideWithValue('Sri Lakshmi Finance'),
    ledgerActorNameProvider.overrideWithValue('Kani'),
    companyMembersProvider.overrideWith(
      (Ref ref) => Stream<List<Member>>.value(const <Member>[]),
    ),
    overdueLoansProvider.overrideWithValue(const <OverdueLoan>[]),
    // The ledger-wide providers (they would watch portfolioProvider).
    reportPromisedLoansProvider.overrideWithValue(promised),
    reportDueByDayProvider.overrideWith(
      (Ref ref, ReportRange range) => dueByDay,
    ),
    reportRepositoryProvider.overrideWithValue(repo),
    reportExporterProvider.overrideWithValue(
      ReportExporter(
        share: (Uint8List bytes, String name, String mime) async {
          if (failExport) throw StateError('share failed');
          shared.add(_Shared(bytes, name, mime));
        },
        loadFonts: () async => PdfFontBytes(
          regular: Uint8List(0),
          semiBold: Uint8List(0),
          headline: Uint8List(0),
        ),
        // The real PDF renderer is covered by pdf_report_renderer_test.
        runPdf: (PdfRenderJob job) async {
          pdfModels.add(job.model);
          await pdfGate?.future;
          return Uint8List.fromList(<int>[0x25, 0x50, 0x44, 0x46]);
        },
      ),
    ),
  ];

  Future<void> pump(
    WidgetTester tester, {
    double width = 400,
    double height = 2400,
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    container = ProviderContainer(overrides: overrides);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const ReportsScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  /// What the screen should show: the builder on the same rows.
  ReportModel expected({
    Set<ReportSection> sections = ReportSection.defaults,
  }) => buildReport(
    data: repo.data,
    range: ReportRange.thisMonth(const CivilDate(2026, 11, 30)),
    sections: sections,
    meta: ReportMeta(
      companyName: 'Sri Lakshmi Finance',
      generatedBy: 'Kani',
      generatedAt: clock.now,
    ),
  );
}

String _text(WidgetTester tester, String key) =>
    (tester.widget(find.byKey(ValueKey<String>(key))) as Text).data!;

void main() {
  group('compact (phone)', () {
    testWidgets('preview equals the builder output for This month', (
      WidgetTester tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);

      expect(find.text('Date range'), findsOneWidget);
      expect(find.text('Sections'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('report_preview')),
        findsOneWidget,
      );
      expect(
        h.repo.ranges.single,
        ReportRange.thisMonth(const CivilDate(2026, 11, 30)),
      );
      final headlines = reportHeadlines(h.expected());
      for (var i = 0; i < headlines.length; i++) {
        expect(_text(tester, 'report_headline_$i'), headlines[i].value);
      }
      expect(_text(tester, 'report_headline_2'), '₹1,86,450');
      // Labelled mode rows, not a bar.
      expect(
        find.byKey(const ValueKey<String>('report_mode_Cash')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('report_mode_UPI')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('report_mode_Bank')),
        findsOneWidget,
      );
      // Cancelled loan with reason and who.
      expect(
        find.textContaining('Duplicate entry, wrong borrower'),
        findsWidgets,
      );
      expect(find.textContaining('By Anita'), findsOneWidget);
      expect(find.textContaining('Voided'), findsNothing);
      // The sticky footer is only as tall as its buttons.
      expect(
        tester.getSize(find.byType(ReportExportBar)).height,
        lessThan(AppSizes.buttonHeight * 4),
      );
      expect(
        find.byKey(const ValueKey<String>('report_offline_banner')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Last month asks for October', (WidgetTester tester) async {
      final h = _Harness();
      await h.pump(tester);
      // Four chips scroll at phone width (Today was added in Sprint 7).
      await tester.ensureVisible(find.text('Last month'));
      await tester.pump();
      await tester.tap(find.text('Last month'));
      await tester.pump();
      await tester.pump();
      expect(
        h.repo.ranges.last,
        ReportRange.lastMonth(const CivilDate(2026, 11, 30)),
      );
      expect(
        find.byKey(const ValueKey<String>('report_range_span')),
        findsOneWidget,
      );
      expect(_text(tester, 'report_range_span'), '31 days');
    });

    testWidgets('custom range: from after to, then over 366 days, is '
        'rejected and export is disabled', (WidgetTester tester) async {
      final h = _Harness();
      await h.pump(tester);
      final c = h.container.read(reportRangeControllerProvider.notifier);

      c.setFrom(const CivilDate(2026, 12, 5));
      await tester.pump();
      expect(find.text(ReportRange.fromAfterToMessage), findsWidgets);
      final pdf = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('report_export_pdf')),
      );
      expect(pdf.onPressed, isNull);

      c
        ..setFrom(const CivilDate(2025, 11, 1))
        ..setTo(const CivilDate(2026, 11, 30));
      await tester.pump();
      expect(find.text(ReportRange.tooLongMessage), findsWidgets);

      c.setFrom(const CivilDate(2025, 12, 1));
      await tester.pump();
      await tester.pump();
      expect(find.text(ReportRange.tooLongMessage), findsNothing);
      expect(h.repo.ranges.last.days, 365);
      expect(
        h.container.read(reportRangeControllerProvider).kind,
        ReportRangeKind.custom,
      );
    });

    testWidgets('sections: summary is locked on; overdue toggles on', (
      WidgetTester tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      expect(find.text('8 selected'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('report_section_summary')),
      );
      await tester.pump();
      expect(find.text('8 selected'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('report_section_overdue')),
      );
      await tester.pump();
      expect(find.text('9 selected'), findsOneWidget);
      expect(
        h.container.read(reportSectionsControllerProvider),
        contains(ReportSection.overdue),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('report_section_rollovers')),
      );
      await tester.pump();
      expect(find.text('8 selected'), findsOneWidget);
    });

    testWidgets('Export PDF and Excel share with the right name and type', (
      WidgetTester tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);

      await tester.tap(find.byKey(const ValueKey<String>('report_export_pdf')));
      await tester.pump();
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('report_export_xlsx')),
      );
      await tester.pump();
      await tester.pump();

      expect(h.shared.map((_Shared s) => s.mime).toList(), <String>[
        'application/pdf',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      ]);
      expect(h.shared.map((_Shared s) => s.name).toList(), <String>[
        'NordicLedger_Sri_Lakshmi_Finance_2026-11-01_2026-11-30.pdf',
        'NordicLedger_Sri_Lakshmi_Finance_2026-11-01_2026-11-30.xlsx',
      ]);
      // The PDF got the previewed totals.
      expect(
        h.pdfModels.single.summary.collected,
        h.expected().summary.collected,
      );
      // The xlsx is a real zip ("PK").
      expect(h.shared[1].bytes.sublist(0, 2), <int>[0x50, 0x4B]);
    });

    testWidgets('a failed export shows a message and re-enables the buttons', (
      WidgetTester tester,
    ) async {
      final h = _Harness(failExport: true);
      await h.pump(tester);
      await tester.tap(find.byKey(const ValueKey<String>('report_export_pdf')));
      await tester.pump();
      await tester.pump();
      expect(find.text("Couldn't create the PDF. Try again."), findsOneWidget);
      final pdf = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('report_export_pdf')),
      );
      expect(pdf.onPressed, isNotNull);
    });

    testWidgets('offline data shows the "may be incomplete" banner', (
      WidgetTester tester,
    ) async {
      final h = _Harness(data: sampleData(complete: false));
      await h.pump(tester);
      expect(
        find.byKey(const ValueKey<String>('report_offline_banner')),
        findsOneWidget,
      );
      expect(find.text(ReportsScreen.offlineMessage), findsOneWidget);
    });

    testWidgets('a load error offers a retry', (WidgetTester tester) async {
      final h = _Harness(error: StateError('boom'));
      await h.pump(tester);
      expect(
        find.byKey(const ValueKey<String>('report_retry')),
        findsOneWidget,
      );
      final before = h.repo.ranges.length;
      await tester.tap(find.byKey(const ValueKey<String>('report_retry')));
      await tester.pump();
      await tester.pump();
      expect(h.repo.ranges.length, before + 1);
    });

    testWidgets('a collector sees no report', (WidgetTester tester) async {
      final h = _Harness(role: Role.collector);
      await h.pump(tester);
      expect(find.text('Only owners can view reports'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('report_preview')),
        findsNothing,
      );
      expect(h.repo.ranges, isEmpty);
    });

    testWidgets('survives 1.3x text scale', (WidgetTester tester) async {
      final h = _Harness();
      await h.pump(tester, width: 360, textScale: 1.3, height: 3200);
      expect(
        find.byKey(const ValueKey<String>('report_preview')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('expanded (tablet)', () {
    testWidgets('controls (5) beside the preview (7)', (
      WidgetTester tester,
    ) async {
      final h = _Harness();
      await h.pump(tester, width: 1280, height: 1600);
      final range = tester.getRect(find.text('Date range'));
      final preview = tester.getRect(
        find.byKey(const ValueKey<String>('report_preview')),
      );
      expect(preview.left, greaterThan(range.right));
      expect((preview.top - range.top).abs(), lessThan(AppSpacing.xl * 2));
      expect(preview.width, greaterThan(range.width));
      expect(tester.takeException(), isNull);
    });

    testWidgets('survives 1.3x text scale', (WidgetTester tester) async {
      final h = _Harness();
      await h.pump(tester, width: 1024, height: 1800, textScale: 1.3);
      expect(
        find.byKey(const ValueKey<String>('report_preview')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  // ------------------------------------------------- Sprint 7 Task 16
  group('Sprint 7 picker, Today, progress', () {
    for (final (width, scale) in <(double, double)>[
      (360, 1),
      (360, 1.3),
      (1024, 1),
      (1024, 1.3),
    ]) {
      testWidgets('new sections marked New and on by default '
          '(${width.toInt()} dp, ${scale}x)', (WidgetTester tester) async {
        final h = _Harness();
        await h.pump(tester, width: width, height: 3600, textScale: scale);
        for (final s in ReportSection.added) {
          expect(
            find.byKey(ValueKey<String>('report_section_new_${s.name}')),
            findsOneWidget,
          );
          expect(find.text(s.label), findsOneWidget);
        }
        expect(find.text('Collections · itemised'), findsOneWidget);
        expect(find.text('Promises'), findsOneWidget);
        expect(
          h.container.read(reportSectionsControllerProvider),
          ReportSection.recommended,
        );
        expect(find.text('Today'), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('report_sections_formats')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the Today chip asks for the daily collection report', (
      WidgetTester tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      await tester.tap(find.text('Today'));
      await tester.pump();
      await tester.pump();
      expect(
        h.repo.ranges.last,
        ReportRange.today(const CivilDate(2026, 11, 30)),
      );
      expect(_text(tester, 'report_range_span'), '1 day');
      expect(
        find.textContaining('Today gives the daily collection report'),
        findsOneWidget,
      );
    });

    testWidgets('a progress indicator shows while the PDF is generated', (
      WidgetTester tester,
    ) async {
      final h = _Harness()..pdfGate = Completer<void>();
      await h.pump(tester);
      expect(
        find.byKey(const ValueKey<String>('report_export_progress')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey<String>('report_export_pdf')));
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('report_export_progress')),
        findsOneWidget,
      );
      expect(find.text('Creating the PDF…'), findsOneWidget);
      final pdf = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('report_export_pdf')),
      );
      expect(pdf.onPressed, isNull);
      h.pdfGate!.complete();
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('report_export_progress')),
        findsNothing,
      );
      expect(h.shared, hasLength(1));
    });

    testWidgets('due per day, its reliable start and the Promised group '
        'reach the exported model', (WidgetTester tester) async {
      final h = _Harness(
        dueByDay: <CivilDate, Money>{
          const CivilDate(2026, 11, 5): const Money(100000),
        },
      );
      await h.pump(tester);
      h.container
          .read(reportSectionsControllerProvider.notifier)
          .set(ReportSection.overdue, on: true);
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('report_export_pdf')));
      await tester.pump();
      await tester.pump();
      final m = h.pdfModels.single;
      expect(m.dueByDay, <CivilDate, Money>{
        const CivilDate(2026, 11, 5): const Money(100000),
      });
      // November starts inside the 12-month window: no caption needed.
      expect(m.dueReliableFrom, isNull);
      expect(m.overdue, isNotNull);
      expect(m.includes(ReportSection.collectionsItemised), isTrue);
      expect(m.includes(ReportSection.promises), isTrue);
    });

    testWidgets('a range older than the history window keeps its start', (
      WidgetTester tester,
    ) async {
      final h = _Harness();
      await h.pump(tester);
      h.container.read(reportRangeControllerProvider.notifier)
        ..setFrom(const CivilDate(2025, 12, 1))
        ..setTo(const CivilDate(2026, 1, 31));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('report_export_pdf')));
      await tester.pump();
      await tester.pump();
      // Window = 1 Dec 2025 .. for 30 Nov 2026: Dec 2025 is inside.
      expect(h.pdfModels.single.dueReliableFrom, isNull);
      h.container
          .read(reportRangeControllerProvider.notifier)
          .setFrom(const CivilDate(2025, 11, 20));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('report_export_pdf')));
      await tester.pump();
      await tester.pump();
      expect(h.pdfModels.last.dueReliableFrom, const CivilDate(2025, 12, 1));
    });

    testWidgets('a collector still sees no report or picker', (
      WidgetTester tester,
    ) async {
      final h = _Harness(role: Role.collector);
      await h.pump(tester);
      expect(find.text('Only owners can view reports'), findsOneWidget);
      expect(find.text('Collections · itemised'), findsNothing);
      expect(find.text('Today'), findsNothing);
    });
  });
}
