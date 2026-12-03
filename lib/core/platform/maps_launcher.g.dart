// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'maps_launcher.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// App-wide [MapsLauncher] (overridden in tests).

@ProviderFor(mapsLauncher)
final mapsLauncherProvider = MapsLauncherProvider._();

/// App-wide [MapsLauncher] (overridden in tests).

final class MapsLauncherProvider
    extends $FunctionalProvider<MapsLauncher, MapsLauncher, MapsLauncher>
    with $Provider<MapsLauncher> {
  /// App-wide [MapsLauncher] (overridden in tests).
  MapsLauncherProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'mapsLauncherProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$mapsLauncherHash();

  @$internal
  @override
  $ProviderElement<MapsLauncher> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  MapsLauncher create(Ref ref) {
    return mapsLauncher(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MapsLauncher value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MapsLauncher>(value),
    );
  }
}

String _$mapsLauncherHash() => r'dd4d7f01f061bada76d68c7f712c5366b6d1a9c0';
