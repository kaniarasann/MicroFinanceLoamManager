// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'loan_number.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The same base for the form previews ("Loan #NN"), live.

@ProviderFor(nextLoanNoPreviewBase)
final nextLoanNoPreviewBaseProvider = NextLoanNoPreviewBaseProvider._();

/// The same base for the form previews ("Loan #NN"), live.

final class NextLoanNoPreviewBaseProvider
    extends $FunctionalProvider<int, int, int>
    with $Provider<int> {
  /// The same base for the form previews ("Loan #NN"), live.
  NextLoanNoPreviewBaseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'nextLoanNoPreviewBaseProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$nextLoanNoPreviewBaseHash();

  @$internal
  @override
  $ProviderElement<int> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  int create(Ref ref) {
    return nextLoanNoPreviewBase(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(int value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<int>(value),
    );
  }
}

String _$nextLoanNoPreviewBaseHash() =>
    r'd1f621b59f4b14d699a9da5f920a88a81468b2e2';
