// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reliability_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Installments of a borrower's closed / rolled-over / cancelled loans, in
/// full (see `watchBorrowerHistoryInstallments`). On demand.

@ProviderFor(borrowerHistoryInstallments)
final borrowerHistoryInstallmentsProvider =
    BorrowerHistoryInstallmentsFamily._();

/// Installments of a borrower's closed / rolled-over / cancelled loans, in
/// full (see `watchBorrowerHistoryInstallments`). On demand.

final class BorrowerHistoryInstallmentsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Installment>>,
          List<Installment>,
          Stream<List<Installment>>
        >
    with
        $FutureModifier<List<Installment>>,
        $StreamProvider<List<Installment>> {
  /// Installments of a borrower's closed / rolled-over / cancelled loans, in
  /// full (see `watchBorrowerHistoryInstallments`). On demand.
  BorrowerHistoryInstallmentsProvider._({
    required BorrowerHistoryInstallmentsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'borrowerHistoryInstallmentsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$borrowerHistoryInstallmentsHash();

  @override
  String toString() {
    return r'borrowerHistoryInstallmentsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<Installment>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<Installment>> create(Ref ref) {
    final argument = this.argument as String;
    return borrowerHistoryInstallments(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is BorrowerHistoryInstallmentsProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$borrowerHistoryInstallmentsHash() =>
    r'7521edff73a596a995c00d4a1772dd34777a42ee';

/// Installments of a borrower's closed / rolled-over / cancelled loans, in
/// full (see `watchBorrowerHistoryInstallments`). On demand.

final class BorrowerHistoryInstallmentsFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<Installment>>, String> {
  BorrowerHistoryInstallmentsFamily._()
    : super(
        retry: null,
        name: r'borrowerHistoryInstallmentsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Installments of a borrower's closed / rolled-over / cancelled loans, in
  /// full (see `watchBorrowerHistoryInstallments`). On demand.

  BorrowerHistoryInstallmentsProvider call(String borrowerId) =>
      BorrowerHistoryInstallmentsProvider._(argument: borrowerId, from: this);

  @override
  String toString() => r'borrowerHistoryInstallmentsProvider';
}

/// The reliability score of one borrower in the active company (lazy,
/// auto-disposed family; Section 2, Architecture Decision 3).
///
/// Inputs, all filtered to [borrowerId]:
/// - active loans: [activeProjectionsProvider] (memoised `projectAny`) and
///   [activeTransactionsProvider];
/// - closed / rolled-over loans: the borrower's history contracts,
///   transactions and installments (in full, so the FIFO replay is exact),
///   projected here with `projectAny` and the company's contract events.
///   The installment listener is attached only when the borrower has a
///   non-cancelled history loan (cancelled loans score nothing);
/// - promises: [companyPromisesProvider] (400 days, which covers the
///   window), outcomes from `promiseViewFor` per loan.
///
/// Never an [AsyncError]: loading until the active projections and the
/// history have delivered; a history or promise error scores from what is
/// available (`partial`); an active-ledger error or an unexpected failure
/// gives [BorrowerReliability.unavailable].

@ProviderFor(borrowerReliability)
final borrowerReliabilityProvider = BorrowerReliabilityFamily._();

/// The reliability score of one borrower in the active company (lazy,
/// auto-disposed family; Section 2, Architecture Decision 3).
///
/// Inputs, all filtered to [borrowerId]:
/// - active loans: [activeProjectionsProvider] (memoised `projectAny`) and
///   [activeTransactionsProvider];
/// - closed / rolled-over loans: the borrower's history contracts,
///   transactions and installments (in full, so the FIFO replay is exact),
///   projected here with `projectAny` and the company's contract events.
///   The installment listener is attached only when the borrower has a
///   non-cancelled history loan (cancelled loans score nothing);
/// - promises: [companyPromisesProvider] (400 days, which covers the
///   window), outcomes from `promiseViewFor` per loan.
///
/// Never an [AsyncError]: loading until the active projections and the
/// history have delivered; a history or promise error scores from what is
/// available (`partial`); an active-ledger error or an unexpected failure
/// gives [BorrowerReliability.unavailable].

final class BorrowerReliabilityProvider
    extends
        $FunctionalProvider<
          AsyncValue<BorrowerReliability>,
          AsyncValue<BorrowerReliability>,
          AsyncValue<BorrowerReliability>
        >
    with $Provider<AsyncValue<BorrowerReliability>> {
  /// The reliability score of one borrower in the active company (lazy,
  /// auto-disposed family; Section 2, Architecture Decision 3).
  ///
  /// Inputs, all filtered to [borrowerId]:
  /// - active loans: [activeProjectionsProvider] (memoised `projectAny`) and
  ///   [activeTransactionsProvider];
  /// - closed / rolled-over loans: the borrower's history contracts,
  ///   transactions and installments (in full, so the FIFO replay is exact),
  ///   projected here with `projectAny` and the company's contract events.
  ///   The installment listener is attached only when the borrower has a
  ///   non-cancelled history loan (cancelled loans score nothing);
  /// - promises: [companyPromisesProvider] (400 days, which covers the
  ///   window), outcomes from `promiseViewFor` per loan.
  ///
  /// Never an [AsyncError]: loading until the active projections and the
  /// history have delivered; a history or promise error scores from what is
  /// available (`partial`); an active-ledger error or an unexpected failure
  /// gives [BorrowerReliability.unavailable].
  BorrowerReliabilityProvider._({
    required BorrowerReliabilityFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'borrowerReliabilityProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$borrowerReliabilityHash();

  @override
  String toString() {
    return r'borrowerReliabilityProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<AsyncValue<BorrowerReliability>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<BorrowerReliability> create(Ref ref) {
    final argument = this.argument as String;
    return borrowerReliability(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<BorrowerReliability> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<BorrowerReliability>>(
        value,
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is BorrowerReliabilityProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$borrowerReliabilityHash() =>
    r'689fa51721333ebf470228dd33dc587a40921353';

/// The reliability score of one borrower in the active company (lazy,
/// auto-disposed family; Section 2, Architecture Decision 3).
///
/// Inputs, all filtered to [borrowerId]:
/// - active loans: [activeProjectionsProvider] (memoised `projectAny`) and
///   [activeTransactionsProvider];
/// - closed / rolled-over loans: the borrower's history contracts,
///   transactions and installments (in full, so the FIFO replay is exact),
///   projected here with `projectAny` and the company's contract events.
///   The installment listener is attached only when the borrower has a
///   non-cancelled history loan (cancelled loans score nothing);
/// - promises: [companyPromisesProvider] (400 days, which covers the
///   window), outcomes from `promiseViewFor` per loan.
///
/// Never an [AsyncError]: loading until the active projections and the
/// history have delivered; a history or promise error scores from what is
/// available (`partial`); an active-ledger error or an unexpected failure
/// gives [BorrowerReliability.unavailable].

final class BorrowerReliabilityFamily extends $Family
    with $FunctionalFamilyOverride<AsyncValue<BorrowerReliability>, String> {
  BorrowerReliabilityFamily._()
    : super(
        retry: null,
        name: r'borrowerReliabilityProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The reliability score of one borrower in the active company (lazy,
  /// auto-disposed family; Section 2, Architecture Decision 3).
  ///
  /// Inputs, all filtered to [borrowerId]:
  /// - active loans: [activeProjectionsProvider] (memoised `projectAny`) and
  ///   [activeTransactionsProvider];
  /// - closed / rolled-over loans: the borrower's history contracts,
  ///   transactions and installments (in full, so the FIFO replay is exact),
  ///   projected here with `projectAny` and the company's contract events.
  ///   The installment listener is attached only when the borrower has a
  ///   non-cancelled history loan (cancelled loans score nothing);
  /// - promises: [companyPromisesProvider] (400 days, which covers the
  ///   window), outcomes from `promiseViewFor` per loan.
  ///
  /// Never an [AsyncError]: loading until the active projections and the
  /// history have delivered; a history or promise error scores from what is
  /// available (`partial`); an active-ledger error or an unexpected failure
  /// gives [BorrowerReliability.unavailable].

  BorrowerReliabilityProvider call(String borrowerId) =>
      BorrowerReliabilityProvider._(argument: borrowerId, from: this);

  @override
  String toString() => r'borrowerReliabilityProvider';
}
