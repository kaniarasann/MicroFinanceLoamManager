// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_actions.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Vault use-cases for the screens (owner only; the repository and the
/// rules enforce it too). Each is ONE offline-capable batch with exactly
/// one activity entry (`VaultRepository`). The Vault docs are read from
/// [vaultSnapshotProvider] at save time, so the repository's guards (name
/// taken, already reversed, start-date blocker) see the latest cache.

@ProviderFor(vaultActions)
final vaultActionsProvider = VaultActionsProvider._();

/// Vault use-cases for the screens (owner only; the repository and the
/// rules enforce it too). Each is ONE offline-capable batch with exactly
/// one activity entry (`VaultRepository`). The Vault docs are read from
/// [vaultSnapshotProvider] at save time, so the repository's guards (name
/// taken, already reversed, start-date blocker) see the latest cache.

final class VaultActionsProvider
    extends $FunctionalProvider<VaultActions, VaultActions, VaultActions>
    with $Provider<VaultActions> {
  /// Vault use-cases for the screens (owner only; the repository and the
  /// rules enforce it too). Each is ONE offline-capable batch with exactly
  /// one activity entry (`VaultRepository`). The Vault docs are read from
  /// [vaultSnapshotProvider] at save time, so the repository's guards (name
  /// taken, already reversed, start-date blocker) see the latest cache.
  VaultActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'vaultActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$vaultActionsHash();

  @$internal
  @override
  $ProviderElement<VaultActions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  VaultActions create(Ref ref) {
    return vaultActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(VaultActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<VaultActions>(value),
    );
  }
}

String _$vaultActionsHash() => r'c9e63bd1768dcc9b83ecdd08e2c23f0928d9902e';
