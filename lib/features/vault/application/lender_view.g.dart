// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'lender_view.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// [lenderId]'s history ([lenderItems]). Loading / error follow
/// `vaultFlowsProvider`; empty for non-owners and before set-up.

@ProviderFor(lenderHistory)
final lenderHistoryProvider = LenderHistoryFamily._();

/// [lenderId]'s history ([lenderItems]). Loading / error follow
/// `vaultFlowsProvider`; empty for non-owners and before set-up.

final class LenderHistoryProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<VaultItem>>,
          AsyncValue<List<VaultItem>>,
          AsyncValue<List<VaultItem>>
        >
    with $Provider<AsyncValue<List<VaultItem>>> {
  /// [lenderId]'s history ([lenderItems]). Loading / error follow
  /// `vaultFlowsProvider`; empty for non-owners and before set-up.
  LenderHistoryProvider._({
    required LenderHistoryFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'lenderHistoryProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$lenderHistoryHash();

  @override
  String toString() {
    return r'lenderHistoryProvider'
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
    final argument = this.argument as String;
    return lenderHistory(ref, argument);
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
    return other is LenderHistoryProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$lenderHistoryHash() => r'c97ca54dff049ede38abf689d230a19e8097d9fb';

/// [lenderId]'s history ([lenderItems]). Loading / error follow
/// `vaultFlowsProvider`; empty for non-owners and before set-up.

final class LenderHistoryFamily extends $Family
    with $FunctionalFamilyOverride<AsyncValue<List<VaultItem>>, String> {
  LenderHistoryFamily._()
    : super(
        retry: null,
        name: r'lenderHistoryProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// [lenderId]'s history ([lenderItems]). Loading / error follow
  /// `vaultFlowsProvider`; empty for non-owners and before set-up.

  LenderHistoryProvider call(String lenderId) =>
      LenderHistoryProvider._(argument: lenderId, from: this);

  @override
  String toString() => r'lenderHistoryProvider';
}
