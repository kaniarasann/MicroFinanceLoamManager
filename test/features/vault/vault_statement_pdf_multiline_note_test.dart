// Sprint 7 Bug 1 regression: a note made of many short lines (200 chars,
// 100 newlines) once made a row taller than an A4 page, so the PDF threw
// TooManyPagesException. Notes now have their line breaks turned into spaces.
import 'package:flutter_test/flutter_test.dart';
import 'package:nordic_ledger/core/time/civil_date.dart';
import 'package:nordic_ledger/domain/ledger/financial_year.dart';
import 'package:nordic_ledger/domain/ledger/vault_ledger.dart';
import 'package:nordic_ledger/domain/ledger/vault_statement.dart';
import 'package:nordic_ledger/domain/ledger/xirr.dart';
import 'package:nordic_ledger/domain/models/models.dart';
import 'package:nordic_ledger/features/reports/application/report_exporter.dart'
    show loadBundledPdfFonts;
import 'package:nordic_ledger/features/vault/data/vault_statement_pdf.dart';

import '../../domain/ledger/ledger_fixtures.dart';
import '../../domain/vault/vault_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a 200-char note of 100 short lines renders without throwing', () async {
    const start = CivilDate(2026, 4, 1);
    final accounts = <VaultAccount>[
      vaultAccount('cash'),
      vaultAccount(hdfc, name: 'HDFC'),
    ];
    final entries = <VaultEntry>[
      entry(VaultEntryType.openingCapital, rs(100000), start, id: 'oc'),
    ];
    final txs = <LedgerTransaction>[
      tx(
        'c1',
        rs(100),
        const CivilDate(2026, 5, 1),
        id: 'p',
      ).copyWith(note: List<String>.filled(100, 'a').join('\n')),
    ];
    final flows = vaultFlows(
      settings: vaultSettings(start),
      accounts: accounts,
      entries: entries,
      loanTxs: txs,
      contractsById: const <String, Contract>{},
      defaultBankId: hdfc,
    );
    final s = buildVaultStatement(
      companyName: 'Co',
      fy: const FinancialYear(2026),
      startOn: start,
      today: const CivilDate(2027, 4, 10),
      flows: flows,
      accounts: accounts,
      entries: entries,
      lenders: const <VaultLender>[],
      categories: const <VaultCategory>[],
      xirrLending: const XirrResult.notEnoughData(),
      xirrNet: const XirrResult.notEnoughData(),
    );
    final fonts = await loadBundledPdfFonts();
    final bytes = await renderVaultStatementPdf(s, fonts, textScale: 1.3);
    expect(bytes, isNotEmpty);
  });
}
