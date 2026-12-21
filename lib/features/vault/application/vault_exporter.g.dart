// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_exporter.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(vaultExporter)
final vaultExporterProvider = VaultExporterProvider._();

final class VaultExporterProvider
    extends $FunctionalProvider<VaultExporter, VaultExporter, VaultExporter>
    with $Provider<VaultExporter> {
  VaultExporterProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultExporterProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultExporterHash();

  @$internal
  @override
  $ProviderElement<VaultExporter> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  VaultExporter create(Ref ref) {
    return vaultExporter(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VaultExporter value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VaultExporter>(value),
    );
  }
}

String _$vaultExporterHash() => r'9c08a999a238ffa505868ac8a230af4ff0faf552';

/// How long the export waits for the FY's XIRR before it prints "Not
/// enough data" with the offline note instead.

@ProviderFor(vaultExportXirrWait)
final vaultExportXirrWaitProvider = VaultExportXirrWaitProvider._();

/// How long the export waits for the FY's XIRR before it prints "Not
/// enough data" with the offline note instead.

final class VaultExportXirrWaitProvider
    extends $FunctionalProvider<Duration, Duration, Duration>
    with $Provider<Duration> {
  /// How long the export waits for the FY's XIRR before it prints "Not
  /// enough data" with the offline note instead.
  VaultExportXirrWaitProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultExportXirrWaitProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultExportXirrWaitHash();

  @$internal
  @override
  $ProviderElement<Duration> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Duration create(Ref ref) {
    return vaultExportXirrWait(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Duration value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Duration>(value),
    );
  }
}

String _$vaultExportXirrWaitHash() =>
    r'902f1aa991d2d8336f5979cee7759decc3e235b7';

@ProviderFor(vaultStatementExport)
final vaultStatementExportProvider = VaultStatementExportProvider._();

final class VaultStatementExportProvider
    extends
        $FunctionalProvider<
          VaultStatementExport,
          VaultStatementExport,
          VaultStatementExport
        >
    with $Provider<VaultStatementExport> {
  VaultStatementExportProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultStatementExportProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultStatementExportHash();

  @$internal
  @override
  $ProviderElement<VaultStatementExport> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  VaultStatementExport create(Ref ref) {
    return vaultStatementExport(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VaultStatementExport value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VaultStatementExport>(value),
    );
  }
}

String _$vaultStatementExportHash() =>
    r'da7551f2b7d2f995effdaf56510f01c580ff0026';
