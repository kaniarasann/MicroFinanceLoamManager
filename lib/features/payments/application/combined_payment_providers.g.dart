// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'combined_payment_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The loans of [borrowerId] a combined payment on [paidOn] can be split
/// across, oldest due first (then loan number), each with its
/// [CombinedLoanDue] as of [paidOn].
///
/// Built only from the cached snapshots: the active contracts listener
/// picks the borrower's loans and each loan's [contractViewProvider]
/// supplies its docs. No extra queries and no aggregation queries.

@ProviderFor(combinedPaymentDues)
final combinedPaymentDuesProvider = CombinedPaymentDuesFamily._();

/// The loans of [borrowerId] a combined payment on [paidOn] can be split
/// across, oldest due first (then loan number), each with its
/// [CombinedLoanDue] as of [paidOn].
///
/// Built only from the cached snapshots: the active contracts listener
/// picks the borrower's loans and each loan's [contractViewProvider]
/// supplies its docs. No extra queries and no aggregation queries.

final class CombinedPaymentDuesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<CombinedPaymentLoan>>,
          AsyncValue<List<CombinedPaymentLoan>>,
          AsyncValue<List<CombinedPaymentLoan>>
        >
    with $Provider<AsyncValue<List<CombinedPaymentLoan>>> {
  /// The loans of [borrowerId] a combined payment on [paidOn] can be split
  /// across, oldest due first (then loan number), each with its
  /// [CombinedLoanDue] as of [paidOn].
  ///
  /// Built only from the cached snapshots: the active contracts listener
  /// picks the borrower's loans and each loan's [contractViewProvider]
  /// supplies its docs. No extra queries and no aggregation queries.
  CombinedPaymentDuesProvider._({
    required CombinedPaymentDuesFamily super.from,
    required (String, CivilDate) super.argument,
  }) : super(
         retry: null,
         name: r'combinedPaymentDuesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$combinedPaymentDuesHash();

  @override
  String toString() {
    return r'combinedPaymentDuesProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $ProviderElement<AsyncValue<List<CombinedPaymentLoan>>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<List<CombinedPaymentLoan>> create(Ref ref) {
    final argument = this.argument as (String, CivilDate);
    return combinedPaymentDues(ref, argument.$1, argument.$2);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<List<CombinedPaymentLoan>> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride:
          $SyncValueProvider<AsyncValue<List<CombinedPaymentLoan>>>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is CombinedPaymentDuesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$combinedPaymentDuesHash() =>
    r'f693fcb8d7fccdc3c5d387323bc5cde8994f1ef4';

/// The loans of [borrowerId] a combined payment on [paidOn] can be split
/// across, oldest due first (then loan number), each with its
/// [CombinedLoanDue] as of [paidOn].
///
/// Built only from the cached snapshots: the active contracts listener
/// picks the borrower's loans and each loan's [contractViewProvider]
/// supplies its docs. No extra queries and no aggregation queries.

final class CombinedPaymentDuesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          AsyncValue<List<CombinedPaymentLoan>>,
          (String, CivilDate)
        > {
  CombinedPaymentDuesFamily._()
    : super(
        retry: null,
        name: r'combinedPaymentDuesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The loans of [borrowerId] a combined payment on [paidOn] can be split
  /// across, oldest due first (then loan number), each with its
  /// [CombinedLoanDue] as of [paidOn].
  ///
  /// Built only from the cached snapshots: the active contracts listener
  /// picks the borrower's loans and each loan's [contractViewProvider]
  /// supplies its docs. No extra queries and no aggregation queries.

  CombinedPaymentDuesProvider call(String borrowerId, CivilDate paidOn) =>
      CombinedPaymentDuesProvider._(argument: (borrowerId, paidOn), from: this);

  @override
  String toString() => r'combinedPaymentDuesProvider';
}
