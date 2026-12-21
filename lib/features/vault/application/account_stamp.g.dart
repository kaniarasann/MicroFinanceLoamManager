// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'account_stamp.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The active company's [AccountStamp]. Reads `activeCompany` (which every
/// member can read) and `currentRole` only, so it never opens a Vault
/// listener. [AccountStamp.off] while the company doc is loading.

@ProviderFor(accountStamp)
final accountStampProvider = AccountStampProvider._();

/// The active company's [AccountStamp]. Reads `activeCompany` (which every
/// member can read) and `currentRole` only, so it never opens a Vault
/// listener. [AccountStamp.off] while the company doc is loading.

final class AccountStampProvider
    extends $FunctionalProvider<AccountStamp, AccountStamp, AccountStamp>
    with $Provider<AccountStamp> {
  /// The active company's [AccountStamp]. Reads `activeCompany` (which every
  /// member can read) and `currentRole` only, so it never opens a Vault
  /// listener. [AccountStamp.off] while the company doc is loading.
  AccountStampProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'accountStampProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$accountStampHash();

  @$internal
  @override
  $ProviderElement<AccountStamp> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AccountStamp create(Ref ref) {
    return accountStamp(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AccountStamp value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AccountStamp>(value),
    );
  }
}

String _$accountStampHash() => r'd6216a0e2595fcd9fd41bd4d49469a9bff4545a0';
