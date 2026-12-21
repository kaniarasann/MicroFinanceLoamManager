import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/export/csv_writer.dart' show csvMimeType;
import '../../../core/time/civil_date.dart';
import '../../../core/time/clock_provider.dart';
import '../../../core/time/today_provider.dart';
import '../../../domain/ledger/financial_year.dart';
import '../../../domain/ledger/vault_ledger.dart' show VaultFlow;
import '../../../domain/ledger/vault_statement.dart';
import '../../../domain/ledger/xirr.dart';
import '../../../domain/models/models.dart';
import '../../company/application/company_providers.dart';
import '../../company/application/members_providers.dart';
import '../../contracts/application/contract_providers.dart'
    show ledgerActorNameProvider;
import '../../reports/application/report_exporter.dart'
    show PdfFontLoader, ShareFileFn, loadBundledPdfFonts;
import '../../reports/data/pdf_report_renderer.dart' show PdfFontBytes;
import '../data/vault_statement_csv.dart';
import '../data/vault_statement_meta.dart';
import '../data/vault_statement_pdf.dart';
import 'vault_providers.dart';
import 'vault_xirr_providers.dart';

part 'vault_exporter.g.dart';

// The Vault statement export (2026-12-17 run, Task 16; H-1 to H-3).
//
// `VaultStatementExport.export(fy, format)` reads the owner's cached Vault
// data (the live listeners, cache first, so it works offline) and the
// FY's XIRR, then `VaultExporter` builds the statement AND renders the
// file in one background isolate (`compute`), and opens the share sheet.
// The share sheet is the only exit: nothing is uploaded.

/// The two statement files.
enum VaultExportFormat {
  csv('csv', csvMimeType, 'CSV'),
  pdf('pdf', 'application/pdf', 'PDF');

  const VaultExportFormat(this.extension, this.mimeType, this.label);

  final String extension;
  final String mimeType;

  /// "CSV" / "PDF".
  final String label;
}

/// Everything `buildVaultStatement` needs, plus the exporter's meta. Plain
/// Dart: sent to the isolate in one message.
@immutable
final class VaultStatementSource {
  const VaultStatementSource({
    required this.companyName,
    required this.fy,
    required this.startOn,
    required this.today,
    required this.flows,
    required this.accounts,
    required this.entries,
    required this.lenders,
    required this.categories,
    required this.xirrLending,
    required this.xirrNet,
    required this.meta,
    this.namesByUid = const <String, String>{},
  });

  final String companyName;
  final FinancialYear fy;
  final CivilDate startOn;
  final CivilDate today;
  final List<VaultFlow> flows;
  final List<VaultAccount> accounts;
  final List<VaultEntry> entries;
  final List<VaultLender> lenders;
  final List<VaultCategory> categories;
  final XirrResult xirrLending;
  final XirrResult xirrNet;
  final VaultStatementMeta meta;
  final Map<String, String> namesByUid;

  /// The statement (the same `vaultYear` figures as the Vault screen).
  VaultStatement build() => buildVaultStatement(
    companyName: companyName,
    fy: fy,
    startOn: startOn,
    today: today,
    flows: flows,
    accounts: accounts,
    entries: entries,
    lenders: lenders,
    categories: categories,
    xirrLending: xirrLending,
    xirrNet: xirrNet,
    namesByUid: namesByUid,
  );

  /// `NordicLedger_Vault_<company>_FY2026-27.<ext>`.
  String fileName(VaultExportFormat format) =>
      vaultStatementFileName(companyName, fy, format.extension);
}

/// One export: the source, the format and (for the PDF) the fonts.
@immutable
final class VaultExportJob {
  const VaultExportJob(this.source, this.format, [this.fonts]);

  final VaultStatementSource source;
  final VaultExportFormat format;

  /// Required for [VaultExportFormat.pdf].
  final PdfFontBytes? fonts;
}

/// Top-level entry point for `compute()`: builds the statement and renders
/// the file.
Future<Uint8List> runVaultExportJob(VaultExportJob job) async {
  final statement = job.source.build();
  final meta = job.source.meta;
  switch (job.format) {
    case VaultExportFormat.csv:
      return encodeVaultStatementCsv(statement, meta);
    case VaultExportFormat.pdf:
      return renderVaultStatementPdf(statement, job.fonts!, meta: meta);
  }
}

/// Runs a [VaultExportJob] (by default on a background isolate).
typedef VaultExportRunner = Future<Uint8List> Function(VaultExportJob job);

/// Builds and renders a statement file and opens the share sheet.
class VaultExporter {
  VaultExporter({
    required ShareFileFn share,
    required PdfFontLoader loadFonts,
    VaultExportRunner? run,
  }) : _share = share,
       _loadFonts = loadFonts,
       _run = run ?? _inIsolate;

  /// share_plus, the bundled fonts and a background isolate.
  factory VaultExporter.platform() =>
      VaultExporter(share: _shareFile, loadFonts: loadBundledPdfFonts);

  final ShareFileFn _share;
  final PdfFontLoader _loadFonts;
  final VaultExportRunner _run;

  /// The file bytes alone.
  Future<Uint8List> render(
    VaultStatementSource source,
    VaultExportFormat format,
  ) async => _run(
    VaultExportJob(
      source,
      format,
      format == VaultExportFormat.pdf ? await _loadFonts() : null,
    ),
  );

  /// Renders [source] as [format] and shares it; returns the file name.
  Future<String> export(
    VaultStatementSource source,
    VaultExportFormat format,
  ) async {
    final bytes = await render(source, format);
    final name = source.fileName(format);
    await _share(bytes, name, format.mimeType);
    return name;
  }

  // 20,000 rows must not jank the UI thread (NFR).
  static Future<Uint8List> _inIsolate(VaultExportJob job) =>
      compute(runVaultExportJob, job);

  static Future<void> _shareFile(
    Uint8List bytes,
    String fileName,
    String mimeType,
  ) async {
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[
          XFile.fromData(bytes, mimeType: mimeType, name: fileName),
        ],
        fileNameOverrides: <String>[fileName],
        subject: fileName,
      ),
    );
  }
}

@Riverpod(keepAlive: true)
VaultExporter vaultExporter(Ref ref) => VaultExporter.platform();

/// How long the export waits for the FY's XIRR before it prints "Not
/// enough data" with the offline note instead.
@Riverpod(keepAlive: true)
Duration vaultExportXirrWait(Ref ref) => const Duration(seconds: 30);

@Riverpod(keepAlive: true)
VaultStatementExport vaultStatementExport(Ref ref) => VaultStatementExport(ref);

/// Thrown when the Vault data is not on the phone yet (or the caller is
/// not an owner).
final class VaultStatementNotReady implements Exception {
  const VaultStatementNotReady();
}

/// The owner's "Share CSV / Share PDF" use-case.
class VaultStatementExport {
  VaultStatementExport(this._ref);

  final Ref _ref;

  /// Exports [fy] as [format] through the share sheet; returns the file
  /// name.
  Future<String> export(FinancialYear fy, VaultExportFormat format) async {
    final src = await source(fy);
    return _ref.read(vaultExporterProvider).export(src, format);
  }

  /// [fy]'s statement source from the cached Vault data (offline too).
  Future<VaultStatementSource> source(FinancialYear fy) async {
    if (!_ref.read(vaultReadableProvider)) throw const VaultStatementNotReady();
    final settings = await _ref.read(vaultSettingsProvider.future);
    final flows = _ref.read(vaultFlowsProvider);
    if (settings == null || !flows.hasValue || flows.isLoading) {
      throw const VaultStatementNotReady();
    }
    final accounts = await _ref.read(vaultAccountsProvider.future);
    final entries = await _ref.read(vaultEntriesProvider.future);
    final lenders = await _ref.read(vaultLendersProvider.future);
    final categories = await _ref.read(vaultCategoriesProvider.future);
    final xirr = await _xirr(fy);
    return VaultStatementSource(
      companyName: _ref.read(activeCompanyNameProvider) ?? '',
      fy: fy,
      startOn: settings.startOn,
      today: _ref.read(todayProvider),
      flows: flows.requireValue,
      accounts: accounts,
      entries: entries,
      lenders: lenders,
      categories: categories,
      xirrLending: xirr?.lending ?? const XirrResult.notEnoughData(),
      xirrNet: xirr?.netOfFunding ?? const XirrResult.notEnoughData(),
      namesByUid: await _names(),
      meta: VaultStatementMeta(
        generatedAt: _ref.read(clockProvider).nowIst(),
        generatedBy: _ref.read(ledgerActorNameProvider),
        xirrComplete: xirr?.complete ?? false,
      ),
    );
  }

  /// The FY's XIRR (the Vault home has it already), or null when it is
  /// not ready in time or failed: the files then say "Not enough data"
  /// with the offline note.
  Future<VaultXirrFigures?> _xirr(FinancialYear fy) async {
    final sub = _ref.listen<Future<VaultXirrFigures?>>(
      vaultXirrProvider(fy).future,
      (_, _) {},
    );
    try {
      return await sub.read().timeout(_ref.read(vaultExportXirrWaitProvider));
    } on Object catch (e) {
      developer.log('Vault export: no XIRR', name: 'vault', error: e);
      return null;
    } finally {
      sub.close();
    }
  }

  /// Current member names (a renamed member), or the stored names when the
  /// member list is not on the phone.
  Future<Map<String, String>> _names() async {
    final sub = _ref.listen<Future<List<Member>>>(
      companyMembersProvider.future,
      (_, _) {},
    );
    try {
      final members = await sub.read().timeout(const Duration(seconds: 2));
      return <String, String>{for (final m in members) m.uid: m.displayName};
    } on Object {
      return const <String, String>{};
    } finally {
      sub.close();
    }
  }
}
