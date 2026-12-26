import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/money/inr_format.dart';
import 'package:nordic_ledger/domain/ledger/xirr.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/company/application/members_providers.dart';
import 'package:nordic_ledger/features/contracts/application/contract_providers.dart'
    show ledgerActorNameProvider;
import 'package:nordic_ledger/features/reports/data/pdf_report_renderer.dart'
    show PdfFontBytes;
import 'package:nordic_ledger/features/vault/application/vault_exporter.dart';

import 'vault_ui_support.dart';

Finder _key(String k) => find.byKey(ValueKey<String>(k));

String _text(WidgetTester tester, String key) {
  final w = tester.widget(_key(key));
  if (w is Text) return w.data!;
  return tester
      .widget<Text>(find.descendant(of: _key(key), matching: find.byType(Text)))
      .data!;
}

final PdfFontBytes _noFonts = PdfFontBytes(
  regular: Uint8List(0),
  semiBold: Uint8List(0),
  headline: Uint8List(0),
);

/// Records every share and every job; [run] decides how a job renders.
final class _Recorder {
  _Recorder({VaultExportRunner? run}) : _run = run ?? runVaultExportJob;

  final VaultExportRunner _run;
  final List<String> shared = <String>[];
  final List<VaultExportJob> jobs = <VaultExportJob>[];

  VaultExporter get exporter => VaultExporter(
    share: (Uint8List bytes, String name, String mime) async {
      shared.add('$name|$mime');
    },
    loadFonts: () async => _noFonts,
    run: (VaultExportJob job) {
      jobs.add(job);
      return _run(job);
    },
  );
}

List<Override> _overrides(_Recorder r, {Role role = Role.owner}) => <Override>[
  ...VaultScenario().overrides(role: role),
  vaultExporterProvider.overrideWithValue(r.exporter),
  ledgerActorNameProvider.overrideWithValue('Kani'),
  companyMembersProvider.overrideWith(
    (Ref ref) => Stream<List<Member>>.value(const <Member>[]),
  ),
];

void main() {
  for (final (double width, double scale) in <(double, double)>[
    (360, 1),
    (360, 1.3),
    (1024, 1),
    (1024, 1.3),
  ]) {
    group('at ${width.toInt()}dp × $scale', () {
      testWidgets('the bar: both buttons for the FY shown, 48dp targets, '
          'nothing overflows', (WidgetTester tester) async {
        await pumpVaultRoute(
          tester,
          overrides: _overrides(_Recorder()),
          width: width,
          textScale: scale,
        );
        expect(tester.takeException(), isNull);
        // Sprint 7: no sticky export bar on the page; Export statement is
        // in the ⋮ and opens a sheet (compact) / dialog (wider).
        expect(_key('vault_export_bar'), findsNothing);
        await tapVaultMenuItem(tester, 'vault_export');
        expect(tester.takeException(), isNull);
        expect(_key('vault_export_sheet'), findsOneWidget);
        expect(_key('vault_export_bar'), findsOneWidget);
        expect(
          _text(tester, 'vault_export_status'),
          'FY 2026-27 statement · opens the share sheet',
        );
        expect(find.text('Share CSV'), findsOneWidget);
        expect(find.text('Share PDF'), findsOneWidget);
        for (final k in <String>['vault_export_csv', 'vault_export_pdf']) {
          final size = tester.getSize(_key(k));
          expect(size.height, greaterThanOrEqualTo(48));
          expect(size.width, greaterThanOrEqualTo(48));
        }
        // A bottom sheet on a phone, a dialog on a tablet.
        expect(
          find.ancestor(
            of: _key('vault_export_sheet'),
            matching: find.byType(width >= 600 ? Dialog : BottomSheet),
          ),
          findsOneWidget,
        );
        if (width >= 840) {
          // Capped like a dialog on a tablet.
          expect(
            tester.getSize(_key('vault_export_pdf')).width,
            lessThan(560 / 2),
          );
        }
      });

      testWidgets('Share CSV: the statement totals equal the screen', (
        WidgetTester tester,
      ) async {
        final r = _Recorder();
        await pumpVaultRoute(
          tester,
          overrides: _overrides(r),
          width: width,
          textScale: scale,
        );
        // Sprint 7: Export statement is in the Vault home's ⋮.
        await tapVaultMenuItem(tester, 'vault_export');
        await tester.tap(_key('vault_export_csv'));
        await pumpFrames(tester);
        expect(tester.takeException(), isNull);
        expect(r.shared.single, startsWith('NordicLedger_Vault_'));
        expect(r.shared.single, endsWith('_FY2026-27.csv|text/csv'));
        final job = r.jobs.single;
        expect(job.format, VaultExportFormat.csv);
        expect(job.fonts, isNull);
        final src = job.source;
        expect(src.meta.generatedBy, 'Kani');
        expect(src.meta.xirrComplete, isTrue);
        expect(src.xirrLending, isA<XirrResult>());
        final s = src.build();
        expect(formatInr(s.openingTotal), _text(tester, 'vault_year_opening'));
        expect('+${formatInr(s.totalIn)}', _text(tester, 'vault_year_in'));
        expect('−${formatInr(s.totalOut)}', _text(tester, 'vault_year_out'));
        expect(formatInr(s.closingTotal), _text(tester, 'vault_year_closing'));
        expect(formatInr(s.closingTotal), _text(tester, 'vault_cash_total'));
        // Idle again.
        expect(_key('vault_export_progress'), findsNothing);
      });
    });
  }

  testWidgets('Share PDF: progress while it builds, buttons disabled, then '
      'idle', (WidgetTester tester) async {
    final gate = Completer<Uint8List>();
    final r = _Recorder(run: (VaultExportJob job) => gate.future);
    await pumpVaultRoute(tester, overrides: _overrides(r));
    // Sprint 7: Export statement is in the Vault home's ⋮.
    await tapVaultMenuItem(tester, 'vault_export');
    await tester.tap(_key('vault_export_pdf'));
    await pumpFrames(tester);
    expect(_key('vault_export_progress'), findsOneWidget);
    expect(
      _text(tester, 'vault_export_status'),
      'Creating the FY 2026-27 PDF…',
    );
    expect(
      tester.widget<FilledButton>(_key('vault_export_pdf')).onPressed,
      isNull,
    );
    expect(
      tester.widget<OutlinedButton>(_key('vault_export_csv')).onPressed,
      isNull,
    );
    expect(r.jobs.single.format, VaultExportFormat.pdf);
    expect(r.jobs.single.fonts, same(_noFonts));
    gate.complete(Uint8List.fromList(<int>[1, 2, 3]));
    await pumpFrames(tester);
    expect(_key('vault_export_progress'), findsNothing);
    expect(r.shared.single, endsWith('_FY2026-27.pdf|application/pdf'));
    expect(
      tester.widget<FilledButton>(_key('vault_export_pdf')).onPressed,
      isNotNull,
    );
  });

  testWidgets('a failed export says so and keeps the bar usable', (
    WidgetTester tester,
  ) async {
    final r = _Recorder(
      run: (VaultExportJob job) async => throw StateError('disk full'),
    );
    await pumpVaultRoute(tester, overrides: _overrides(r));
    // Sprint 7: Export statement is in the Vault home's ⋮.
    await tapVaultMenuItem(tester, 'vault_export');
    await tester.tap(_key('vault_export_pdf'));
    await pumpFrames(tester);
    expect(find.text("Couldn't create the PDF. Try again."), findsOneWidget);
    expect(r.shared, isEmpty);
    expect(_key('vault_export_progress'), findsNothing);
  });

  testWidgets('collectors never see the export bar', (
    WidgetTester tester,
  ) async {
    final r = _Recorder();
    await pumpVaultRoute(
      tester,
      overrides: _overrides(r, role: Role.collector),
    );
    expect(_key('vault_export_bar'), findsNothing);
    expect(find.text('Share PDF'), findsNothing);
    expect(r.jobs, isEmpty);
  });
}
