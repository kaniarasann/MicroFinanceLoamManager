// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'contract_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(contractRepository)
final contractRepositoryProvider = ContractRepositoryProvider._();

final class ContractRepositoryProvider
    extends
        $FunctionalProvider<
          ContractRepository,
          ContractRepository,
          ContractRepository
        >
    with $Provider<ContractRepository> {
  ContractRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'contractRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$contractRepositoryHash();

  @$internal
  @override
  $ProviderElement<ContractRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ContractRepository create(Ref ref) {
    return contractRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ContractRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ContractRepository>(value),
    );
  }
}

String _$contractRepositoryHash() =>
    r'e4ed9a95471c4d250f986d02459ecca3142ae28e';

/// One contract of the active company, any status (live).

@ProviderFor(contractDoc)
final contractDocProvider = ContractDocFamily._();

/// One contract of the active company, any status (live).

final class ContractDocProvider
    extends
        $FunctionalProvider<AsyncValue<Contract?>, Contract?, Stream<Contract?>>
    with $FutureModifier<Contract?>, $StreamProvider<Contract?> {
  /// One contract of the active company, any status (live).
  ContractDocProvider._({
    required ContractDocFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'contractDocProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$contractDocHash();

  @override
  String toString() {
    return r'contractDocProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<Contract?> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<Contract?> create(Ref ref) {
    final argument = this.argument as String;
    return contractDoc(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ContractDocProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$contractDocHash() => r'3c359dd33f09c3f638721374e7b47d1427c6ef8a';

/// One contract of the active company, any status (live).

final class ContractDocFamily extends $Family
    with $FunctionalFamilyOverride<Stream<Contract?>, String> {
  ContractDocFamily._()
    : super(
        retry: null,
        name: r'contractDocProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One contract of the active company, any status (live).

  ContractDocProvider call(String contractId) =>
      ContractDocProvider._(argument: contractId, from: this);

  @override
  String toString() => r'contractDocProvider';
}

/// One contract's stored installments (live).

@ProviderFor(contractInstallments)
final contractInstallmentsProvider = ContractInstallmentsFamily._();

/// One contract's stored installments (live).

final class ContractInstallmentsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Installment>>,
          List<Installment>,
          Stream<List<Installment>>
        >
    with
        $FutureModifier<List<Installment>>,
        $StreamProvider<List<Installment>> {
  /// One contract's stored installments (live).
  ContractInstallmentsProvider._({
    required ContractInstallmentsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'contractInstallmentsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$contractInstallmentsHash();

  @override
  String toString() {
    return r'contractInstallmentsProvider'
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
    return contractInstallments(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ContractInstallmentsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$contractInstallmentsHash() =>
    r'f74f9a9006962a264e69578e100fdfc181acf15e';

/// One contract's stored installments (live).

final class ContractInstallmentsFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<Installment>>, String> {
  ContractInstallmentsFamily._()
    : super(
        retry: null,
        name: r'contractInstallmentsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One contract's stored installments (live).

  ContractInstallmentsProvider call(String contractId) =>
      ContractInstallmentsProvider._(argument: contractId, from: this);

  @override
  String toString() => r'contractInstallmentsProvider';
}

/// One contract's transactions (live).

@ProviderFor(contractTransactions)
final contractTransactionsProvider = ContractTransactionsFamily._();

/// One contract's transactions (live).

final class ContractTransactionsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<LedgerTransaction>>,
          List<LedgerTransaction>,
          Stream<List<LedgerTransaction>>
        >
    with
        $FutureModifier<List<LedgerTransaction>>,
        $StreamProvider<List<LedgerTransaction>> {
  /// One contract's transactions (live).
  ContractTransactionsProvider._({
    required ContractTransactionsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'contractTransactionsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$contractTransactionsHash();

  @override
  String toString() {
    return r'contractTransactionsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<LedgerTransaction>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<LedgerTransaction>> create(Ref ref) {
    final argument = this.argument as String;
    return contractTransactions(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ContractTransactionsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$contractTransactionsHash() =>
    r'c31e964f82c0f4136126fd28442c9ce162e0aacf';

/// One contract's transactions (live).

final class ContractTransactionsFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<LedgerTransaction>>, String> {
  ContractTransactionsFamily._()
    : super(
        retry: null,
        name: r'contractTransactionsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One contract's transactions (live).

  ContractTransactionsProvider call(String contractId) =>
      ContractTransactionsProvider._(argument: contractId, from: this);

  @override
  String toString() => r'contractTransactionsProvider';
}

/// One contract's owner events, oldest first (live; interest loans).

@ProviderFor(contractEvents)
final contractEventsProvider = ContractEventsFamily._();

/// One contract's owner events, oldest first (live; interest loans).

final class ContractEventsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ContractEvent>>,
          List<ContractEvent>,
          Stream<List<ContractEvent>>
        >
    with
        $FutureModifier<List<ContractEvent>>,
        $StreamProvider<List<ContractEvent>> {
  /// One contract's owner events, oldest first (live; interest loans).
  ContractEventsProvider._({
    required ContractEventsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'contractEventsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$contractEventsHash();

  @override
  String toString() {
    return r'contractEventsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<ContractEvent>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<ContractEvent>> create(Ref ref) {
    final argument = this.argument as String;
    return contractEvents(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ContractEventsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$contractEventsHash() => r'd9ccd46e05d5ba9646f8a934e2b8b8a20da12f32';

/// One contract's owner events, oldest first (live; interest loans).

final class ContractEventsFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<ContractEvent>>, String> {
  ContractEventsFamily._()
    : super(
        retry: null,
        name: r'contractEventsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One contract's owner events, oldest first (live; interest loans).

  ContractEventsProvider call(String contractId) =>
      ContractEventsProvider._(argument: contractId, from: this);

  @override
  String toString() => r'contractEventsProvider';
}

/// Whether one contract's transactions are server-confirmed on this
/// device (not from cache, no pending writes). False until known.

@ProviderFor(contractTransactionsConfirmed)
final contractTransactionsConfirmedProvider =
    ContractTransactionsConfirmedFamily._();

/// Whether one contract's transactions are server-confirmed on this
/// device (not from cache, no pending writes). False until known.

final class ContractTransactionsConfirmedProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, Stream<bool>>
    with $FutureModifier<bool>, $StreamProvider<bool> {
  /// Whether one contract's transactions are server-confirmed on this
  /// device (not from cache, no pending writes). False until known.
  ContractTransactionsConfirmedProvider._({
    required ContractTransactionsConfirmedFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'contractTransactionsConfirmedProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$contractTransactionsConfirmedHash();

  @override
  String toString() {
    return r'contractTransactionsConfirmedProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $StreamProviderElement(pointer);

  @override
  Stream<bool> create(Ref ref) {
    final argument = this.argument as String;
    return contractTransactionsConfirmed(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ContractTransactionsConfirmedProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$contractTransactionsConfirmedHash() =>
    r'1e10b98b692f9145b56142ab3da44ac4a15466af';

/// Whether one contract's transactions are server-confirmed on this
/// device (not from cache, no pending writes). False until known.

final class ContractTransactionsConfirmedFamily extends $Family
    with $FunctionalFamilyOverride<Stream<bool>, String> {
  ContractTransactionsConfirmedFamily._()
    : super(
        retry: null,
        name: r'contractTransactionsConfirmedProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Whether one contract's transactions are server-confirmed on this
  /// device (not from cache, no pending writes). False until known.

  ContractTransactionsConfirmedProvider call(String contractId) =>
      ContractTransactionsConfirmedProvider._(argument: contractId, from: this);

  @override
  String toString() => r'contractTransactionsConfirmedProvider';
}

/// The projected contract (any status) with its docs. Data(null) when the
/// contract does not exist.

@ProviderFor(contractView)
final contractViewProvider = ContractViewFamily._();

/// The projected contract (any status) with its docs. Data(null) when the
/// contract does not exist.

final class ContractViewProvider
    extends
        $FunctionalProvider<
          AsyncValue<ContractView?>,
          AsyncValue<ContractView?>,
          AsyncValue<ContractView?>
        >
    with $Provider<AsyncValue<ContractView?>> {
  /// The projected contract (any status) with its docs. Data(null) when the
  /// contract does not exist.
  ContractViewProvider._({
    required ContractViewFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'contractViewProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$contractViewHash();

  @override
  String toString() {
    return r'contractViewProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<AsyncValue<ContractView?>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<ContractView?> create(Ref ref) {
    final argument = this.argument as String;
    return contractView(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<ContractView?> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<ContractView?>>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ContractViewProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$contractViewHash() => r'f8e0e0e7ffb60aae20a589842db64ad636ca0da6';

/// The projected contract (any status) with its docs. Data(null) when the
/// contract does not exist.

final class ContractViewFamily extends $Family
    with $FunctionalFamilyOverride<AsyncValue<ContractView?>, String> {
  ContractViewFamily._()
    : super(
        retry: null,
        name: r'contractViewProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The projected contract (any status) with its docs. Data(null) when the
  /// contract does not exist.

  ContractViewProvider call(String contractId) =>
      ContractViewProvider._(argument: contractId, from: this);

  @override
  String toString() => r'contractViewProvider';
}

/// The interest replay of one contract (Sprint 11): Data(null) for an
/// upfront loan or a missing contract. Derived from [contractViewProvider],
/// so it follows the contract, its transactions, its events and today.

@ProviderFor(interestProjection)
final interestProjectionProvider = InterestProjectionFamily._();

/// The interest replay of one contract (Sprint 11): Data(null) for an
/// upfront loan or a missing contract. Derived from [contractViewProvider],
/// so it follows the contract, its transactions, its events and today.

final class InterestProjectionProvider
    extends
        $FunctionalProvider<
          AsyncValue<InterestProjection?>,
          AsyncValue<InterestProjection?>,
          AsyncValue<InterestProjection?>
        >
    with $Provider<AsyncValue<InterestProjection?>> {
  /// The interest replay of one contract (Sprint 11): Data(null) for an
  /// upfront loan or a missing contract. Derived from [contractViewProvider],
  /// so it follows the contract, its transactions, its events and today.
  InterestProjectionProvider._({
    required InterestProjectionFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'interestProjectionProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$interestProjectionHash();

  @override
  String toString() {
    return r'interestProjectionProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<AsyncValue<InterestProjection?>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<InterestProjection?> create(Ref ref) {
    final argument = this.argument as String;
    return interestProjection(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<InterestProjection?> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<InterestProjection?>>(
        value,
      ),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is InterestProjectionProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$interestProjectionHash() =>
    r'0455d288a4dc75d9de4508322d76c5d05cf367d2';

/// The interest replay of one contract (Sprint 11): Data(null) for an
/// upfront loan or a missing contract. Derived from [contractViewProvider],
/// so it follows the contract, its transactions, its events and today.

final class InterestProjectionFamily extends $Family
    with $FunctionalFamilyOverride<AsyncValue<InterestProjection?>, String> {
  InterestProjectionFamily._()
    : super(
        retry: null,
        name: r'interestProjectionProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The interest replay of one contract (Sprint 11): Data(null) for an
  /// upfront loan or a missing contract. Derived from [contractViewProvider],
  /// so it follows the contract, its transactions, its events and today.

  InterestProjectionProvider call(String contractId) =>
      InterestProjectionProvider._(argument: contractId, from: this);

  @override
  String toString() => r'interestProjectionProvider';
}

/// What closes one loan today: an interest loan's `payoff(today)`
/// (principal + interest due up to the current period, in full, +
/// deferred; ₹0 once closed), an upfront loan's outstanding. Data(null)
/// for a missing contract.

@ProviderFor(payoff)
final payoffProvider = PayoffFamily._();

/// What closes one loan today: an interest loan's `payoff(today)`
/// (principal + interest due up to the current period, in full, +
/// deferred; ₹0 once closed), an upfront loan's outstanding. Data(null)
/// for a missing contract.

final class PayoffProvider
    extends
        $FunctionalProvider<
          AsyncValue<Money?>,
          AsyncValue<Money?>,
          AsyncValue<Money?>
        >
    with $Provider<AsyncValue<Money?>> {
  /// What closes one loan today: an interest loan's `payoff(today)`
  /// (principal + interest due up to the current period, in full, +
  /// deferred; ₹0 once closed), an upfront loan's outstanding. Data(null)
  /// for a missing contract.
  PayoffProvider._({
    required PayoffFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'payoffProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$payoffHash();

  @override
  String toString() {
    return r'payoffProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<AsyncValue<Money?>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<Money?> create(Ref ref) {
    final argument = this.argument as String;
    return payoff(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<Money?> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<Money?>>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PayoffProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$payoffHash() => r'44af360d72d1ee245daa186fa8492a69123100d3';

/// What closes one loan today: an interest loan's `payoff(today)`
/// (principal + interest due up to the current period, in full, +
/// deferred; ₹0 once closed), an upfront loan's outstanding. Data(null)
/// for a missing contract.

final class PayoffFamily extends $Family
    with $FunctionalFamilyOverride<AsyncValue<Money?>, String> {
  PayoffFamily._()
    : super(
        retry: null,
        name: r'payoffProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// What closes one loan today: an interest loan's `payoff(today)`
  /// (principal + interest due up to the current period, in full, +
  /// deferred; ₹0 once closed), an upfront loan's outstanding. Data(null)
  /// for a missing contract.

  PayoffProvider call(String contractId) =>
      PayoffProvider._(argument: contractId, from: this);

  @override
  String toString() => r'payoffProvider';
}

/// `recordedByName` for ledger writes: the member doc's display name, else
/// the signed-in account's.

@ProviderFor(ledgerActorName)
final ledgerActorNameProvider = LedgerActorNameProvider._();

/// `recordedByName` for ledger writes: the member doc's display name, else
/// the signed-in account's.

final class LedgerActorNameProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  /// `recordedByName` for ledger writes: the member doc's display name, else
  /// the signed-in account's.
  LedgerActorNameProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'ledgerActorNameProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$ledgerActorNameHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return ledgerActorName(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$ledgerActorNameHash() => r'02913c08c4627759651519e636a7ab4fbef09344';

/// Contract use-cases. Create is owner only; reschedule is owner or
/// collector (the rules enforce both).

@ProviderFor(contractActions)
final contractActionsProvider = ContractActionsProvider._();

/// Contract use-cases. Create is owner only; reschedule is owner or
/// collector (the rules enforce both).

final class ContractActionsProvider
    extends
        $FunctionalProvider<ContractActions, ContractActions, ContractActions>
    with $Provider<ContractActions> {
  /// Contract use-cases. Create is owner only; reschedule is owner or
  /// collector (the rules enforce both).
  ContractActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'contractActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$contractActionsHash();

  @$internal
  @override
  $ProviderElement<ContractActions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ContractActions create(Ref ref) {
    return contractActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ContractActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ContractActions>(value),
    );
  }
}

String _$contractActionsHash() => r'07eb9f9e3cd77ad80d1575aab307f8ea7570f1a5';

@ProviderFor(contractEventRepository)
final contractEventRepositoryProvider = ContractEventRepositoryProvider._();

final class ContractEventRepositoryProvider
    extends
        $FunctionalProvider<
          ContractEventRepository,
          ContractEventRepository,
          ContractEventRepository
        >
    with $Provider<ContractEventRepository> {
  ContractEventRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'contractEventRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$contractEventRepositoryHash();

  @$internal
  @override
  $ProviderElement<ContractEventRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ContractEventRepository create(Ref ref) {
    return contractEventRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ContractEventRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ContractEventRepository>(value),
    );
  }
}

String _$contractEventRepositoryHash() =>
    r'51308a8ca203ac8fa7db9d194e4834130064e66a';

/// Owner actions on an interest loan (Sprint 11): each writes one
/// `contractEvents` doc plus its activity entry in one batch. Owner only
/// (the repository and the rules both check).

@ProviderFor(contractEventActions)
final contractEventActionsProvider = ContractEventActionsProvider._();

/// Owner actions on an interest loan (Sprint 11): each writes one
/// `contractEvents` doc plus its activity entry in one batch. Owner only
/// (the repository and the rules both check).

final class ContractEventActionsProvider
    extends
        $FunctionalProvider<
          ContractEventActions,
          ContractEventActions,
          ContractEventActions
        >
    with $Provider<ContractEventActions> {
  /// Owner actions on an interest loan (Sprint 11): each writes one
  /// `contractEvents` doc plus its activity entry in one batch. Owner only
  /// (the repository and the rules both check).
  ContractEventActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'contractEventActionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$contractEventActionsHash();

  @$internal
  @override
  $ProviderElement<ContractEventActions> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ContractEventActions create(Ref ref) {
    return contractEventActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ContractEventActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ContractEventActions>(value),
    );
  }
}

String _$contractEventActionsHash() =>
    r'03c5945bffd40bec410129275ce4a171f3b5cd74';
