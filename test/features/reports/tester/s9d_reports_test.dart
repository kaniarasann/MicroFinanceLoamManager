import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/export/xlsx_writer.dart';
import 'package:nordic_ledger/core/firebase/converters.dart';
import 'package:nordic_ledger/core/money/inr_format.dart';
import 'package:nordic_ledger/core/money/money.dart';
import 'package:nordic_ledger/core/theme/app_theme.dart';
import 'package:nordic_ledger/core/time/clock_provider.dart';
import 'package:nordic_ledger/core/time/ist_clock.dart';
import 'package:nordic_ledger/domain/ledger/overdue_tracker.dart';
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
import 'package:nordic_ledger/features/reports/data/xlsx_report_renderer.dart';
import 'package:nordic_ledger/features/reports/presentation/screens/reports_screen.dart';
import 'package:xml/xml.dart';

import '../../../domain/reports/report_fixtures.dart';
import '../report_sample.dart';

/// Sprint 9d tester pass: 3 tests per task (happy / edge / failure).

class _Role extends Notifier<Role> {
  @override
  Role build() => Role.owner;

  void set(Role r) => state = r;
}

final _roleProvider = NotifierProvider<_Role, Role>(_Role.new);

class _Repo extends ReportRepository {
  _Repo(this.data) : super(firestore: FakeFirebaseFirestore());
  final ReportData data;

  @override
  Future<ReportData> load(String cid, ReportRange range) async => data;
}

class _FailingCacheRepo extends ReportRepository {
  _FailingCacheRepo() : super(firestore: FakeFirebaseFirestore());

  @override
  Future<ReportData> fetch(String cid, ReportRange range, Source source) =>
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
}

Map<String, XmlElement> _cells(Uint8List xlsx, int sheet) {
  final zip = ZipDecoder().decodeBytes(xlsx);
  final xml = XmlDocument.parse(
    utf8.decode(zip.findFile('xl/worksheets/sheet$sheet.xml')!.readBytes()!),
  );
  return <String, XmlElement>{
    for (final c in xml.findAllElements('c')) c.getAttribute('r')!: c,
  };
}

Future<List<String>> _pumpScreen(
  WidgetTester tester, {
  double width = 400,
  double textScale = 1,
}) async {
  final shared = <String>[];
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 3200);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        clockProvider.overrideWithValue(FixedClock.ist(2026, 11, 30, 18, 20)),
        currentRoleProvider.overrideWith((Ref ref) => ref.watch(_roleProvider)),
        activeCompanyIdProvider.overrideWithValue(
          const AsyncData<String?>('co1'),
        ),
        activeCompanyNameProvider.overrideWithValue('Sri Lakshmi Finance'),
        ledgerActorNameProvider.overrideWithValue('Kani'),
        companyMembersProvider.overrideWith(
          (Ref ref) => Stream<List<Member>>.value(const <Member>[]),
        ),
        overdueLoansProvider.overrideWithValue(const <OverdueLoan>[]),
        reportRepositoryProvider.overrideWithValue(_Repo(sampleData())),
        reportExporterProvider.overrideWithValue(
          ReportExporter(
            share: (Uint8List b, String name, String mime) async =>
                shared.add(name),
            loadFonts: loadBundledPdfFonts,
            runPdf: (PdfRenderJob j) async => Uint8List(1),
          ),
        ),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const ReportsScreen()),
    ),
  );
  await tester.pump();
  await tester.pump();
  return shared;
}

void main() {
  // ------------------------------------------------------------ Task 27
  group('T27 report data + domain', () {
    test(
      'happy: IST day boundaries hold end to end (Firestore → model)',
      () async {
        final db = FakeFirebaseFirestore();
        final refs = TypedRefs(db);
        // 23:59 IST on 31 Oct (out) and 00:00 IST on 1 Nov (in).
        await refs
            .contract('co', 'oct')
            .set(
              contract(
                'oct',
                loanNo: 1,
                createdAt: DateTime.utc(2026, 10, 31, 18, 29, 59),
              ),
            );
        await refs
            .contract('co', 'nov')
            .set(
              contract(
                'nov',
                loanNo: 2,
                createdAt: DateTime.utc(2026, 10, 31, 18, 30),
              ),
            );
        await refs
            .transaction('co', 'p-oct')
            .set(
              tx(
                'p-oct',
                type: TxType.payment,
                amount: 999,
                on: const CivilDate(2026, 10, 31),
                mode: PaymentMode.cash,
              ),
            );
        await refs
            .transaction('co', 'p-nov')
            .set(
              tx(
                'p-nov',
                type: TxType.payment,
                amount: 500,
                on: const CivilDate(2026, 11, 1),
                mode: PaymentMode.cash,
              ),
            );
        final data = await ReportRepository(firestore: db).load('co', november);
        final m = buildReport(
          data: data,
          range: november,
          sections: ReportSection.defaults,
          meta: testMeta,
        );
        expect(m.loansCreated.map((CreatedLoanRow r) => r.loanNo), <int>[2]);
        expect(m.summary.collected, const Money(500));
      },
    );

    test('edge: a loan entered and cancelled in the same range is listed '
        'twice but counted nowhere', () {
      final cx = contract(
        'cx',
        loanNo: 9,
        status: ContractStatus.cancelled,
        disbursedOn: const CivilDate(2026, 11, 2),
        closedAt: noonIst(const CivilDate(2026, 11, 4)),
        cancelledReason: 'Typo',
        cancelledByName: 'Kani',
      );
      final m = buildReport(
        data: ReportData(
          transactions: <LedgerTransaction>[
            tx(
              'd',
              type: TxType.disbursement,
              amount: 4500000,
              on: const CivilDate(2026, 11, 2),
              contractId: 'cx',
              loanNo: 9,
            ),
          ],
          createdContracts: <Contract>[cx],
          cancelledContracts: <Contract>[cx],
        ),
        range: november,
        sections: ReportSection.defaults,
        meta: testMeta,
      );
      expect(m.loansCreated.single.cancelled, isTrue);
      expect(m.summary.loansCreated, 0);
      expect(m.summary.cancelledCreated, 1);
      expect(m.summary.disbursed, Money.zero);
      expect(m.cancelled.single.reason, 'Typo');
      expect(m.summary.cancelledCount, 1);
    });

    test('failure: server and cache both fail → the error surfaces', () async {
      await expectLater(
        _FailingCacheRepo().load('co', november),
        throwsA(isA<FirebaseException>()),
      );
    });
  });

  // ------------------------------------------------------------ Task 28
  group('T28 exporters', () {
    test('happy: XLSX collected cell == preview/PDF headline', () {
      final m = sampleModel();
      final cells = _cells(const XlsxReportRenderer().render(m), 1);
      // Find the row labelled "Collected (net of reversals)".
      final label = cells.entries.firstWhere(
        (MapEntry<String, XmlElement> e) =>
            e.value.innerText == 'Collected (net of reversals)',
      );
      final row = label.key.substring(1);
      final rupees = num.parse(cells['B$row']!.innerText);
      final asMoney = Money((rupees * 100).round());
      expect(formatInr(asMoney), reportHeadlines(m)[2].value);
      expect(asMoney, m.summary.collected);
    });

    test('edge: markup, emoji and crore amounts survive the XLSX', () {
      const name = 'A&B <Co> "Ltd" 😀';
      final m = buildReport(
        data: ReportData(
          transactions: <LedgerTransaction>[
            tx(
              'p',
              type: TxType.payment,
              amount: 1234567890,
              on: const CivilDate(2026, 11, 5),
              mode: PaymentMode.bank,
              borrower: name,
            ),
          ],
          createdContracts: const <Contract>[],
          cancelledContracts: const <Contract>[],
        ),
        range: november,
        sections: ReportSection.defaults,
        meta: testMeta,
      );
      final book = const XlsxReportRenderer().buildWorkbook(m);
      final collections = book.sheets.indexWhere(
        (XlsxSheet s) => s.name == 'Collections',
      );
      final cells = _cells(
        const XlsxReportRenderer().render(m),
        collections + 1,
      );
      expect(cells['C2']!.innerText, name);
      expect(num.parse(cells['F2']!.innerText), 12345678.9);
    });

    test(
      'failure: unreadable fonts fail the PDF and nothing is shared',
      () async {
        var shared = 0;
        final exporter = ReportExporter(
          share: (Uint8List b, String n, String m) async => shared++,
          loadFonts: () async => PdfFontBytes(
            regular: Uint8List(8),
            semiBold: Uint8List(8),
            headline: Uint8List(8),
          ),
          runPdf: renderReportPdf,
        );
        await expectLater(
          exporter.export(sampleModel(), ReportFormat.pdf),
          throwsA(anything),
        );
        expect(shared, 0);
      },
    );
  });

  // ------------------------------------------------------------ Task 29
  group('T29 Reports screen', () {
    testWidgets('happy: custom range → Export Excel names the custom dates', (
      WidgetTester tester,
    ) async {
      final shared = await _pumpScreen(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(ReportsScreen)),
      );
      await tester.tap(find.text('Custom'));
      await tester.pump();
      container.read(reportRangeControllerProvider.notifier)
        ..setFrom(const CivilDate(2026, 4, 1))
        ..setTo(const CivilDate(2026, 11, 30));
      await tester.pump();
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('report_export_xlsx')),
      );
      await tester.pump();
      await tester.pump();
      expect(shared, <String>[
        'NordicLedger_Sri_Lakshmi_Finance_2026-04-01_2026-11-30.xlsx',
      ]);
    });

    testWidgets('edge: 320 dp at 1.3× text scale lays out without overflow', (
      WidgetTester tester,
    ) async {
      await _pumpScreen(tester, width: 320, textScale: 1.3);
      expect(
        find.byKey(const ValueKey<String>('report_preview')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('failure: demoted to collector while open → report hidden', (
      WidgetTester tester,
    ) async {
      await _pumpScreen(tester);
      expect(
        find.byKey(const ValueKey<String>('report_preview')),
        findsOneWidget,
      );
      ProviderScope.containerOf(
        tester.element(find.byType(ReportsScreen)),
      ).read(_roleProvider.notifier).set(Role.collector);
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('report_preview')),
        findsNothing,
      );
      expect(find.text('Only owners can view reports'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('report_export_pdf')),
        findsNothing,
      );
    });
  });
}
