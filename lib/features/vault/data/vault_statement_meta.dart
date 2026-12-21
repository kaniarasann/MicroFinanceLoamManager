import '../../reports/data/report_format.dart' show formatGeneratedAt;

// What the exporter adds to a Vault statement file (2026-12-17 run,
// Task 16): who made it and when, and whether the XIRR came from the
// phone's cache. Not part of `VaultStatement` (pure ledger content), so the
// clock and the member stay out of the domain. Plain Dart: sendable to an
// isolate.

/// The note both files carry when the XIRR's FY load came from the phone's
/// cache (offline, `VaultXirrFigures.complete == false`).
const String vaultXirrOfflineNote =
    'XIRR worked out offline from data saved on this phone. It may change '
    'once the phone is back online.';

/// Generated at / by, and whether the XIRR figures are complete.
final class VaultStatementMeta {
  const VaultStatementMeta({
    required this.generatedAt,
    required this.generatedBy,
    this.xirrComplete = true,
  });

  /// IST wall clock (`Clock.nowIst()`).
  final DateTime generatedAt;

  /// The exporting member's name ('' when unknown).
  final String generatedBy;

  /// False when the XIRR came from the cache (offline) or could not be
  /// worked out: the files then print [vaultXirrOfflineNote].
  final bool xirrComplete;

  /// "20 Dec 2026, 14:30 IST by Kani" ("… IST" alone with no name).
  String get generatedText {
    final at = formatGeneratedAt(generatedAt);
    final by = generatedBy.trim();
    return by.isEmpty ? at : '$at by $by';
  }

  /// "Generated 20 Dec 2026, 14:30 IST by Kani".
  String get generatedLine => 'Generated $generatedText';
}
