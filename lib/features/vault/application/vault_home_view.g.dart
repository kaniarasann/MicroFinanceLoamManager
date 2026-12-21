// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vault_home_view.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The itemised list for [query] (F-7). Loading / error follow
/// `vaultFlowsProvider`; empty for non-owners and before set-up.

@ProviderFor(vaultItemsList)
final vaultItemsListProvider = VaultItemsListFamily._();

/// The itemised list for [query] (F-7). Loading / error follow
/// `vaultFlowsProvider`; empty for non-owners and before set-up.

final class VaultItemsListProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<VaultItem>>,
          AsyncValue<List<VaultItem>>,
          AsyncValue<List<VaultItem>>
        >
    with $Provider<AsyncValue<List<VaultItem>>> {
  /// The itemised list for [query] (F-7). Loading / error follow
  /// `vaultFlowsProvider`; empty for non-owners and before set-up.
  VaultItemsListProvider._({
    required VaultItemsListFamily super.from,
    required VaultItemsQuery super.argument,
  }) : super(
         retry: null,
         name: r'vaultItemsListProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$vaultItemsListHash();

  @override
  String toString() {
    return r'vaultItemsListProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<AsyncValue<List<VaultItem>>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<List<VaultItem>> create(Ref ref) {
    final argument = this.argument as VaultItemsQuery;
    return vaultItemsList(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<List<VaultItem>> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<List<VaultItem>>>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is VaultItemsListProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$vaultItemsListHash() => r'98d8cd8adb17e011807c004d5ec965b58133f3bb';

/// The itemised list for [query] (F-7). Loading / error follow
/// `vaultFlowsProvider`; empty for non-owners and before set-up.

final class VaultItemsListFamily extends $Family
    with
        $FunctionalFamilyOverride<
          AsyncValue<List<VaultItem>>,
          VaultItemsQuery
        > {
  VaultItemsListFamily._()
    : super(
        retry: null,
        name: r'vaultItemsListProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The itemised list for [query] (F-7). Loading / error follow
  /// `vaultFlowsProvider`; empty for non-owners and before set-up.

  VaultItemsListProvider call(VaultItemsQuery query) =>
      VaultItemsListProvider._(argument: query, from: this);

  @override
  String toString() => r'vaultItemsListProvider';
}
