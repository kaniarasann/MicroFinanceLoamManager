// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dashboard_ui_state.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether the owner's Today › Business overview section is open, kept for
/// the session (the Today body is rebuilt on every tab switch). Null until
/// the owner first toggles it: the section then follows its per-size
/// default (open on expanded, closed on compact and medium). UI state only.

@ProviderFor(BusinessOverviewExpanded)
final businessOverviewExpandedProvider = BusinessOverviewExpandedProvider._();

/// Whether the owner's Today › Business overview section is open, kept for
/// the session (the Today body is rebuilt on every tab switch). Null until
/// the owner first toggles it: the section then follows its per-size
/// default (open on expanded, closed on compact and medium). UI state only.
final class BusinessOverviewExpandedProvider
    extends $NotifierProvider<BusinessOverviewExpanded, bool?> {
  /// Whether the owner's Today › Business overview section is open, kept for
  /// the session (the Today body is rebuilt on every tab switch). Null until
  /// the owner first toggles it: the section then follows its per-size
  /// default (open on expanded, closed on compact and medium). UI state only.
  BusinessOverviewExpandedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'businessOverviewExpandedProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$businessOverviewExpandedHash();

  @$internal
  @override
  BusinessOverviewExpanded create() => BusinessOverviewExpanded();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool?>(value),
    );
  }
}

String _$businessOverviewExpandedHash() =>
    r'9a2e575972fa021f4525a3cef20910129101dd9e';

/// Whether the owner's Today › Business overview section is open, kept for
/// the session (the Today body is rebuilt on every tab switch). Null until
/// the owner first toggles it: the section then follows its per-size
/// default (open on expanded, closed on compact and medium). UI state only.

abstract class _$BusinessOverviewExpanded extends $Notifier<bool?> {
  bool? build();
  @$mustCallSuper
  @override
  void runBuild() {
    final ref = this.ref as $Ref<bool?, bool?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool?, bool?>,
              bool?,
              Object?,
              Object?
            >;
    element.handleCreate(ref, build);
  }
}
